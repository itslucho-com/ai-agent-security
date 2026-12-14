#!/bin/bash
# Removes the whole lab from Docker: containers, network, the n8n data volume
# and the n8n + Mailpit images. Nothing of the lab stays on this Mac.
#   ./cleanup.sh               everything
#   ./cleanup.sh --keep-images keep the images (faster if you run setup again)
set -euo pipefail
cd "$(dirname "$0")"
export N8N_VERSION="${N8N_VERSION:-3.5.6}"
if [ "${1:-}" = "--keep-images" ]; then
  docker compose -p aas-lab down -v --remove-orphans
else
  docker compose -p aas-lab down -v --remove-orphans --rmi all
fi
echo "  Lab removed from Docker."
