# Déployer eBankBot en ligne gratuitement (Oracle Cloud Always Free)

## Pourquoi Oracle Cloud
L'application lance 13 conteneurs (Keycloak, Kafka, 7 microservices Spring, Angular, Ollama, Caddy).
Elle a besoin d'environ 8 Go de mémoire. Oracle Cloud est le seul hébergeur gratuit sans limite de durée
qui offre assez : une VM ARM Ampere A1 avec **2 OCPU et 12 Go de RAM**, gratuite à vie.

## 1. Créer le compte (à faire soi-même)
1. https://signup.cloud.oracle.com : choisir une région proche (ex. *France Central (Paris)* ou *Spain Central (Madrid)*).
2. Une carte bancaire est demandée pour vérifier l'identité : rien n'est débité tant que le compte reste en « Always Free ».

## 2. Créer la machine virtuelle
1. Menu **Compute > Instances > Create instance**.
2. Image : **Canonical Ubuntu 24.04**. Shape : **Ampere > VM.Standard.A1.Flex**, 2 OCPU, 12 Go.
3. **Add SSH keys > Generate a key pair** puis **Save private key** (fichier `.key`).
4. Créer. Noter l'**adresse IP publique**.
5. Ouvrir le Web : instance > **Subnet** > **Default Security List** > **Add Ingress Rules** :
   Source `0.0.0.0/0`, TCP, ports `80,443`.

> Message « Out of capacity » : réessayer plus tard ou dans un autre *availability domain*.

## 3. Installer l'application
Depuis le PC (PowerShell), dans le dossier qui contient le zip et la clé :
```powershell
scp -i ma-cle.key ebank-ms-app.zip ubuntu@IP_PUBLIQUE:~
ssh -i ma-cle.key ubuntu@IP_PUBLIQUE
```
Puis sur la VM :
```bash
sudo apt-get update && sudo apt-get install -y unzip
unzip ebank-ms-app.zip && cd ebank-ms-app
nano .env        # facultatif : TELEGRAM_TOKEN, DISCORD_TOKEN (voir .env.example)
bash deploy/install.sh
```
La première construction prend 15 à 25 minutes. À la fin, le script affiche l'adresse :
`https://<ip-avec-tirets>.sslip.io` (HTTPS automatique, aucun nom de domaine à acheter).

Pour un nom plus joli : créer un sous-domaine gratuit sur https://www.duckdns.org pointant vers l'IP, puis
`bash deploy/install.sh monebank.duckdns.org` (sur une VM neuve, avant le premier lancement).

## Architecture en ligne
```
Internet ──HTTPS──> Caddy :443
                     ├── /          -> angular-front
                     ├── /gateway/  -> gateway-service -> (Eureka) -> microservices
                     └── /auth/     -> Keycloak
```
Seuls les ports 80 et 443 sont ouverts ; Kafka, Eureka, Kafka UI et les services ne sont pas exposés.

## Commandes utiles
```bash
C="sudo docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml"
$C ps                 # état des conteneurs
$C logs -f gateway-service
$C restart ebank-bot
$C down               # arrêter
```
## Sécurité
- Changer le mot de passe admin Keycloak (`https://DOMAINE/auth/admin`, admin/admin par défaut).
- Ne jamais publier le fichier `.env` sur GitHub.
