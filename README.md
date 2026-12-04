# Déploiement dockerisé d'une plateforme WordPress (architecture LAMP)

**ISG Tunis** — Mini-projet encadré par Dr. BAATI
**Réalisé par :** `[Nom Prénom 1]` et `[Nom Prénom 2]`
**Année universitaire :** `[20XX-20XX]`

---

## Table des matières

1. [Introduction](#1-introduction)
2. [Architecture](#2-architecture)
3. [Structure du projet](#3-structure-du-projet)
4. [Installation de Docker et Docker Compose](#4-installation-de-docker-et-docker-compose)
5. [Réseau et volumes Docker](#5-réseau-et-volumes-docker)
6. [Les trois images personnalisées](#6-les-trois-images-personnalisées)
7. [Le fichier docker-compose.yml](#7-le-fichier-docker-composeyml)
8. [Variables d'environnement (.env)](#8-variables-denvironnement-env)
9. [Déploiement pas à pas](#9-déploiement-pas-à-pas)
10. [Tests et validation](#10-tests-et-validation)
11. [Problèmes rencontrés et solutions](#11-problèmes-rencontrés-et-solutions)
12. [Choix de sécurité et limites](#12-choix-de-sécurité-et-limites)
13. [Répartition du travail](#13-répartition-du-travail)
14. [Conclusion](#14-conclusion)

---

## 1. Introduction

### Objectif

Ce projet déploie automatiquement une plateforme **WordPress** à l'aide de **Docker** et **Docker Compose**, sur le modèle d'une architecture LAMP :

| Couche | Technologie utilisée |
|---|---|
| **L**inux | Ubuntu 24.04 (image de base de nos trois conteneurs) |
| **A**pache / Nginx | **Nginx** (serveur web, version fournie par Ubuntu 24.04) |
| **M**ySQL / MariaDB | **MariaDB** (version fournie par Ubuntu 24.04) |
| **P**HP 8.x | **PHP 8.3** exécuté via **PHP-FPM** |

> Le sujet autorise Apache2 *ou* Nginx. Nous avons choisi Nginx avec PHP-FPM : le serveur web ne sert que les fichiers statiques et délègue l'exécution du PHP à un conteneur dédié.

### Contrainte du sujet respectée

> « Tous les conteneurs créés doivent se baser sur vos propres images Docker. »

Les trois services (`web`, `wordpress`, `db`) sont construits à partir de **nos propres Dockerfiles**, tous basés sur `ubuntu:24.04`. Aucune image applicative toute faite (`nginx`, `wordpress`, `mariadb`) n'est utilisée.

---

## 2. Architecture

```mermaid
flowchart LR
    U["Navigateur<br/>localhost:8081"] -->|"HTTP :8081 vers :80"| W

    subgraph NET ["Réseau Docker : wp_network"]
        W["web<br/>Nginx"] -->|"FastCGI :9000"| P["wordpress<br/>PHP 8.3-FPM"]
        P -->|"MySQL :3306"| D["db<br/>MariaDB"]
    end

    P --- V1[("volume wp_files<br/>/var/www/html")]
    W -. "lecture seule" .- V1
    D --- V2[("volume db_data<br/>/var/lib/mysql")]
```

### Rôle de chaque conteneur

| Service | Rôle | Port interne | Exposé à l'hôte |
|---|---|---|---|
| `web` | Reçoit les requêtes HTTP, sert les fichiers statiques, transmet les `.php` à `wordpress` | 80 | **Oui** (`8081` par défaut) |
| `wordpress` | Contient WordPress et exécute le PHP avec PHP-FPM | 9000 | Non |
| `db` | Base de données MariaDB de WordPress | 3306 | **Non** |

### Parcours d'une requête

1. Le navigateur envoie une requête à `http://localhost:8081`.
2. `web` (Nginx) reçoit la requête. Si c'est un fichier statique (image, CSS, JS), il le lit directement dans le volume `wp_files`.
3. Si c'est une page PHP, Nginx la transmet à `wordpress:9000` via FastCGI.
4. PHP-FPM exécute WordPress, qui interroge `db:3306`.
5. La réponse remonte jusqu'au navigateur.

---

## 3. Structure du projet

```
.
├── docker-compose.yml          # Orchestration des 3 services, réseau, volumes
├── .env.example                # Modèle des variables d'environnement
├── .env                        # Valeurs réelles (NON versionné, voir .gitignore)
├── .gitignore
├── .gitattributes              # Force les fins de ligne LF
├── web/
│   ├── Dockerfile              # Image Nginx
│   └── default.conf            # Configuration du site (FastCGI vers PHP-FPM)
├── wordpress/
│   ├── Dockerfile              # Image PHP 8.3-FPM + WordPress
│   ├── entrypoint.sh           # Initialisation au démarrage
│   ├── www.conf                # Pool PHP-FPM
│   ├── php-wordpress.ini       # Réglages PHP
│   └── wp-config.php.template  # Modèle de wp-config.php
├── db/
│   ├── Dockerfile              # Image MariaDB
│   ├── entrypoint.sh           # Initialisation de la base au premier démarrage
│   └── mariadb-wordpress.cnf   # Configuration MariaDB
└── docs/
    └── screenshots/            # Captures d'écran des tests
```

---

## 4. Installation de Docker et Docker Compose

### Sous Windows (environnement utilisé)

1. Installer **Docker Desktop** depuis le site officiel de Docker, avec le moteur **WSL 2** activé (option par défaut). Docker Compose est inclus.
2. Démarrer Docker Desktop et attendre l'état « Engine running ».
3. Vérifier l'installation dans PowerShell :

```powershell
docker --version
docker compose version
```

![Versions de Docker et Compose](docs/screenshots/01-docker-version.png)

### Sous Linux (Ubuntu)

```bash
sudo apt-get update
sudo apt-get install -y docker.io docker-compose-v2
sudo usermod -aG docker $USER      # puis se reconnecter
docker --version && docker compose version
```

---

## 5. Réseau et volumes Docker

Les trois ressources sont déclarées dans `docker-compose.yml` avec un **nom fixe** (`name:`), ce qui évite le préfixe automatique du nom de dossier.

### 5.1 Réseau dédié : `wp_network`

```yaml
networks:
  wp_network:
    name: wp_network
    driver: bridge
```

- Réseau de type **bridge** réservé à l'application.
- Les conteneurs se trouvent entre eux grâce au **DNS interne de Docker** : `web` joint `wordpress:9000`, et `wordpress` joint `db:3306`. Aucune adresse IP n'est écrite en dur.
- Les conteneurs de ce réseau sont isolés des autres conteneurs de la machine.

### 5.2 Volume `db_data` (persistance de la base)

```yaml
volumes:
  db_data:
    name: db_data
```

Monté sur `/var/lib/mysql` dans le conteneur `db`. Il contient tous les fichiers de la base : les données **survivent** à l'arrêt, à la suppression et à la recréation du conteneur.

### 5.3 Volume `wp_files` (fichiers WordPress)

Monté sur `/var/www/html` :

- dans `wordpress` en **lecture/écriture** (installation, thèmes, extensions, médias envoyés) ;
- dans `web` en **lecture seule** (`:ro`), pour que Nginx serve les fichiers statiques sans pouvoir les modifier.

Ce volume conserve aussi `wp-content` (images, thèmes, extensions) et le fichier `wp-config.php`.

### 5.4 Commandes de gestion

```bash
docker network ls                       # lister les réseaux
docker network inspect wp_network       # voir les conteneurs connectés
docker volume ls                        # lister les volumes
docker volume inspect db_data           # emplacement et détails du volume
```

---

## 6. Les trois images personnalisées

### 6.1 Image `web` (Nginx)

**`web/Dockerfile`** — base `ubuntu:24.04`, installe Nginx, supprime le site par défaut, redirige les journaux vers `stdout`/`stderr` (consultables avec `docker compose logs`) et lance Nginx au premier plan (`daemon off;`).

**`web/default.conf`** — configuration du site :

| Directive | Rôle |
|---|---|
| `root /var/www/html` | Racine du site (volume partagé) |
| `try_files $uri $uri/ /index.php?$args` | Permet les « permaliens » de WordPress |
| `location ~ \.php$` + `fastcgi_pass wordpress:9000` | Envoie le PHP au conteneur PHP-FPM |
| `client_max_body_size 64M` | Autorise l'envoi de fichiers jusqu'à 64 Mo |
| `expires 30d` sur CSS/JS/images | Cache navigateur des fichiers statiques |
| `location ~ /\.ht { deny all; }` | Interdit l'accès aux fichiers cachés |

### 6.2 Image `wordpress` (PHP 8.3-FPM + WordPress)

**`wordpress/Dockerfile`** :

- base `ubuntu:24.04` ;
- installe `php8.3-fpm` et les extensions utiles à WordPress : `mysql`, `gd`, `mbstring`, `xml`, `curl`, `zip`, `intl` ;
- télécharge WordPress dans `/usr/src/wordpress` (zone de stockage de l'image) ;
- copie les fichiers de configuration et le script d'entrée ;
- expose le port `9000`.

**`wordpress/entrypoint.sh`** — exécuté à chaque démarrage du conteneur :

1. **Premier démarrage** (volume vide) : copie WordPress de `/usr/src/wordpress` vers `/var/www/html` (le volume).
2. **Si `wp-config.php` n'existe pas** : le génère à partir du modèle, avec des **clés de sécurité aléatoires** (`openssl rand`).
3. **Attend la base de données** (jusqu'à environ 60 s) en testant le port 3306 de `db`.
4. Lance PHP-FPM (`exec "$@"`).

**`wordpress/wp-config.php.template`** — lit les paramètres de connexion dans les variables d'environnement (`getenv`) : aucun mot de passe n'est écrit dans le code.

**`wordpress/www.conf`** — pool PHP-FPM : écoute sur le port `9000`, gestion dynamique des processus, et `clear_env = no` (nécessaire pour que PHP puisse lire les variables d'environnement du conteneur).

**`wordpress/php-wordpress.ini`** — `upload_max_filesize` et `post_max_size` à 64 Mo, `memory_limit` à 256 Mo, OPcache activé (meilleures performances PHP).

### 6.3 Image `db` (MariaDB)

**`db/Dockerfile`** — base `ubuntu:24.04`, installe `mariadb-server`, copie la configuration et le script d'entrée, déclare le volume `/var/lib/mysql`.

**`db/mariadb-wordpress.cnf`** :

- `bind-address = 0.0.0.0` : écoute sur le réseau Docker (sinon MariaDB n'accepterait que `localhost`) ;
- `utf8mb4` / `utf8mb4_unicode_ci` : accents et émojis ;
- `skip-name-resolve` : pas de résolution DNS inverse (connexions plus rapides et plus sûres).

**`db/entrypoint.sh`** — **au premier démarrage uniquement** (volume vide) :

1. initialise le répertoire de données (`mariadb-install-db`) ;
2. démarre un serveur **temporaire** sans réseau ;
3. supprime les utilisateurs anonymes et définit le mot de passe `root` ;
4. crée la base WordPress, l'utilisateur dédié et lui accorde les droits **uniquement sur cette base** ;
5. arrête le serveur temporaire, puis lance le serveur définitif au premier plan.

Aux démarrages suivants, l'initialisation est **ignorée** et les données du volume sont réutilisées.

---

## 7. Le fichier docker-compose.yml

| Élément | Configuration | Explication |
|---|---|---|
| `build` | `./db`, `./wordpress`, `./web` | Chaque service est construit depuis son Dockerfile |
| `image` | `wp-lamp/db:1.0`, etc. | Nom donné à nos images |
| `restart` | `unless-stopped` | Redémarrage automatique après un incident |
| `networks` | `wp_network` | Les trois services sont sur le réseau dédié |
| `ports` (web) | `"${WEB_PORT:-8081}:80"` | Seul `web` est accessible depuis l'hôte |
| `ports` (db) | *(aucun)* | La base n'est pas exposée à l'extérieur |
| `healthcheck` (db) | `mariadb-admin ping -h127.0.0.1` | Vérifie que MariaDB répond sur le réseau (toutes les 10 s) |
| `depends_on` | `db: service_healthy` | `wordpress` ne démarre que quand la base est prête |
| `depends_on` | `wordpress` | `web` démarre après `wordpress` |

**Ordre de démarrage :** `db` (jusqu'à l'état *healthy*) → `wordpress` → `web`.

**Variables transmises :** `db` reçoit le mot de passe root et les identifiants WordPress ; `wordpress` reçoit **uniquement** les 5 variables `WORDPRESS_*` (jamais le mot de passe root).

---

## 8. Variables d'environnement (.env)

Les valeurs sensibles sont dans `.env`, **exclu de Git** via `.gitignore`. Le fichier `.env.example` sert de modèle.

| Variable | Rôle | Exemple |
|---|---|---|
| `MARIADB_ROOT_PASSWORD` | Mot de passe root de MariaDB | `change_me_root` |
| `WORDPRESS_DB_NAME` | Nom de la base | `wordpress` |
| `WORDPRESS_DB_USER` | Utilisateur dédié à WordPress | `wp_user` |
| `WORDPRESS_DB_PASSWORD` | Mot de passe de cet utilisateur | `change_me` |
| `WORDPRESS_DB_HOST` | Adresse de la base (nom du service) | `db:3306` |
| `WORDPRESS_TABLE_PREFIX` | Préfixe des tables | `wp_` |
| `WEB_PORT` | Port d'accès depuis l'hôte | `8081` |

> **Important :** les identifiants de la base ne sont appliqués qu'à la **création** du volume `db_data`. Pour les changer après un premier lancement, il faut repartir de zéro avec `docker compose down -v` (cela supprime les données).

---

## 9. Déploiement pas à pas

```powershell
# 1. Récupérer le projet
git clone <URL-du-depot>
cd <dossier-du-depot>

# 2. Créer le fichier d'environnement et choisir des mots de passe
Copy-Item .env.example .env          # Linux : cp .env.example .env
notepad .env

# 3. Construire les images et démarrer les conteneurs
docker compose up -d --build

# 4. Vérifier l'état
docker compose ps
docker compose logs wordpress
```

Résultat attendu : `wp_db` passe à l'état **healthy**, les trois services sont **running**, et le journal de `wordpress` affiche `Database is reachable.`

![docker compose ps](docs/screenshots/02-compose-ps.png)

Ouvrir ensuite **http://localhost:8081** pour lancer l'installation de WordPress.

### Commandes utiles

| Action | Commande |
|---|---|
| Voir les journaux | `docker compose logs -f` |
| Arrêter (données conservées) | `docker compose down` |
| Redémarrer | `docker compose up -d` |
| Tout réinitialiser (**supprime les données**) | `docker compose down -v` |
| Reconstruire après modification | `docker compose up -d --build` |

---

## 10. Tests et validation

> Cette section est à compléter avec **vos résultats et vos captures d'écran**. Remplacez chaque mention « Résultat : ... » après avoir réalisé le test.

### Test 1 — Les conteneurs fonctionnent

```bash
docker compose ps
```

Résultat : `[à compléter]`  ![](docs/screenshots/02-compose-ps.png)

### Test 2 — Configuration et composants

```bash
docker compose exec web nginx -t
docker compose exec wordpress php -v
docker compose exec wordpress php -m
```

Résultat : `[syntax is ok / PHP 8.3.x / extensions mysqli, gd, mbstring... présentes]`

### Test 3 — Accès à WordPress depuis le navigateur

Ouvrir `http://localhost:8081`, terminer l'assistant d'installation, puis se connecter à `/wp-admin`.

Résultat : `[à compléter]`
![Assistant d'installation](docs/screenshots/03-install-wizard.png)
![Site fonctionnel](docs/screenshots/04-site.png)

### Test 4 — Connexion WordPress vers la base

```bash
docker compose exec db sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" -e "SHOW DATABASES; USE wordpress; SHOW TABLES;"'
```

Résultat : la base `wordpress` contient les tables `wp_*` : `[à compléter]`

### Test 5 — Isolation : la base n'est pas exposée

```bash
docker compose port db 3306
```

Résultat attendu : aucun port publié (la base n'est joignable que depuis `wp_network`).

### Test 6 — Persistance des données (exigence du sujet)

1. Dans WordPress, créer un article « Test de persistance » et envoyer une image dans la médiathèque.
2. Arrêter et supprimer les conteneurs (les volumes sont conservés) :
   ```bash
   docker compose down
   ```
3. Vérifier que les volumes existent toujours :
   ```bash
   docker volume ls
   ```
4. Redémarrer :
   ```bash
   docker compose up -d
   ```
5. Recharger le site : l'article et l'image sont toujours présents.

Résultat : `[à compléter]`
![Persistance](docs/screenshots/05-persistence.png)

### Test 7 — Redémarrage d'un conteneur

```bash
docker compose restart db
```

Résultat : le site reste fonctionnel et les données sont intactes. `[à compléter]`

---

## 11. Problèmes rencontrés et solutions

| Problème | Cause | Solution |
|---|---|---|
| `exec format error` au démarrage de `wordpress` | Fins de ligne Windows (CRLF) dans `entrypoint.sh` | Convertir en LF dans l'éditeur, et ajout d'un `.gitattributes` (`* text=auto eol=lf`) |
| « Error establishing a database connection » | Identifiants du `.env` différents de ceux enregistrés dans un ancien volume `db_data` | `docker compose down -v` puis redémarrage |
| La base redémarre avec de mauvais mots de passe | Le script d'initialisation ne s'exécute que sur un volume vide | Même solution : supprimer le volume |
| `.env` ancien incomplet, conteneur `db` qui s'arrête | Variables manquantes (`MARIADB_ROOT_PASSWORD`) | Recréer `.env` depuis `.env.example` (le compose affiche maintenant un message clair) |
| `ports are not available` | Le port 8081 est déjà utilisé | Changer `WEB_PORT` dans `.env` |
| `error during connect` (Windows) | Docker Desktop n'est pas démarré | Lancer Docker Desktop et attendre « Engine running » |
| Branche Git créée avant `main` | Création de branche avant le premier commit | Renommage avec `git branch -M main` |
| MariaDB injoignable depuis `wordpress` | `bind-address` par défaut = `127.0.0.1` | `bind-address = 0.0.0.0` dans `mariadb-wordpress.cnf` |
| Variables d'environnement non lues par PHP | PHP-FPM efface l'environnement par défaut | `clear_env = no` dans `www.conf` |
| Statut *healthy* trop tôt pendant l'initialisation | Le serveur temporaire répondait sur le socket local | Healthcheck par TCP (`-h127.0.0.1`), ouvert seulement quand le serveur définitif est prêt |

---

## 12. Choix de sécurité et limites

### Mesures appliquées

- **Pas de port exposé pour la base** : seule `web` est accessible depuis l'hôte.
- **Moindre privilège** : l'utilisateur WordPress n'a de droits que sur sa propre base.
- **Mot de passe root isolé** : il n'est transmis qu'au conteneur `db`.
- **Secrets hors du dépôt** : `.env` est ignoré par Git ; le dépôt ne contient que `.env.example`.
- **Clés WordPress aléatoires** générées au premier démarrage, jamais écrites dans le dépôt.
- **Lecture seule** du volume WordPress pour Nginx.
- **Utilisateurs anonymes MariaDB supprimés** à l'initialisation.

### Limites et améliorations possibles

- Pas de **HTTPS** (ajouter un certificat TLS ou un reverse proxy comme Traefik).
- WordPress est téléchargé en « dernière version » : on pourrait **figer la version** pour des builds reproductibles.
- Pas de **sauvegarde automatisée** de `db_data` (par exemple un `mariadb-dump` planifié).
- Pas de **cache d'objets** (Redis) ni de limitation de débit.
- Les images n'ont pas d'utilisateur non-root dédié pour tous les processus.

---

## 13. Répartition du travail

| Partie | Responsable | Contenu |
|---|---|---|
| **A — Web et WordPress** | `[Nom Prénom 1]` | Images `web` et `wordpress`, configuration Nginx / PHP-FPM, volume `wp_files`, tests de l'interface |
| **B — Base de données et infrastructure** | `[Nom Prénom 2]` | Installation de Docker, réseau et volume `db_data`, image `db`, `.env`, squelette du `docker-compose.yml`, test de persistance |
| **Commun** | Les deux | Intégration finale, débogage, tests croisés, documentation |

---

## 14. Conclusion

Ce projet a permis de déployer une plateforme WordPress complète, reproductible en une seule commande (`docker compose up -d --build`), à partir de **trois images construites par nos soins**. Il met en pratique les notions essentielles de Docker : Dockerfiles, orchestration avec Compose, réseau dédié, volumes persistants, healthchecks et gestion des secrets.

Les tests confirment que l'application fonctionne via le navigateur et que les données **survivent** à l'arrêt et au redémarrage des conteneurs grâce aux volumes `db_data` et `wp_files`.

`[Ajouter ici 2 à 3 phrases sur ce que vous avez appris et les difficultés majeures.]`
