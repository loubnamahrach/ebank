#!/usr/bin/env bash
# À lancer dans Oracle Cloud Shell : bash oracle-create.sh "<clé SSH publique>"
# Crée un serveur dans les limites Always Free (2 OCPU ARM, 12 Go, disque 50 Go), ports 22/80/443.
# Relançable : réutilise ce qui existe déjà.
set -euo pipefail
KEY="${1:?clé SSH publique manquante}"
C="${OCI_TENANCY:?à lancer dans Oracle Cloud Shell}"
N=ebankbot
first() { jq -r '(.data // [])[0].id // empty'; }
echo "1/4 Réseau"
VCN=$(oci network vcn list -c "$C" --display-name $N --lifecycle-state AVAILABLE | first)
[ -n "$VCN" ] || VCN=$(oci network vcn create -c "$C" --display-name $N --cidr-block 10.0.0.0/16 --wait-for-state AVAILABLE | jq -r .data.id)
V=$(oci network vcn get --vcn-id "$VCN")
RT=$(jq -r '.data["default-route-table-id"]' <<<"$V"); SL=$(jq -r '.data["default-security-list-id"]' <<<"$V")
IGW=$(oci network internet-gateway list -c "$C" --vcn-id "$VCN" | first)
[ -n "$IGW" ] || IGW=$(oci network internet-gateway create -c "$C" --vcn-id "$VCN" --is-enabled true --display-name $N --wait-for-state AVAILABLE | jq -r .data.id)
oci network route-table update --rt-id "$RT" --force --route-rules "[{\"destination\":\"0.0.0.0/0\",\"destinationType\":\"CIDR_BLOCK\",\"networkEntityId\":\"$IGW\"}]" >/dev/null
echo "2/4 Pare-feu (22, 80, 443)"
RULES=$(jq -nc '[22,80,443] | map({protocol:"6",source:"0.0.0.0/0",isStateless:false,tcpOptions:{destinationPortRange:{min:.,max:.}}})')
oci network security-list update --security-list-id "$SL" --force --ingress-security-rules "$RULES" >/dev/null
SN=$(oci network subnet list -c "$C" --vcn-id "$VCN" --lifecycle-state AVAILABLE | first)
[ -n "$SN" ] || SN=$(oci network subnet create -c "$C" --vcn-id "$VCN" --display-name $N --cidr-block 10.0.0.0/24 --wait-for-state AVAILABLE | jq -r .data.id)
echo "3/4 Serveur"
ID=$(oci compute instance list -c "$C" --display-name $N --lifecycle-state RUNNING | first)
if [ -z "$ID" ]; then
  IMG=$(oci compute image list -c "$C" --operating-system "Canonical Ubuntu" --operating-system-version "24.04" --shape VM.Standard.A1.Flex --sort-by TIMECREATED --sort-order DESC | first)
  [ -n "$IMG" ] || { echo "Image Ubuntu 24.04 ARM introuvable"; exit 1; }
  K=$(mktemp); echo "$KEY" > "$K"
  for AD in $(oci iam availability-domain list -c "$C" | jq -r '.data[].name'); do
    if OUT=$(oci compute instance launch -c "$C" --availability-domain "$AD" --display-name $N \
      --shape VM.Standard.A1.Flex --shape-config '{"ocpus":2,"memoryInGBs":12}' \
      --image-id "$IMG" --boot-volume-size-in-gbs 50 --subnet-id "$SN" --assign-public-ip true \
      --ssh-authorized-keys-file "$K" --wait-for-state RUNNING 2>"$K.err"); then
      ID=$(jq -r .data.id <<<"$OUT"); break
    fi
    grep -E '"(code|message)"' "$K.err" || tail -5 "$K.err"
  done
fi
[ -n "$ID" ] || { echo "ECHEC : serveur non créé (voir le message ci-dessus)"; exit 1; }
echo "4/4 Adresse"
echo "SERVEUR PRET - IP PUBLIQUE : $(oci compute instance list-vnics --instance-id "$ID" | jq -r '.data[0]["public-ip"]')"
