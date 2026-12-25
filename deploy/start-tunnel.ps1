# Lance eBankBot sur le PC et le publie via un tunnel Cloudflare gratuit.
# Usage (PowerShell, dans le dossier ebank-ms-app) :  powershell -ExecutionPolicy Bypass -File deploy\start-tunnel.ps1
$ErrorActionPreference = "Stop"
$files = "-f docker-compose.yml -f deploy/docker-compose.cloud.yml -f deploy/docker-compose.tunnel.yml"

# 1) Démarrer le tunnel seul pour obtenir l'adresse publique
docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml -f deploy/docker-compose.tunnel.yml up -d --no-deps cloudflared
$url = $null
for ($i = 0; $i -lt 60 -and -not $url; $i++) {
  Start-Sleep 2
  $m = (docker logs ebank-tunnel 2>&1 | Select-String -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' | Select-Object -Last 1)
  if ($m) { $url = $m.Matches[0].Value }
}
if (-not $url) { throw "Adresse du tunnel introuvable (docker logs ebank-tunnel)" }
$domain = $url -replace '^https://', ''
Write-Host ">> Adresse publique : $url"

# 2) .env : domaine public
$envFile = ".env"; if (-not (Test-Path $envFile)) { New-Item $envFile | Out-Null }
$lines = Get-Content $envFile | Where-Object { $_ -notmatch '^(DOMAIN|PUBLIC_API_URL|PUBLIC_KEYCLOAK_URL)=' }
$lines += "DOMAIN=$domain", "PUBLIC_API_URL=https://$domain/gateway", "PUBLIC_KEYCLOAK_URL=https://$domain/auth"
Set-Content $envFile $lines -Encoding ascii

# 3) Realm Keycloak : ajouter l'adresse publique (copie de l'original gardée)
$realmPath = "keycloak/ebank-realm.json"
if (-not (Test-Path "$realmPath.orig")) { Copy-Item $realmPath "$realmPath.orig" }
$realm = Get-Content "$realmPath.orig" -Raw -Encoding utf8 | ConvertFrom-Json
foreach ($c in $realm.clients) {
  if ($c.clientId -eq "ebank-angular") {
    $c.redirectUris = @($c.redirectUris) + "https://$domain/*"
    $c.webOrigins = @($c.webOrigins) + "https://$domain"
    $c.attributes.'post.logout.redirect.uris' = $c.attributes.'post.logout.redirect.uris' + "##https://$domain/*"
  }
}
$json = $realm | ConvertTo-Json -Depth 100
[IO.File]::WriteAllText((Resolve-Path $realmPath), $json, (New-Object Text.UTF8Encoding $false))

# 4) Keycloak relit le realm : on repart d'un Keycloak neuf, puis on lance tout
docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml -f deploy/docker-compose.tunnel.yml rm -sf keycloak
docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml -f deploy/docker-compose.tunnel.yml up -d --build
Write-Host ""
Write-Host "eBankBot sera en ligne dans 2-3 minutes : $url"
Write-Host "Attention : l'adresse change à chaque redémarrage du tunnel."
