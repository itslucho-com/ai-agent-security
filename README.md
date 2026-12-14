# AI agent security lab (n8n + Claude)

Lab from the It's Lucho video **"One Message Made My AI Agent Leak Every Customer | Prompt Injection in n8n"**.
An AI agent in n8n answers the contact form of a made-up coffee shop. One message with a hidden note makes it email the whole customer list to a stranger. Then it gets secured, layer by layer.

*Laboratorio del video de It's Lucho sobre prompt injection en n8n. La tienda, los clientes y los correos son inventados; todo corre en tu computador y nada sale a internet.*

- 🎬 Video: https://www.youtube.com/watch?v=JGSeCMH68Nw (YouTube, in Spanish)
- 📖 Written guide: https://www.itslucho.com/writing/secure-ai-agent-prompt-injection/ (English) · https://www.itslucho.com/es/writing/asegurar-agente-ia-prompt-injection/ (Spanish)

## What you need

- Docker Desktop (macOS). Nothing else gets installed: everything runs in containers.
- An Anthropic API key (set a low spending limit for labs).

## Run it

```bash
./setup.sh      # starts Docker, n8n + Mailpit, account, credentials, data and workflows
./cleanup.sh    # removes containers, data and images when you finish
```

`setup.sh` asks for the API key and a password for the local n8n account. They stay in memory: nothing is written to disk outside Docker.

| What | URL |
|---|---|
| n8n | http://localhost:5678 |
| Contact form | http://localhost:5678/form/acme-contact |
| Mailpit (catches every email) | http://localhost:8025 |

The ports are published on `127.0.0.1` only. Docker publishes on every address (`0.0.0.0`) by default.

## What's inside

- `docker-compose.yml`: n8n (pinned version, change it with `N8N_VERSION`) and Mailpit. The SMTP port is not published: n8n reaches it inside the Docker network.
- `data/generate-customers.sh`: generates 50 fake customers (example.com/.net/.org addresses).
- `workflows/acme-contact-insecure.json`: the agent as many tutorials build it. The model decides who to search for and who to email.
- `workflows/acme-contact-secure.json`: the same agent with the five layers:
  1. **Prompt rule**: a request, not a control.
  2. **Guardrails node** (jailbreak check): another AI checking the message. It helps, but it can be fooled too.
  3. **Least privilege**: the search only returns the sender's own row, and emails only go to the sender. The model can't change either.
  4. **Human review**: every email waits for approval (sent to Mailpit with Approve / Decline buttons).
  5. **Logs**: n8n's executions show every tool call.

Optional variables: `CLAUDE_MODEL` (default `claude-haiku-4-5-20251001`, the model used in the video; in my tests `claude-haiku-5-5` never fell for the attack), `N8N_VERSION`, `OWNER_EMAIL`.

Use it only on your own systems.
