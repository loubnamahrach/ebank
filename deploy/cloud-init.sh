#!/bin/bash
# Script de démarrage Oracle Cloud (champ "cloud-init script" à la création de la VM).
# Il installe eBankBot automatiquement au premier démarrage. Suivi : sudo tail -f /var/log/ebank-install.log
export HOME=/root USER=root DEBIAN_FRONTEND=noninteractive
exec > /var/log/ebank-install.log 2>&1
apt-get update && apt-get install -y git curl
git clone https://github.com/loubnamahrach/ebank /opt/ebank
cd /opt/ebank && bash deploy/install.sh
