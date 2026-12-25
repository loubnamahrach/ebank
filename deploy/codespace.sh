#!/usr/bin/env bash
# Lance eBankBot dans un GitHub Codespace et le rend accessible publiquement.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${CODESPACE_NAME:?A lancer dans un GitHub Codespace}"
DOMAIN="${CODESPACE_NAME}-8088.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}"
echo ">> Adresse publique : https://$DOMAIN"

touch .env
sed -i '/^DOMAIN=/d;/^PUBLIC_API_URL=/d;/^PUBLIC_KEYCLOAK_URL=/d' .env
printf 'DOMAIN=%s\nPUBLIC_API_URL=https://%s/gateway\nPUBLIC_KEYCLOAK_URL=https://%s/auth\n' "$DOMAIN" "$DOMAIN" "$DOMAIN" >> .env

python3 - "$DOMAIN" <<'PY'
import json, sys
dom = sys.argv[1]; path = "keycloak/ebank-realm.json"
realm = json.load(open(path, encoding="utf-8"))
for c in realm.get("clients", []):
    if c.get("clientId") == "ebank-angular":
        uri, origin = f"https://{dom}/*", f"https://{dom}"
        if uri not in c.setdefault("redirectUris", []): c["redirectUris"].append(uri)
        if origin not in c.setdefault("webOrigins", []): c["webOrigins"].append(origin)
        a = c.setdefault("attributes", {})
        lst = [x for x in a.get("post.logout.redirect.uris", "").split("##") if x]
        if uri not in lst: lst.append(uri)
        a["post.logout.redirect.uris"] = "##".join(lst)
json.dump(realm, open(path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
PY

C="docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml -f deploy/docker-compose.codespaces.yml"
$C up -d --build
gh codespace ports visibility 8088:public -c "$CODESPACE_NAME" || echo "!! Rendre le port 8088 public dans l'onglet PORTS"
until docker exec ebank-ollama ollama list >/dev/null 2>&1; do sleep 3; done
docker exec ebank-ollama ollama pull qwen2.5:1.5b
echo "eBankBot : https://$DOMAIN  (laisser 2-3 min aux services)"
