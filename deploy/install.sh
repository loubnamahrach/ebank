#!/usr/bin/env bash
# ------------------------------------------------------------------
#  Installation d'eBankBot sur une VM Ubuntu (Oracle Cloud Always Free)
#  Usage (dans le dossier ebank-ms-app) :
#     bash deploy/install.sh                 # domaine auto : <ip>.sslip.io
#     bash deploy/install.sh mon.domaine.org # ou ton domaine DuckDNS
# ------------------------------------------------------------------
set -euo pipefail
cd "$(dirname "$0")/.."

PUBLIC_IP=$(curl -fsS https://api.ipify.org || curl -fsS https://ifconfig.me)
DOMAIN="${1:-${PUBLIC_IP//./-}.sslip.io}"
echo ">> Domaine public : https://$DOMAIN"

# 1) Docker
if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "${USER:-ubuntu}" || true
fi
DOCKER="sudo docker"

# 2) Pare-feu de la VM (les images Ubuntu d'Oracle bloquent tout sauf SSH)
for p in 80 443; do
  sudo iptables -C INPUT -p tcp --dport $p -j ACCEPT 2>/dev/null || \
    sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport $p -j ACCEPT
done
sudo apt-get install -y iptables-persistent >/dev/null 2>&1 || true
sudo netfilter-persistent save >/dev/null 2>&1 || true

# 3) Swap de 4 Go (sécurité mémoire)
if ! swapon --show | grep -q /swapfile; then
  sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile
  sudo mkswap /swapfile >/dev/null && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi

# 4) .env : domaine public (les secrets Telegram/Discord restent ceux de ton .env)
touch .env
sed -i '/^DOMAIN=/d;/^PUBLIC_API_URL=/d;/^PUBLIC_KEYCLOAK_URL=/d' .env
{
  echo "DOMAIN=$DOMAIN"
  echo "PUBLIC_API_URL=https://$DOMAIN/gateway"
  echo "PUBLIC_KEYCLOAK_URL=https://$DOMAIN/auth"
} >> .env

# 5) Realm Keycloak : autoriser l'adresse publique comme URL de retour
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
print(">> Realm mis à jour pour", dom)
PY

# 6) Construction et démarrage
COMPOSE="$DOCKER compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml"
$COMPOSE up -d --build

# 7) Modèle IA de l'assistant
echo ">> Téléchargement du modèle qwen2.5:1.5b..."
until $DOCKER exec ebank-ollama ollama list >/dev/null 2>&1; do sleep 3; done
$DOCKER exec ebank-ollama ollama pull qwen2.5:1.5b

echo
echo "============================================================"
echo " eBankBot est en ligne (laisser 2-3 min aux services) :"
echo "   https://$DOMAIN"
echo " Console Keycloak : https://$DOMAIN/auth/admin  (admin/admin -> à changer)"
echo "============================================================"
