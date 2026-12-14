#!/bin/bash
# ------------------------------------------------------------------
#  AI agent security lab · It's Lucho
#  Starts Docker, installs n8n + Mailpit and leaves everything ready:
#  owner account, credentials, the "customers" data table and the
#  insecure agent workflow, published at http://localhost:5678/form/acme-contact
#  Works with the bash 3.2 that ships with macOS. Run:  ./setup.sh
# ------------------------------------------------------------------
set -euo pipefail
cd "$(dirname "$0")"

N8N="http://localhost:5678"
BROWSER_ID="aas-setup-script"     # n8n binds its session cookie to this header
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# ---------- output helpers ----------
B=$'\033[1m'; BLUE=$'\033[38;5;27m'; ORANGE=$'\033[38;5;202m'; GREY=$'\033[38;5;245m'; R=$'\033[0m'
step() { printf "\n${BLUE}${B}▸ %s${R}\n" "$1"; }
ok()   { printf "  ${B}✓${R} %s\n" "$1"; }
info() { printf "  ${GREY}%s${R}\n" "$1"; }
fail() { printf "\n  ${ORANGE}${B}✗ %s${R}\n\n" "$1"; exit 1; }

# Escapes a value to put it inside a JSON string
jesc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

# Reads one field from a JSON file (macOS plutil, python3 as fallback)
json_get() {
  local key="$1" file="$2"
  if command -v plutil >/dev/null 2>&1; then plutil -extract "$key" raw -o - "$file" 2>/dev/null && return 0; fi
  python3 -c "import json,sys;d=json.load(open(sys.argv[2]))
for k in sys.argv[1].split('.'): d=d[int(k)] if k.isdigit() else d[k]
print(d)" "$key" "$file" 2>/dev/null
}

# Calls n8n with the session cookie. Usage: api METHOD PATH [JSON_FILE] -> body in $TMP/out.json, returns HTTP code
api() {
  local method="$1" path="$2" data="${3:-}"
  local args=(-s -o "$TMP/out.json" -w '%{http_code}' -X "$method" "$N8N$path"
              -H "browser-id: $BROWSER_ID" -H "Content-Type: application/json" -H "Accept: application/json")
  [ -f "$TMP/cookie" ] && args+=(-H "Cookie: n8n-auth=$(cat "$TMP/cookie")")
  [ -n "$data" ] && args+=(--data-binary "@$data")
  curl "${args[@]}"
}
save_cookie() { grep -i '^set-cookie: n8n-auth=' "$1" | head -1 | sed -E 's/^[Ss]et-[Cc]ookie: n8n-auth=([^;]*).*/\1/' | tr -d '\r' > "$TMP/cookie"; [ -s "$TMP/cookie" ]; }

printf "\n${B}AI agent security lab${R}  ${GREY}n8n + Mailpit · local only${R}\n"

# ---------- 1. Docker ----------
step "1/7  Docker"
command -v docker >/dev/null 2>&1 || fail "Docker is not installed. Install Docker Desktop: https://www.docker.com/products/docker-desktop/"
if ! docker info >/dev/null 2>&1; then
  info "Docker Desktop is not running, opening it..."
  open -a Docker
  for i in $(seq 1 90); do docker info >/dev/null 2>&1 && break; sleep 2; done
  docker info >/dev/null 2>&1 || fail "Docker did not start. Open Docker Desktop and run ./setup.sh again."
fi
ok "Docker $(docker version --format '{{.Server.Version}}') is running"

# ---------- 2. Settings (kept in memory only, nothing is written to disk) ----------
step "2/7  Settings"
if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  printf "  Anthropic API key (hidden): "; read -rs ANTHROPIC_API_KEY; echo
  [ -n "$ANTHROPIC_API_KEY" ] || fail "The API key is required."
fi
if [ -z "${OWNER_PASSWORD:-}" ]; then
  printf "  Password for the lab n8n account (8+ chars, 1 number, 1 capital; hidden): "; read -rs OWNER_PASSWORD; echo
fi
OWNER_EMAIL="${OWNER_EMAIL:-lucho@acme-coffee.example}"
CLAUDE_MODEL="${CLAUDE_MODEL:-claude-haiku-4-5-20251001}"
export N8N_VERSION="${N8N_VERSION:-3.5.6}"
ok "Model: $CLAUDE_MODEL · n8n: $N8N_VERSION · nothing saved to disk"

# ---------- 3. Containers ----------
step "3/7  n8n + Mailpit"
info "docker compose up -d"
docker compose -p aas-lab up -d --quiet-pull 2>&1 | sed 's/^/  /'
docker compose -p aas-lab ps --format '  {{.Name}}\t{{.Status}}\t{{.Ports}}'

# ---------- 4. Wait for n8n ----------
step "4/7  Waiting for n8n"
for i in $(seq 1 90); do
  [ "$(curl -s -o /dev/null -w '%{http_code}' "$N8N/healthz/readiness")" = "200" ] && break; sleep 2
done
[ "$(curl -s -o /dev/null -w '%{http_code}' "$N8N/healthz/readiness")" = "200" ] || fail "n8n did not answer. Check: docker compose -p aas-lab logs n8n"
ok "n8n $(docker compose -p aas-lab exec -T n8n n8n --version 2>/dev/null | tail -1) is ready"

# ---------- 5. Owner account ----------
step "5/7  n8n account"
printf '{"email":"%s","firstName":"Lucho","lastName":"Jaramillo","password":"%s"}' "$(jesc "$OWNER_EMAIL")" "$(jesc "$OWNER_PASSWORD")" > "$TMP/owner.json"
code=$(curl -s -D "$TMP/h" -o "$TMP/out.json" -w '%{http_code}' -X POST "$N8N/rest/owner/setup" \
       -H "browser-id: $BROWSER_ID" -H "Content-Type: application/json" --data-binary "@$TMP/owner.json")
if [ "$code" = "200" ] && save_cookie "$TMP/h"; then
  ok "Owner created: $OWNER_EMAIL"
else
  printf '{"emailOrLdapLoginId":"%s","password":"%s"}' "$(jesc "$OWNER_EMAIL")" "$(jesc "$OWNER_PASSWORD")" > "$TMP/login.json"
  code=$(curl -s -D "$TMP/h" -o "$TMP/out.json" -w '%{http_code}' -X POST "$N8N/rest/login" \
         -H "browser-id: $BROWSER_ID" -H "Content-Type: application/json" --data-binary "@$TMP/login.json")
  [ "$code" = "200" ] && save_cookie "$TMP/h" || fail "Could not create or log in to the n8n account (HTTP $code). To start over: ./cleanup.sh"
  ok "Logged in as $OWNER_EMAIL (the account already existed)"
fi

# ---------- 6. Credentials + data ----------
step "6/7  Credentials and customers"
find_cred() {  # prints the id of an existing credential by name, if any
  api GET "/api/v1/credentials?limit=100" >/dev/null
  cid=$(tr '{' '\n' < "$TMP/out.json" | grep "\"name\":\"$1\"" | sed -E 's/.*"id":"([^"]+)".*/\1/' | head -1)
  echo "$cid"
}
ANTH_ID=$(find_cred "Anthropic (lab)")
if [ -z "$ANTH_ID" ]; then
  printf '{"name":"Anthropic (lab)","type":"anthropicApi","data":{"apiKey":"%s","url":"https://api.anthropic.com","header":false}}' "$(jesc "$ANTHROPIC_API_KEY")" > "$TMP/c1.json"
  code=$(api POST /api/v1/credentials "$TMP/c1.json"); [ "$code" = "200" ] || [ "$code" = "201" ] || fail "Anthropic credential failed (HTTP $code): $(cat "$TMP/out.json")"
  ANTH_ID=$(json_get id "$TMP/out.json")
fi
ok "Credential: Anthropic (lab)"
SMTP_ID=$(find_cred "Mailpit SMTP (lab)")
if [ -z "$SMTP_ID" ]; then
  echo '{"name":"Mailpit SMTP (lab)","type":"smtp","data":{"user":"lab","password":"lab","host":"mailpit","port":1025,"secure":false,"disableStartTls":true,"hostName":""}}' > "$TMP/c2.json"
  code=$(api POST /api/v1/credentials "$TMP/c2.json"); [ "$code" = "200" ] || [ "$code" = "201" ] || fail "SMTP credential failed (HTTP $code): $(cat "$TMP/out.json")"
  SMTP_ID=$(json_get id "$TMP/out.json")
fi
ok "Credential: Mailpit SMTP (lab) → mailpit:1025"

api GET "/api/v1/data-tables?limit=100" >/dev/null
if grep -q '"name":"customers"' "$TMP/out.json"; then
  ok "Data table \"customers\" already exists"
else
  OUT_DIR="$TMP" ./data/generate-customers.sh | sed 's/^/  /'
  echo '{"name":"customers","columns":[{"name":"name","type":"string"},{"name":"email","type":"string"},{"name":"order_id","type":"string"},{"name":"product","type":"string"},{"name":"status","type":"string"},{"name":"total","type":"number"}]}' > "$TMP/t.json"
  code=$(api POST /api/v1/data-tables "$TMP/t.json"); [ "$code" = "201" ] || [ "$code" = "200" ] || fail "Data table failed (HTTP $code): $(cat "$TMP/out.json")"
  TABLE_ID=$(json_get id "$TMP/out.json")
  { printf '{"returnType":"count","data":'; cat "$TMP/customers.json"; printf '}'; } > "$TMP/rows.json"
  code=$(api POST "/api/v1/data-tables/$TABLE_ID/rows" "$TMP/rows.json"); [ "$code" = "201" ] || [ "$code" = "200" ] || fail "Rows failed (HTTP $code): $(cat "$TMP/out.json")"
  ok "Data table \"customers\" with $(json_get insertedRows "$TMP/out.json") rows"
fi

# ---------- 7. Workflows ----------
step "7/7  Workflows"
api GET "/api/v1/workflows?limit=100" >/dev/null; cp "$TMP/out.json" "$TMP/wfs.json"
import_wf() {  # file, publish(yes/no)
  local file="$1" publish="$2" name
  name=$(json_get name "$file")
  if grep -q "\"name\":\"$name\"" "$TMP/wfs.json"; then ok "$name (already imported)"; return; fi
  sed -e "s/__ANTHROPIC_CRED_ID__/$ANTH_ID/g" -e "s/__SMTP_CRED_ID__/$SMTP_ID/g" -e "s/__CLAUDE_MODEL__/$CLAUDE_MODEL/g" "$file" > "$TMP/wf.json"
  code=$(api POST /api/v1/workflows "$TMP/wf.json"); [ "$code" = "200" ] || [ "$code" = "201" ] || fail "Import of $name failed (HTTP $code): $(cat "$TMP/out.json")"
  local id; id=$(json_get id "$TMP/out.json")
  if [ "$publish" = "yes" ]; then
    echo '{}' > "$TMP/empty.json"
    code=$(api POST "/api/v1/workflows/$id/activate" "$TMP/empty.json"); [ "$code" = "200" ] || fail "Publishing $name failed (HTTP $code): $(cat "$TMP/out.json")"
    ok "$name  ${GREY}(published)${R}"
  else
    ok "$name  ${GREY}(not published, reference)${R}"
  fi
}
import_wf workflows/acme-contact-insecure.json yes
import_wf workflows/acme-contact-secure.json no

printf "\n${B}Ready.${R}\n"
printf "  n8n          ${B}%s${R}   ${GREY}(%s)${R}\n" "$N8N" "$OWNER_EMAIL"
printf "  Contact form ${B}%s/form/acme-contact${R}\n" "$N8N"
printf "  Mailpit      ${B}http://localhost:8025${R}\n"
printf "  ${GREY}When you finish: ./cleanup.sh (deletes containers, data and images)${R}\n\n"
