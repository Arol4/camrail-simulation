<#
.SYNOPSIS
    Sauvegarde une liste de volumes Docker sous forme de fichiers .tar.gz.

.DESCRIPTION
    Pour chaque volume, ce script lance un conteneur temporaire (alpine)
    qui monte le volume en lecture seule et le dossier de destination,
    puis exécute "tar czf" pour compresser le contenu du volume.

.NOTES
    - Nécessite que Docker soit installé et que le daemon Docker tourne.
    - L'image "alpine" sera téléchargée automatiquement si absente.
    - Il est recommandé d'arrêter les conteneurs utilisant ces volumes
      avant la sauvegarde pour garantir des données cohérentes
      (voir le paramètre -StopContainers).
#>

param(
    [string]$DestinationFolder = "D:\Projet RDA\CAMRAIL_DOCKER_BACKUP\volumes",

    [string[]]$Volumes = @(
        "camrail-simulation_keycloak_data",
        "camrail-simulation_minio_storage",
        "camrail-simulation_n8n_data",
        "camrail-simulation_ollama_data",
        "camrail-simulation_qdrant_storage"
    ),

    # Image utilisée pour monter le volume et faire l'archive
    [string]$HelperImage = "alpine:latest",

    # Si activé, tente d'arrêter les conteneurs qui utilisent le volume
    # avant la sauvegarde, puis les redémarre après (cohérence des données)
    [switch]$StopContainers
)

# --- Vérifications préalables ---------------------------------------------

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error "Docker n'est pas trouvé dans le PATH. Vérifiez que Docker Desktop est installé et lancé."
    exit 1
}

try {
    docker info *> $null
    if ($LASTEXITCODE -ne 0) { throw "Le démon Docker ne répond pas." }
} catch {
    Write-Error "Impossible de contacter le démon Docker : $_"
    exit 1
}

# --- Préparation du dossier de destination ---------------------------------

if (-not (Test-Path -LiteralPath $DestinationFolder)) {
    Write-Host "Création du dossier de destination : $DestinationFolder" -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $DestinationFolder -Force | Out-Null
}

# Docker (via Docker Desktop) attend des chemins au format Unix pour les
# montages sur un volume Windows ; on convertit "D:\..." en "/d/...".
function Convert-ToDockerPath {
    param([string]$WindowsPath)
    $full = (Resolve-Path -LiteralPath $WindowsPath).Path
    $drive = $full.Substring(0,1).ToLower()
    $rest = $full.Substring(2) -replace '\\', '/'
    return "/$drive$rest"
}

$destDockerPath = Convert-ToDockerPath -WindowsPath $DestinationFolder

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

# --- S'assure que l'image helper est disponible -----------------------------

$helperExists = docker images --format "{{.Repository}}:{{.Tag}}" | Where-Object { $_ -eq $HelperImage }
if (-not $helperExists) {
    Write-Host "Téléchargement de l'image helper '$HelperImage'..." -ForegroundColor Cyan
    docker pull $HelperImage | Out-Null
}

# --- Boucle de sauvegarde ----------------------------------------------------

$results = @()

foreach ($volume in $Volumes) {

    Write-Host "`n=== Traitement du volume : $volume ===" -ForegroundColor Yellow

    # Vérifie que le volume existe
    $existing = docker volume ls --format "{{.Name}}" | Where-Object { $_ -eq $volume }
    if (-not $existing) {
        Write-Warning "Le volume '$volume' n'existe pas. Ignoré."
        $results += [PSCustomObject]@{ Volume = $volume; Statut = "ECHEC (introuvable)"; Fichier = $null }
        continue
    }

    # Repère les conteneurs utilisant ce volume (pour arrêt éventuel)
    $usingContainers = @()
    if ($StopContainers) {
        $usingContainers = docker ps -q --filter "volume=$volume"
        if ($usingContainers) {
            Write-Host "Arrêt des conteneurs utilisant ce volume avant sauvegarde..." -ForegroundColor DarkYellow
            docker stop $usingContainers | Out-Null
        }
    }

    $archiveName = "${volume}_$timestamp.tar.gz"
    $archivePathWindows = Join-Path $DestinationFolder $archiveName

    Write-Host "Sauvegarde vers : $archivePathWindows"

    docker run --rm `
        -v "${volume}:/volume_data:ro" `
        -v "${destDockerPath}:/backup" `
        $HelperImage `
        sh -c "tar czf /backup/$archiveName -C /volume_data ."

    $success = ($LASTEXITCODE -eq 0) -and (Test-Path -LiteralPath $archivePathWindows)

    if ($success) {
        $size = "{0:N2} MB" -f ((Get-Item $archivePathWindows).Length / 1MB)
        Write-Host "OK - $size" -ForegroundColor Green
        $results += [PSCustomObject]@{ Volume = $volume; Statut = "OK ($size)"; Fichier = $archivePathWindows }
    } else {
        Write-Warning "Echec de la sauvegarde du volume '$volume'."
        $results += [PSCustomObject]@{ Volume = $volume; Statut = "ECHEC (tar)"; Fichier = $archivePathWindows }
    }

    # Redémarre les conteneurs arrêtés
    if ($StopContainers -and $usingContainers) {
        Write-Host "Redémarrage des conteneurs..." -ForegroundColor DarkYellow
        docker start $usingContainers | Out-Null
    }
}

# --- Récapitulatif -----------------------------------------------------------

Write-Host "`n=== Récapitulatif ===" -ForegroundColor Cyan
$results | Format-Table -AutoSize
