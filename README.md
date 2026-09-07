# CAMRAIL Simulation

Projet de démonstration Docker local destiné à simuler une architecture CAMRAIL orientée IA : stockage documentaire, indexation vectorielle, gestion d'accès, orchestration de workflows et exécution locale de modèles LLM.

## Objet du projet

Cette pile permet de reproduire rapidement un environnement de développement local avec :

- Qdrant pour la recherche vectorielle et l'indexation sémantique
- MinIO pour le stockage documentaire compatible S3
- Keycloak pour simuler la gestion des accès et une identité centralisée
- n8n pour orchestrer les workflows IA et les intégrations
- Ollama pour exécuter des modèles locaux en autonomie

Le dépôt inclut aussi des scripts de sauvegarde et de restauration de l'architecture Docker afin de pouvoir reconstruire l'environnement sur un autre poste ou dans un contexte de reprise.

## Prérequis

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) ou Docker Engine
- Docker Compose v2 (`docker compose`)
- Git

## Structure du dépôt

```text
.
├── docker-compose.yml
├── README.md
├── n8n/
│   └── Dockerfile
├── backup/
│   ├── export/
│   │   └── Backup-DockerImages.ps1
│   └── import/
│       └── Restore-DockerArchitecture.ps1
└── .git/
```

## Démarrage rapide

Depuis la racine du projet :

```bash
docker compose up -d --build
```

Vérifier l'état des services :

```bash
docker compose ps
```

Suivre les logs :

```bash
docker compose logs -f
```

Arrêter la pile sans supprimer les données persistées :

```bash
docker compose down
```

Supprimer aussi les volumes pour repartir complètement de zéro :

```bash
docker compose down -v
```

## Services et accès locaux

| Service | Rôle | Accès local |
| --- | --- | --- |
| Qdrant | Base vectorielle / recherche sémantique | [http://localhost:6333](http://localhost:6333) |
| MinIO / KALATI | Stockage documentaire compatible S3 | API : [http://localhost:9000](http://localhost:9000) · Console : [http://localhost:9001](http://localhost:9001) |
| Keycloak | Simulation de l'Active Directory / IAM | [http://localhost:8080](http://localhost:8080) |
| n8n | Orchestration des workflows IA | [http://localhost:5678](http://localhost:5678) |
| Ollama | Modèles LLM et embeddings locaux | [http://localhost:11434](http://localhost:11434) |

## Conteneurs Docker observés

Le fichier `docker-compose.yml` définit les conteneurs suivants :

- `camrail_vector_db` → Qdrant
- `camrail_kalati_portal` → MinIO
- `camrail_ad_mock` → Keycloak
- `camrail_n8n` → n8n
- `camrail_ollama` → Ollama

## Identifiants de développement

Les valeurs de configuration suivantes sont définies dans le fichier `docker-compose.yml` :

- MinIO : utilisateur `camrail_admin`, mot de passe `CamrailPassword2026!`
- Keycloak : utilisateur `admin`, mot de passe `admin`

> Ces identifiants sont destinés uniquement à un environnement local de démonstration. Avant tout partage ou mise en production, il faut les remplacer par des variables d'environnement ou des secrets sécurisés.

## Utilisation de Ollama

Le service Ollama démarre sans modèle préchargé. Pour télécharger un modèle, utiliser :

```bash
docker exec -it camrail_ollama ollama pull nom-du-modele
```

Exemple :

```bash
docker exec -it camrail_ollama ollama pull llama3.2
```

Lister les modèles disponibles :

```bash
docker exec -it camrail_ollama ollama list
```

Vérifier l'état du service :

```bash
docker compose logs -f ollama
```

## Gestion des volumes et persistance

Les données sont conservées dans les volumes Docker suivants :

- `qdrant_storage`
- `minio_storage`
- `n8n_data`
- `ollama_data`
- `keycloak_data`

Ces volumes permettent de conserver les données entre les redémarrages de la stack. Pour repartir complètement de zéro :

```bash
docker compose down -v
```

## Sauvegarde et restauration

Le dossier `backup` contient des scripts PowerShell pour sauvegarder et restaurer l'architecture Docker.

### Sauvegarder les images Docker

Script : `backup/export/Backup-DockerImages.ps1`

```powershell
powershell -ExecutionPolicy Bypass -File .\backup\export\Backup-DockerImages.ps1
```

Ce script exporte les images listées vers des fichiers `.tar` dans un dossier de destination configuré dans le script.

### Restaurer les images et les volumes

Script : `backup/import/Restore-DockerArchitecture.ps1`

```powershell
powershell -ExecutionPolicy Bypass -File .\backup\import\Restore-DockerArchitecture.ps1
```

Ce script charge les images sauvegardées, recrée les volumes Docker et restaure leur contenu à partir des archives disponibles.

## Diagnostic et dépannage

Voir les logs d'un service :

```bash
docker compose logs -f <service>
```

Exemple :

```bash
docker compose logs -f n8n
```

Vérifier les conteneurs actifs :

```bash
docker ps
```

Relancer un service :

```bash
docker compose restart <service>
```

## Points d'attention

- Les images utilisent actuellement le tag `latest`. Pour une meilleure reproductibilité, il serait préférable de les pinner sur des versions explicites.
- Ce projet est conçu pour un environnement local de démonstration. Il n'est pas prêt pour un usage public sans renforcement de sécurité et de configuration.
- Le service n8n est construit localement depuis `./n8n/Dockerfile` et installe `mammoth` pour les traitements de documents.

## Prochaines étapes possibles

- ajouter des variables d'environnement et des secrets
- renforcer la configuration Keycloak
- précharger des workflows n8n et des modèles Ollama
- préparer un environnement de recette ou de test plus structuré
- documenter les flux métiers et les intégrations entre services
