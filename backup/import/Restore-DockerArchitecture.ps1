<#
.SYNOPSIS
    Restaure des images et des volumes Docker à partir d'une sauvegarde
    CAMRAIL_DOCKER_BACKUP sur un nouveau PC.

.DESCRIPTION
    Ce script :
      1. Charge (docker load) toutes les images .tar trouvées dans
         <BackupRoot>\images
      2. Recrée les volumes Docker nécessaires (docker volume create)
      3. Restaure le contenu de chaque volume à partir de l'archive
         .tar.gz correspondante dans <BackupRoot>\volumes
         (via un conteneur alpine qui extrait l'archive dans le volume)

    Si plusieurs sauvegardes existent pour un même volume (plusieurs
    horodatages), la plus récente est utilisée automatiquement.

.NOTES
    - Nécessite que Docker soit installé et que le daemon Docker tourne
      sur le nouveau PC.
    - Le dossier de sauvegarde doit conserver la structure :
        <BackupRoot>\images\*.tar
        <BackupRoot>\volumes\*.tar.gz
#>

param(
    [string]$BackupRoot = "E:\Projet RDA\CAMRAIL_DOCKER_BACKUP",

    [string[]]$Volumes = @(
        "camrail-simulation_keycloak_data",
        "camrail-simulation_minio_storage",
        "camrail-simulation_n8n_data",
        "camrail-simulation_ollama_data",
        "camrail-simulation_qdrant_storage"
    ),

    [string]$HelperImage = "alpine:latest",

    # Ecrase le contenu d'un volume déjà existant sans demander confirmation
    [switch]$Force
)

$ImagesFolder  = Join-Path $BackupRoot "images"
$VolumesFolder = Join-Path $BackupRoot "volumes"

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

if (-not (Test-Path -LiteralPath $ImagesFolder)) {
    Write-Warning "Dossier d'images introuvable : $ImagesFolder (étape ignorée)"
}
if (-not (Test-Path -LiteralPath $VolumesFolder)) {
    Write-Warning "Dossier de volumes introuvable : $VolumesFolder (étape ignorée)"
}

function Convert-ToDockerPath {
    param([string]$WindowsPath)
    $full = (Resolve-Path -LiteralPath $WindowsPath).Path
    $drive = $full.Substring(0,1).ToLower()
    $rest = $full.Substring(2) -replace '\\', '/'
    return "/$drive$rest"
}

$imageResults  = @()
$volumeResults = @()

# --- 1. Restauration des images ---------------------------------------------

if (Test-Path -LiteralPath $ImagesFolder) {
    Write-Host "`n=== Chargement des images Docker ===" -ForegroundColor Cyan

    $tarFiles = Get-ChildItem -LiteralPath $ImagesFolder -Filter "*.tar" -File
    if (-not $tarFiles) {
        Write-Warning "Aucun fichier .tar trouvé dans $ImagesFolder"
    }

    foreach ($tar in $tarFiles) {
        Write-Host "Chargement de : $($tar.Name)"
        docker load -i $tar.FullName
        if ($LASTEXITCODE -eq 0) {
            $imageResults += [PSCustomObject]@{ Fichier = $tar.Name; Statut = "OK" }
        } else {
            Write-Warning "Echec du chargement de '$($tar.Name)'."
            $imageResults += [PSCustomObject]@{ Fichier = $tar.Name; Statut = "ECHEC" }
        }
    }
}

# --- 2. Préparation de l'image helper pour l'extraction des volumes --------

if (Test-Path -LiteralPath $VolumesFolder) {
    $helperExists = docker images --format "{{.Repository}}:{{.Tag}}" | Where-Object { $_ -eq $HelperImage }
    if (-not $helperExists) {
        Write-Host "`nTéléchargement de l'image helper '$HelperImage'..." -ForegroundColor Cyan
        docker pull $HelperImage | Out-Null
    }

    $volumesDockerPath = Convert-ToDockerPath -WindowsPath $VolumesFolder

    Write-Host "`n=== Restauration des volumes Docker ===" -ForegroundColor Cyan

    foreach ($volume in $Volumes) {

        Write-Host "`n--- Volume : $volume ---" -ForegroundColor Yellow

        # Cherche l'archive la plus récente correspondant à ce volume
        $archive = Get-ChildItem -LiteralPath $VolumesFolder -Filter "${volume}_*.tar.gz" -File |
                   Sort-Object LastWriteTime -Descending |
                   Select-Object -First 1

        if (-not $archive) {
            Write-Warning "Aucune archive trouvée pour '$volume' dans $VolumesFolder. Ignoré."
            $volumeResults += [PSCustomObject]@{ Volume = $volume; Statut = "ECHEC (archive introuvable)" }
            continue
        }

        Write-Host "Archive utilisée : $($archive.Name)"

        # Crée le volume s'il n'existe pas déjà
        $existingVolume = docker volume ls --format "{{.Name}}" | Where-Object { $_ -eq $volume }
        if (-not $existingVolume) {
            Write-Host "Création du volume '$volume'..."
            docker volume create $volume | Out-Null
        } elseif (-not $Force) {
            $answer = Read-Host "Le volume '$volume' existe déjà. Ecraser son contenu ? (o/N)"
            if ($answer -notmatch '^[oOyY]') {
                Write-Host "Volume '$volume' ignoré."
                $volumeResults += [PSCustomObject]@{ Volume = $volume; Statut = "IGNORE (existant)" }
                continue
            }
        }

        # Extrait l'archive dans le volume (vide le volume au préalable)
        docker run --rm `
            -v "${volume}:/volume_data" `
            -v "${volumesDockerPath}:/backup:ro" `
            $HelperImage `
            sh -c "rm -rf /volume_data/* /volume_data/..?* /volume_data/.[!.]* 2>/dev/null; tar xzf /backup/$($archive.Name) -C /volume_data"

        if ($LASTEXITCODE -eq 0) {
            Write-Host "OK" -ForegroundColor Green
            $volumeResults += [PSCustomObject]@{ Volume = $volume; Statut = "OK ($($archive.Name))" }
        } else {
            Write-Warning "Echec de la restauration du volume '$volume'."
            $volumeResults += [PSCustomObject]@{ Volume = $volume; Statut = "ECHEC (extraction)" }
        }
    }
}

# --- Récapitulatif -----------------------------------------------------------

Write-Host "`n=== Récapitulatif images ===" -ForegroundColor Cyan
$imageResults | Format-Table -AutoSize

Write-Host "`n=== Récapitulatif volumes ===" -ForegroundColor Cyan
$volumeResults | Format-Table -AutoSize

Write-Host "`nRestauration terminée. Vous pouvez maintenant relancer votre stack (ex: docker compose up -d)." -ForegroundColor Green
