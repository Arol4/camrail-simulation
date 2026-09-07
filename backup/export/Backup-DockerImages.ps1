<#
.SYNOPSIS
    Sauvegarde une liste d'images Docker sous forme de fichiers .tar.

.DESCRIPTION
    Ce script utilise "docker save" pour exporter chaque image Docker listée
    vers un fichier .tar dans le dossier de destination. Le nom du fichier
    est dérivé du nom de l'image (les caractères non valides pour un nom
    de fichier sont remplacés par "_").

.NOTES
    - Nécessite que Docker soit installé et que le daemon Docker tourne.
    - Les images doivent déjà être présentes localement (docker images),
      sinon le script tente de les "pull" avant la sauvegarde.
#>

param(
    [string]$DestinationFolder = "D:\Projet RDA\CAMRAIL_DOCKER_BACKUP\images",

    [string[]]$Images = @(
        "quay.io/keycloak/keycloak:latest",
        "camrail-simulation-n8n",
        "ollama/ollama:latest",
        "qdrant/qdrant:latest",
        "minio/minio:latest"
    )
)

# --- Vérifications préalables ---------------------------------------------

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error "Docker n'est pas trouvé dans le PATH. Vérifiez que Docker Desktop est installé et lancé."
    exit 1
}

try {
    docker info *> $null
    if ($LASTEXITCODE -ne 0) {
        throw "Le démon Docker ne répond pas."
    }
} catch {
    Write-Error "Impossible de contacter le démon Docker : $_"
    exit 1
}

# --- Préparation du dossier de destination ---------------------------------

if (-not (Test-Path -LiteralPath $DestinationFolder)) {
    Write-Host "Création du dossier de destination : $DestinationFolder" -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $DestinationFolder -Force | Out-Null
}

# Horodatage pour différencier les sauvegardes successives (optionnel)
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

# --- Fonction utilitaire : nom de fichier sûr ------------------------------

function Get-SafeFileName {
    param([string]$Name)
    $invalidChars = [System.IO.Path]::GetInvalidFileNameChars() -join ''
    $pattern = "[{0}]" -f [System.Text.RegularExpressions.Regex]::Escape($invalidChars)
    # Remplace aussi les "/" et ":" (non gérés par GetInvalidFileNameChars sur certains OS)
    $clean = $Name -replace '[\/:]', '_'
    $clean = [System.Text.RegularExpressions.Regex]::Replace($clean, $pattern, "_")
    return $clean
}

# --- Boucle de sauvegarde ----------------------------------------------------

$results = @()

foreach ($image in $Images) {

    Write-Host "`n=== Traitement de l'image : $image ===" -ForegroundColor Yellow

    # Vérifie si l'image existe localement, sinon tente un pull
    $existing = docker images --format "{{.Repository}}:{{.Tag}}" | Where-Object { $_ -eq $image }
    if (-not $existing -and $image -notmatch ':') {
        # Cas d'une image locale sans tag explicite (ex: build custom "camrail-simulation-n8n")
        $existing = docker images --format "{{.Repository}}" | Where-Object { $_ -eq $image }
    }

    if (-not $existing) {
        Write-Host "Image non trouvée localement, tentative de récupération (docker pull)..." -ForegroundColor DarkYellow
        docker pull $image
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Impossible de récupérer l'image '$image'. Elle est peut-être locale/custom et introuvable sur un registre. Vérifiez qu'elle existe via 'docker images'."
            $results += [PSCustomObject]@{ Image = $image; Statut = "ECHEC (introuvable)"; Fichier = $null }
            continue
        }
    }

    $safeName = Get-SafeFileName -Name $image
    $tarFile = Join-Path $DestinationFolder "$safeName`_$timestamp.tar"

    Write-Host "Sauvegarde vers : $tarFile"
    docker save -o $tarFile $image

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $tarFile)) {
        $size = "{0:N2} MB" -f ((Get-Item $tarFile).Length / 1MB)
        Write-Host "OK - $size" -ForegroundColor Green
        $results += [PSCustomObject]@{ Image = $image; Statut = "OK ($size)"; Fichier = $tarFile }
    } else {
        Write-Warning "Echec de la sauvegarde de '$image'."
        $results += [PSCustomObject]@{ Image = $image; Statut = "ECHEC (docker save)"; Fichier = $tarFile }
    }
}

# --- Récapitulatif -----------------------------------------------------------

Write-Host "`n=== Récapitulatif ===" -ForegroundColor Cyan
$results | Format-Table -AutoSize
