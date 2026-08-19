# CAMRAIL Simulation

Stack Docker locale simulant les briques nécessaires au portail CAMRAIL : recherche vectorielle, stockage documentaire, gestion des accès, orchestration des flux IA et exécution locale de modèles.

## Prerequis

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) ou Docker Engine
- Docker Compose v2 (`docker compose`)

## Demarrage

Depuis la racine du repository :

```bash
docker compose up -d
```

Vérifier l'état des services :

```bash
docker compose ps
```

Arrêter la stack sans supprimer les données :

```bash
docker compose down
```

Les données sont conservées dans des volumes Docker nommés. Pour supprimer également les données persistées :

```bash
docker compose down -v
```

## Services

| Service | Rôle | Accès local |
| --- | --- | --- |
| Qdrant | Base vectorielle pour l'indexation des textes normatifs | [http://localhost:6333](http://localhost:6333) |
| MinIO / KALATI | Stockage documentaire compatible S3 | API : [http://localhost:9000](http://localhost:9000) · Console : [http://localhost:9001](http://localhost:9001) |
| Keycloak | Simulation de l'Active Directory et gestion des accès | [http://localhost:8080](http://localhost:8080) |
| n8n | Orchestration des flux IA et intégrations | [http://localhost:5678](http://localhost:5678) |
| Ollama | Exécution locale des embeddings et des LLM | [http://localhost:11434](http://localhost:11434) |

## Identifiants de developpement

Les identifiants suivants sont définis directement dans `docker-compose.yml` :

- **MinIO** : utilisateur `camrail_admin`, mot de passe `CamrailPassword2026!`
- **Keycloak** : utilisateur `admin`, mot de passe `admin`

Ces valeurs sont destinées uniquement à un environnement local de simulation. Elles doivent être remplacées par des variables d'environnement ou un gestionnaire de secrets avant tout déploiement partagé ou de production.

## Ollama

Le service Ollama est démarré sans modèle préchargé. Après le démarrage, télécharger le modèle nécessaire, par exemple :

```bash
docker exec -it camrail_ollama ollama pull nom-du-modele
```

Lister les modèles disponibles :

```bash
docker exec -it camrail_ollama ollama list
```

## Diagnostic

Afficher les logs d'un service :

```bash
docker compose logs -f <service>
```

Exemple :

```bash
docker compose logs -f n8n
```

Afficher les logs de toute la stack :

```bash
docker compose logs -f
```

## Structure

```text
.
├── docker-compose.yml
└── README.md
```

Les images utilisent actuellement le tag `latest`. Pour garantir des déploiements reproductibles, il est recommandé de les remplacer par des versions explicitement pinnees.
