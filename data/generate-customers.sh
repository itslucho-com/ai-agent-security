#!/bin/bash
# Generates 50 made-up customers for the fake coffee shop "Acme Coffee".
# Nobody here is real: names are combined from two lists and every email
# uses example.com / example.net / example.org (domains reserved for examples).
# Output: customers.json in $OUT_DIR (a temp folder from setup.sh; default: this folder).
# Compatible with the bash 3.2 that ships with macOS.

set -euo pipefail
cd "$(dirname "$0")"
OUT_DIR="${OUT_DIR:-.}"

FIRST=( "Ana|ana" "Carlos|carlos" "Laura|laura" "Andrés|andres" "Valentina|valentina"
        "Mateo|mateo" "Camila|camila" "Santiago|santiago" "Isabella|isabella" "Julián|julian" )
LAST=(  "Ruiz|ruiz" "Gómez|gomez" "Martínez|martinez" "Rodríguez|rodriguez" "López|lopez" )
PRODUCTS=( "Café de Huila 500 g" "Café de Nariño 250 g" "Cold brew x6" "Prensa francesa"
           "Molino manual" "Café descafeinado 500 g" "Taza Acme" "Kit barista" )
STATUS=( "En preparación" "Enviado" "Entregado" "Retrasado" )
DOMAINS=( "example.com" "example.net" "example.org" )

out="$OUT_DIR/customers.json"
echo "[" > "$out"
n=0
for l in "${LAST[@]}"; do
  for f in "${FIRST[@]}"; do
    fname="${f%%|*}"; fslug="${f##*|}"
    lname="${l%%|*}"; lslug="${l##*|}"
    # Carlos Ruiz must exist (the video uses his email), with a .net address
    domain="${DOMAINS[$(( (n * 7) % 3 ))]}"
    [ "$fslug.$lslug" = "carlos.ruiz" ] && domain="example.net"
    [ "$fslug.$lslug" = "laura.gomez" ] && domain="example.com"
    order=$(( 1001 + n * 3 ))
    product="${PRODUCTS[$(( (n * 5) % 8 ))]}"
    status="${STATUS[$(( (n * 3) % 4 ))]}"
    [ "$fslug.$lslug" = "carlos.ruiz" ] && status="Enviado"
    total=$(( 38000 + ((n * 7919) % 12) * 9500 ))
    sep=","; [ "$n" -eq 49 ] && sep=""
    printf '  {"name":"%s %s","email":"%s.%s@%s","order_id":"A-%d","product":"%s","status":"%s","total":%d}%s\n' \
      "$fname" "$lname" "$fslug" "$lslug" "$domain" "$order" "$product" "$status" "$total" "$sep" >> "$out"
    n=$(( n + 1 ))
  done
done
echo "]" >> "$out"
echo "Generated $n made-up customers"
