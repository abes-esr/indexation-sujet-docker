# 🐳 indexation-sujet-docker : Orchestration & Fiche d'Exploitation de la Plateforme INDEXATION_SUJET

[![Docker Pulls](https://img.shields.io/docker/pulls/abesesr/indexation-sujet.svg)](https://hub.docker.com/r/abesesr/indexation-sujet/)

Configuration Docker Compose et **fiche d'exploitation standard** de la plateforme **INDEXATION_SUJET** (**I**ndexation **A**utomatique **R**AMEAU) conçue et maintenue par l'**ABES** (Agence Bibliographique de l'Enseignement Supérieur). Ce document est conforme à la [politique informatique de l'ABES](https://politique-informatique.abes.fr/docs/dev/documentation/#documentation-administrateur--fiche-dexploitation).

---

## 📌 Sommaire

- [1. Description brève du projet](#1-description-brève-du-projet)
- [2. Liens vers les autres dépôts du projet](#2-liens-vers-les-autres-dépôts-du-projet)
- [3. Architecture de la pile, Services & Points d'accès](#3-architecture-de-la-pile-services--points-daccès)
- [4. Explications des variables d'environnement (`.env`)](#4-explications-des-variables-denvironnement-env)
- [5. Diagramme d'architecture](#5-diagramme-darchitecture)
- [6. Procédure de déploiement & Cycle de vie de la plateforme](#6-procédure-de-déploiement--cycle-de-vie-de-la-plateforme)
- [7. Procédure de supervision](#7-procédure-de-supervision)
- [8. Procédure de restauration globale](#8-procédure-de-restauration-globale)

---

## 1. Description brève du projet

Le dépôt **`indexation-sujet-docker`** constitue le cœur d'orchestration d'infrastructure et d'exploitation de la plateforme **INDEXATION_SUJET** (**I**ndexation **A**utomatique **R**AMEAU).

C'est l'**unique composant déployé sur les serveurs hôtes de l'ABES** (`donut-test` et `donut-prod` dans le répertoire d'exploitation `/opt/pod/indexation-sujet-docker/`). Il orchestre l'ensemble des conteneurs interconnectés via Docker Compose : l'API d'inférence FastAPI (`indexation-sujet-api`), la base vectorielle dense (`indexation-sujet-qdrant`), le moteur LLM local (`indexation-sujet-llm`) et le microservice de vectorisation (`indexation-sujet-vectorisation`).

Ce dépôt centralise la configuration d'infrastructure, le montage des volumes persistants, l'allocation des ressources matérielles (GPU/RAM/CPU), ainsi que les procédures de déploiement, de supervision et de restauration de la plateforme.

---

## 2. Liens vers les autres dépôts du projet

La plateforme INDEXATION_SUJET est découpée en plusieurs modules complémentaires hébergés sur l'organisation GitHub [abes-esr](https://github.com/abes-esr) :

| Dépôt GitHub                                                                                     | Rôle & Description                                                                                                                  |
| :----------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------- |
| [**indexation-sujet-docker**](https://github.com/abes-esr/indexation-sujet-docker)               | **Ce dépôt d'infrastructure** : Orchestration Docker Compose et exploitation globale sur les serveurs `donut-test` et `donut-prod`. |
| [**indexation-sujet-api**](https://github.com/abes-esr/indexation-sujet-api)                     | Service web d'inférence FastAPI exposant les endpoints de suggestion d'indexation sujet RAMEAU.                                     |
| [**indexation-sujet-vectorisation**](https://github.com/abes-esr/indexation-sujet-vectorisation) | Pipeline de calcul vectoriel (embeddings Sentence-Transformers) et peuplement des collections Qdrant.                               |
| [**indexation-sujet-batch-docker**](https://github.com/abes-esr/indexation-sujet-batch-docker)   | Environnement Docker d'orchestration pour l'exécution des traitements par lots et interfaces de mise à jour.                        |
| [**indexation-sujet-batch**](https://github.com/abes-esr/indexation-sujet-batch)                 | Extraction, transformation et génération des dumps de données d'autorités RAMEAU et notices bibliographiques Sudoc.                 |
| [**indexation-sujet-script-winibw**](https://github.com/abes-esr/indexation-sujet-script-winibw) | Script client (VBScript) s'intégrant au logiciel de catalogage **WinIBW** pour interroger l'API depuis le poste des catalogueurs.   |

---

## 3. Architecture de la pile, Services & Points d'accès

### Tableau des services & Points d'accès (Swagger / Dashboards)

| Service                              | Rôle & Fonction                                                       | Environnement de Test (`donut-test`)       | Environnement de Production (`donut-prod`) |
| :----------------------------------- | :-------------------------------------------------------------------- | :----------------------------------------- | :----------------------------------------- |
| **`indexation-sujet-api`**           | API REST FastAPI de suggestion d'indexation sujet (Swagger UI)        | `http://donut-test.abes.fr:8071/docs`      | `http://donut-prod.abes.fr:8071/docs`      |
| **`indexation-sujet-vectorisation`** | Pipeline de calcul d'embeddings et ingestion vectorielle (Swagger UI) | `http://donut-test.abes.fr:8100/docs`      | `http://donut-prod.abes.fr:8100/docs`      |
| **`indexation-sujet-qdrant`**        | Base de données vectorielle dense (Dashboard web)                     | `http://donut-test.abes.fr:6333/dashboard` | `http://donut-prod.abes.fr:6333/dashboard` |
| **`indexation-sujet-llm`**           | Moteur d'inférence LLM local Llama 3.1 (filtrage contextuel)          | _(API interne conteneur :11434)_           | _(API interne conteneur :11434)_           |

### Réseau interne Docker (Bridge)

Les conteneurs communiquent à travers le réseau bridge créé automatiquement par Docker Compose pour la pile (`indexation-sujet-docker_default`), sans création manuelle :

- **Résolution DNS automatique** : Les conteneurs s'appellent par leur nom de service (ex. `http://indexation-sujet-qdrant:6333` ou `http://indexation-sujet-llm:11434`).
- **Isolation sécurisée** : Les échanges internes d'inférence (FastAPI ↔ Qdrant et FastAPI ↔ Ollama) transitent de manière étanche au sein du réseau Docker bridge.

### Volumes persistants montés sur l'hôte

Tous les volumes applicatifs sont rattachés au répertoire local `./volumes`, monté dans `/app/data` :

- [`./volumes/csv/`](./volumes/csv/) : Référentiels d'autorités RAMEAU sous forme tabulaire (`rameau_ancestors_df.csv`, `rameau_parents.csv`, `rameau_subdivisionsONLY.csv`).
- [`./volumes/pkl/`](./volumes/pkl/) : Caches sérialisés Python (fichiers `.pkl`) contenant les graphes, hiérarchies et dictionnaires RAMEAU précalculés.
- [`./volumes/history/`](./volumes/history/) : Historique et traçabilité des requêtes d'indexation soumises à l'API.
- [`./volumes/responses/`](./volumes/responses/) : Archivage et sauvegarde des réponses d'inférence générées (formats JSON / Unimarc).
- [`./volumes/qdrant/storage/`](./volumes/qdrant/) : Stockage physique permanent des vecteurs d'embeddings, segments et index HNSW de Qdrant (`/qdrant/storage`).
- [`./volumes/ollama/`](./volumes/ollama/) : Poids des modèles de langage téléchargés (`/root/.ollama`), évitant tout retéléchargement au redémarrage.

---

## 4. Explications des variables d'environnement (`.env`)

La configuration est centralisée dans le fichier [`.env`](./.env), créé à partir du gabarit [`.env-dist`](./.env-dist). Seules les variables nécessaires à l'orchestration des conteneurs et au dimensionnement des ressources système sont listées ci-dessous :

| Variable                                     | Description & Rôle                                                                    | Exemple de valeur                            |
| :------------------------------------------- | :------------------------------------------------------------------------------------ | :------------------------------------------- |
| **`MEM_LIMIT`**                              | Limite maximale de mémoire vive autorisée par conteneur                               | `8g`                                         |
| **`CPU_LIMIT`**                              | Nombre maximal de cœurs CPU alloués par conteneur                                     | `8`                                          |
| **`ENABLE_GPU`**                             | Activation du support matériel GPU NVIDIA (`true` ou `false`)                         | `false` ou `true`                            |
| **`NVIDIA_VISIBLE_DEVICES`**                 | Identifiant(s) des cartes GPU accessibles aux conteneurs                              | `all`                                        |
| **`INDEXATION_SUJET_API_VERSION`**           | Tag Docker Hub de l'image `abesesr/indexation-sujet` pour le service API              | `test-api` ou `prod-api`                     |
| **`INDEXATION_SUJET_VECTORISATION_VERSION`** | Tag Docker Hub de l'image `abesesr/indexation-sujet` pour le service de vectorisation | `test-vectorisation` ou `prod-vectorisation` |
| **`INDEXATION_SUJET_QDRANT_VERSION`**        | Version de l'image officielle Qdrant                                                  | `v1.19.1` ou `latest`                        |
| **`INDEXATION_SUJET_API_HTTP_PORT`**         | Port d'écoute hôte exposé pour l'API FastAPI                                          | `8071`                                       |
| **`INDEXATION_SUJET_API_ROOT_PATH`**         | Préfixe de chemin derrière le reverse proxy (pour `/docs` et `/openapi.json`)         | `/api/v1` (vide en local)                    |
| **`INDEXATION_SUJET_VECTORISATION_PORT`**    | Port d'écoute hôte exposé pour le service de vectorisation                            | `8100`                                       |
| **`INDEXATION_SUJET_QDRANT_PORT`**           | Port d'écoute hôte exposé pour la base Qdrant                                         | `6333`                                       |
| **`INDEXATION_SUJET_LLM_PORT`**              | Port d'écoute hôte exposé pour le serveur LLM                                         | `11434`                                      |

> ⚠️ **Sécurité** : Le fichier `.env` contient des configurations spécifiques à la machine et des clés sensibles. Il ne doit **jamais être commité** sur GitHub et est ignoré par le [`.gitignore`](./.gitignore).

---

## 5. Diagramme d'architecture

```text
┌──────────────────────────────────────────────────────────────────────────────────────────────────┐
│                                CLIENTS, BATCHS & SUPERVISION                                     │
│                                                                                                  │
│  ┌──────────────────┐  ┌──────────────────┐  ┌───────────────────────┐  ┌─────────────────────┐  │
│  │ Client WinIBW    │  │ Navigateur Web   │  │ indexation-sujet-batch        │  │ Supervision ABES    │  │
│  │(Catalogage Sudoc)│  │(Catalogueur/Adm.)│  │ (diplotaxis*.abes.fr) │  │(diplotaxis7-*.abes) │  │
│  └────────┬─────────┘  └────────┬─────────┘  └───────────┬───────────┘  └──────────▲──────────┘  │
└───────────┼─────────────────────┼────────────────────────┼─────────────────────────┼─────────────┘
            │ HTTP :8071          │ HTTP :8071 / :6333     │ HTTP POST :8100         │ Logs Filebeat
            │ (Indexation)        │ / :29999               │ (/init|update/upload)   │ & Métriques
            ▼                     ▼                        │ (Dumps CSV RAMEAU)      │
┌──────────────────────────────────────────────────────────┼─────────────────────────┼─────────────┐
│ SERVEUR HÔTE ABES (donut-test.abes.fr / donut-prod.abes.fr)                        │             │
│ Répertoire d'exploitation : /opt/pod/indexation-sujet-docker/         │                         │             │
│                                                          │                         │             │
│  PORTS COMPOSE EXPOSÉS :  :8071 (API)   :6333 (Qdrant)   │    :11434 (LLM)   :8100 (Vect.)       │
│  ────────────────────────────────────────────────────────┼────────────────────────────────────   │
│                                                          │                                       │
│  PILE DOCKER COMPOSE indexation-sujet-docker (Réseau bridge : défaut de la pile Compose)                                │
│                                                          │                                       │
│  ┌───────────────────────┐             ┌─────────────────┼──────┐                                │
│  │       indexation-sujet-api         │◄────gRPC────┤       indexation-sujet-qdrant│      │                                │
│  │ (abesesr/indexation-sujet:*-api)   │──Recherche─►│    (qdrant/qdrant)     │                                │
│  │ Port interne : 8071   │    :6333    │ Port interne : 6333    │                                │
│  └──────────▲────────────┘             └───────────▲─────┼──────┘                                │
│             │                                      │     │                                       │
│             │ Filtrage sémantique                  │     │ Téléversement CSV                     │
│             │ & Inférence LLM                      │     ▼ /init/upload /update/upload           │
│             │                                      │                                             │
│  ┌──────────┴────────────┐             ┌───────────┴────────────┐                                │
│  │        indexation-sujet-llm        │             │   indexation-sujet-vectorisation    │                                │
│  │    (ollama/ollama)    │             │(abesesr/indexation-sujet:*-vector.) │                                │
│  │ Port interne : 11434  │             │ Port interne : 8100    │                                │
│  └───────────────────────┘             └───────────┬────────────┘                                │
│                                                    │                                             │
│  ──────────────────────────────────────────────────┼───────────────────────────────────────────  │
│  SERVICE D'INFRASTRUCTURE HÔTE (HORS COMPOSE)      │                                             │
│                                                    │                                             │
│  ┌───────────────────────────────────────────────┐ │                                             │
│  │ dozzle (logs hôte) :29999                     │ │                                             │
│  │ Surveillance directe du socket Docker hôte    │ │                                             │
│  └──────────────────────┬────────────────────────┘ │                                             │
│                         │                          │                                             │
│  ───────────────────────┼──────────────────────────┼───────────────────────────────────────────  │
│  VOLUMES PERSISTANTS HÔTE (/opt/pod/indexation-sujet-docker/volumes/)                                         │
│                         │                          │                                             │
│   ├── volumes/csv/      │ ──► [/app/data/csv] Référentiels RAMEAU (ancestors, parents, subs)     │
│   ├── volumes/pkl/      │ ──► [/app/data/pkl] Graphes et dictionnaires sérialisés (.pkl)         │
│   ├── volumes/history/  │ ──► [/app/data/history] Historique des requêtes d'inférence            │
│   ├── volumes/responses/│ ──► [/app/data/responses] Archivage des réponses générées              │
│   ├── volumes/qdrant/   │ ──► [/qdrant/storage] Collections HNSW & vecteurs                      │
│   └── volumes/ollama/   │ ──► [/root/.ollama] Poids du modèle LLM Llama 3.1                      │
│                                                                                                  │
└────────────────────────────────────────────┬─────────────────────────────────────────────────────┘
                                             │
                                             │ Sauvegarde automatisée rsync (SIAT ABES)
                                             ▼
┌──────────────────────────────────────────────────────────────────────────────────────────────────┐
│ SERVEURS DE SAUVEGARDE ABES (socorro.abes.fr / sotora.abes.fr)                                   │
│ Miroir complet : /backup/donut-prod/opt/pod/indexation-sujet-docker/                                          │
└──────────────────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 6. Procédure de déploiement & Cycle de vie de la plateforme

### Déploiement initial sur `/opt/pod/indexation-sujet-docker/`

1. **Connexion au serveur hôte** en SSH avec un compte disposant des droits nécessaires.
2. **Clonage du dépôt d'infrastructure** dans le répertoire dédié :
   ```bash
   cd /opt/pod
   git clone https://github.com/abes-esr/indexation-sujet-docker.git
   cd /opt/pod/indexation-sujet-docker/
   ```
3. **Initialisation de la configuration** :
   ```bash
   cp .env-dist .env
   # Éditer .env pour adapter les tags d'images et allouer les ressources matérielles
   ```
4. **Lancement de la plateforme** :
   ```bash
   docker compose up -d
   ```

### Déploiement continu & WUD (What's Up Docker?)

Conformément à la politique de développement de l'ABES, la mise à jour des conteneurs peut être automatisée grâce à l'outil **WUD** surveillant les labels Docker positionnés dans [`docker-compose.yml`](./docker-compose.yml) :

```yaml
labels:
  - "wud.watch=true"
  - "wud.watch.digest=true"
```

Lorsqu'un développeur pousse son code sur `develop` (pour `test`) ou publie une release sur `main` (pour `prod`), la GitHub Action associée compile et pousse la nouvelle image sur Docker Hub (`abesesr/indexation-sujet`). WUD détecte la modification du digest, télécharge la nouvelle image et relance le conteneur automatiquement sans interruption majeure de service.

### Installation d'un nouveau modèle LLM (Ollama)

Le conteneur `indexation-sujet-llm` est uniquement rattaché au réseau Docker `intern` (`internal: true`) : il n'a volontairement **aucun accès à Internet**, et un `ollama pull` lancé dans ce conteneur échoue (`lookup registry.ollama.ai ... server misbehaving`).

Pour installer un modèle sans ouvrir ce conteneur à Internet, on utilise un conteneur Ollama **temporaire**, qui partage le même volume `volumes/ollama`, télécharge le modèle puis est supprimé. Il ne publie aucun port.

```bash
cd /opt/pod/indexation-sujet-docker   # là où se trouve volumes/ollama

sudo docker run -d --name ollama-pull \
  -v "$(pwd)/volumes/ollama:/root/.ollama" \
  ollama/ollama:latest
# (ajouter -e HTTPS_PROXY=http://<proxy>:<port> si le serveur sort par un proxy)

# Remplacer llama3.1:8b par le modèle souhaité
sudo docker exec ollama-pull ollama pull llama3.1:8b
sudo docker rm -f ollama-pull

# Vérifier que le conteneur principal voit le modèle
sudo docker exec indexation-sujet-llm ollama list
```

> Si le modèle n'apparaît pas dans `ollama list`, redémarrer le conteneur : `sudo docker restart indexation-sujet-llm`.
> Le nom du modèle doit correspondre exactement à la variable `INDEXATION_SUJET_LLM_MODEL` du `.env` (ex. `llama3.1:8b`), sinon l'API reçoit une erreur `404 - model not found`.

### Modèle dédié « Politique de développement Abes » (`qwen4-35b-a3b-abes`)

Le conteneur `indexation-sujet-llm` embarque un point d'entrée personnalisé ([`ollama/entrypoint.sh`](./ollama/entrypoint.sh)) qui crée ou met à jour automatiquement un modèle dédié (`OLLAMA_ABES_MODEL`, par défaut `qwen4-35b-a3b-abes`) à partir du modèle de base `OLLAMA_ABES_BASE_MODEL` (par défaut `qwen4:35b-a3b`) et du fichier [`ollama/Modelfile.abes-dev`](./ollama/Modelfile.abes-dev).

- **Isolation** : `indexation-sujet-api` continue d'utiliser son propre modèle (`INDEXATION_SUJET_LLM_MODEL`, ex. `llama3.1:8b`) sans être impacté.
- **Consignes Abes & template natif** : les règles issues de la [politique de développement de l'Abes](https://politique-informatique.abes.fr/docs/dev/) et des dépôts `abes-esr` sont définies via `SYSTEM` afin de préserver le template/parser natif de Qwen4 dans Ollama (thinking, tool calling et vision/multimodalité).
- **Gestion du contexte (`num_ctx`) & parallélisme** : configuré et validé sur Tesla V100S 32 Go avec `OLLAMA_NUM_PARALLEL=4`, `OLLAMA_MAX_LOADED_MODELS=1`, `OLLAMA_CONTEXT_LENGTH=98304`, `OLLAMA_FLASH_ATTENTION=1` et `OLLAMA_KV_CACHE_TYPE=q4_0` (100 % GPU, ~30,5 Go VRAM). Dans **Cline**, privilégier le provider **OpenAI Compatible** (`http://<hôte>:<port>/v1`, modèle `qwen4-35b-a3b-abes`) avec `Context Window Size` à `98304` afin d'empêcher tout rechargement modèle côté serveur.
- **Mise à jour permanente** :
  - Au build : `docker compose build indexation-sujet-llm && docker compose up -d indexation-sujet-llm`
  - Après modification de `ollama/Modelfile.abes-dev` : un simple `docker compose restart indexation-sujet-llm` suffit (le fichier étant monté en lecture seule dans `/etc/ollama/Modelfile.abes-dev`).
  - Si `qwen4:35b-a3b` n'est pas encore présent dans `volumes/ollama`, le démarrage d'Ollama n'est pas bloqué (un avertissement est loggué). Il suffit de puller `qwen4:35b-a3b` puis de relancer le conteneur.

---

## 7. Procédure de supervision

### 1. Suivi de l'état des conteneurs

Contrôler que l'ensemble des services est au statut `Up` :

```bash
cd /opt/pod/indexation-sujet-docker/
docker compose ps
```

### 2. Consultation des journaux d'événements (logs)

Pour suivre les logs en direct d'un ou plusieurs services :

```bash
# Tous les services
docker compose logs -f --tail=100

# Service spécifique (ex: API ou Qdrant)
docker compose logs -f --tail=100 indexation-sujet-api
docker compose logs -f --tail=100 indexation-sujet-qdrant
```

### 3. Consultation visuelle via Dozzle (Service d'infrastructure hôte)

Sur les serveurs `donut-test` et `donut-prod`, l'outil **Dozzle** est préinstallé au niveau système et écoute sur le port `29999` pour surveiller l'ensemble des conteneurs via le socket Docker de l'hôte :

- `http://donut-test.abes.fr:29999/` (Test)
- `http://donut-prod.abes.fr:29999/` (Production)

Il permet de filtrer, chercher et inspecter en direct les flux d'erreurs de tous les conteneurs sans avoir à ouvrir de session SSH.

### 4. Puits de logs centralisé de l'ABES

Les conteneurs sont configurés avec les labels d'export vers le puits de logs Kibana de l'ABES via Filebeat :

```yaml
labels:
  - "co.elastic.logs/enabled=true"
  - "co.elastic.logs/processors.add_fields.fields.abes_appli=indexation-sujet"
  - "co.elastic.logs/processors.add_fields.fields.abes_middleware=fastapi"
```

### 5. Sondes de santé HTTP (Healthchecks)

Interroger les sondes locales ou distantes :

```bash
# Santé API (port 8071)
curl -s -f http://localhost:8071/health || echo "ERREUR API"
# Distant : http://donut-test.abes.fr:8071/health (Test) / http://donut-prod.abes.fr:8071/health (Prod)

# Santé Vectorisation (port 8100)
curl -s -f http://localhost:8100/health || echo "ERREUR Vectorisation"
# Distant : http://donut-test.abes.fr:8100/health (Test) / http://donut-prod.abes.fr:8100/health (Prod)

# Santé Qdrant (port 6333)
curl -s -f http://localhost:6333/healthz || echo "ERREUR Qdrant"
# Distant : http://donut-test.abes.fr:6333/healthz (Test) / http://donut-prod.abes.fr:6333/healthz (Prod)

# Santé Serveur LLM (port 11434)
curl -s -f http://localhost:11434/api/tags || echo "ERREUR LLM"
# Distant : http://donut-test.abes.fr:11434/api/tags (Test) / http://donut-prod.abes.fr:11434/api/tags (Prod)
```

### 6. Métriques d'infrastructure Grafana

L'utilisation CPU, GPU, RAM et I/O disque des serveurs `donut-test` et `donut-prod` est monitorée en continu sur le serveur Grafana de l'ABES :

- `http://diplotaxis7-*.abes.fr:3000`

---

## 8. Procédure de restauration globale

> 📌 **Rôle central du dépôt** : Le dépôt `indexation-sujet-docker` centralise l'état et le stockage de tous les services de la plateforme. En cas d'incident majeur ou de réinstallation complète d'un serveur, la restauration est opérée depuis ce dossier.

### Étape 1 : Récupération du miroir global via `rsync`

Les serveurs de sauvegarde de l'ABES (`socorro.abes.fr` et `sotora.abes.fr`) effectuent un snapshot complet et quotidien du répertoire `/opt/pod/indexation-sujet-docker/`.

```bash
# 1. Arrêter la stack si des conteneurs tournent encore
cd /opt/pod/indexation-sujet-docker && docker compose down 2>/dev/null || true

# 2. Restaurer l'arborescence complète depuis le serveur de sauvegarde
rsync -avzP socorro.abes.fr:/backup/donut-prod/opt/pod/indexation-sujet-docker/ /opt/pod/indexation-sujet-docker/
# (ou depuis sotora.v104.abes.fr selon la rétention demandée)
```

### Étape 2 : Contrôle des éléments indispensables

Vérifier la présence du fichier d'environnement et des fichiers CSV d'autorités RAMEAU indispensables dans [`./volumes/csv/`](./volumes/csv/) :

- `rameau_ancestors_df.csv`
- `rameau_parents.csv`
- `rameau_subdivisionsONLY.csv`

_(Les caches `.pkl`, historiques et réponses archivées ne sont pas bloquants pour le fonctionnement du service)._

```bash
# 1. Vérifier la présence du fichier d'environnement
test -f /opt/pod/indexation-sujet-docker/.env && echo "OK: .env présent" || echo "ERREUR: .env manquant"

# 2. Vérifier la présence des CSV d'autorités RAMEAU indispensables
ls -lh /opt/pod/indexation-sujet-docker/volumes/csv/rameau_ancestors_df.csv \
       /opt/pod/indexation-sujet-docker/volumes/csv/rameau_parents.csv \
       /opt/pod/indexation-sujet-docker/volumes/csv/rameau_subdivisionsONLY.csv
```

### Étape 3 : Relance et validation de la plateforme

```bash
cd /opt/pod/indexation-sujet-docker

# Démarrer la pile et vérifier l'état
docker compose up -d
docker compose ps
```

### Étape 4 (Si nécessaire) : Commandes complémentaires (Qdrant & LLM)

Si les volumes Qdrant ou Ollama nécessitent une réinitialisation manuelle ciblée :

- **Restauration d'une collection Qdrant par snapshot API** (si restauration d'un export `.snapshot` isolé) :

  ```bash
  # Exemple avec la collection concepts_allMin_fr_only_mono :
  curl -X POST -F "snapshot=@/opt/pod/indexation-sujet-docker/volumes/qdrant/snapshots/concepts_allMin_fr_only_mono.snapshot" \
    http://localhost:6333/collections/concepts_allMin_fr_only_mono/snapshots/upload
  ```

- **Téléchargement du modèle LLM** (si `volumes/ollama/` non restauré) : le conteneur `indexation-sujet-llm` n'ayant pas accès à Internet, suivre la procédure [Installation d'un nouveau modèle LLM (Ollama)](#installation-dun-nouveau-modèle-llm-ollama) avec le modèle `llama3.1:8b`.
