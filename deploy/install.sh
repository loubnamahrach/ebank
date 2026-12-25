#!/usr/bin/env bash
# Depuis ebank-ms-app :
#   GitHub Codespaces : bash deploy/install.sh
#   Serveur Ubuntu    : sudo bash deploy/install.sh mon-domaine   (n'ouvrir que les ports 22, 80 et 443)
set -euo pipefail
cd "$(dirname "$0")/.."
if [ ! -f .env ]; then cp .env.example .env; echo "Pas de .env : copie de .env.example (bot Telegram inactif sans TELEGRAM_TOKEN)"; fi
if [ -n "${CODESPACE_NAME:-}" ]; then
  # GitHub fournit le HTTPS : Caddy reste en HTTP sur le port 80
  HOST="$CODESPACE_NAME-80.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}"
  SITE=":80"
else
  HOST="${1:?Usage: sudo bash deploy/install.sh mon-domaine}"
  SITE="$HOST"
  apt-get update && apt-get install -y docker.io docker-compose-v2 jq curl
  if [ ! -f /swapfile ]; then
    fallocate -l 4G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
  fi
fi
setv() { sed -i "/^$1=/d" .env; printf '%s=%s\n' "$1" "$2" >> .env; }
sed -i 's/\r$//' .env
[ -z "$(tail -c1 .env)" ] || echo >> .env
setv DOMAIN "$SITE"
setv PUBLIC_API_URL "https://$HOST/gateway"
setv PUBLIC_KEYCLOAK_URL "https://$HOST/auth"
setv FRONT_PORT 8081
R=keycloak/ebank-realm.json
[ -f "$R.orig" ] || cp "$R" "$R.orig"
jq --arg u "https://$HOST" '(.clients[] | select(.clientId=="ebank-angular")) |= (
  .redirectUris = ((.redirectUris + [$u+"/*"]) | unique)
  | .webOrigins = ((.webOrigins + [$u]) | unique)
  | .attributes["post.logout.redirect.uris"] += "##"+$u+"/*")' "$R.orig" > "$R.tmp"
cat "$R.tmp" > "$R"; rm "$R.tmp"; chmod 644 "$R"
C="docker compose -f docker-compose.yml -f deploy/compose.online.yml"
# Construction un service à la fois : évite de saturer la mémoire
COMPOSE_PARALLEL_LIMIT=1 $C build
[ -n "${CODESPACE_NAME:-}" ] && docker builder prune -af >/dev/null   # libère le disque du Codespace
$C up -d
$C exec -T ollama ollama pull qwen2.5:1.5b
$C ps
echo "Adresse : https://$HOST"
