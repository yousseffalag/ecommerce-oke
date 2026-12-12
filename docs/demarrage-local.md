# Lancer Moka en local

[Retour au README](../README.md)

Ce guide démarre trois conteneurs PostgreSQL 16, trois services Spring Boot et un serveur Vite sur le poste de développement. Les données restent dans des volumes Docker locaux. Aucun accès à OCI ni compte Oracle n’est nécessaire.

Utiliser Docker avec Compose v2, Node.js 22 et npm. Les exemples PowerShell s’exécutent depuis la racine du dépôt, dans le dossier qui contient `compose.yaml`. Le JDK 21 n’est nécessaire sur le poste que pour exécuter Maven hors des conteneurs.

## 1. Créer des identifiants de développement

Le [fichier Compose d’origine](../compose.yaml) configure les bases et les anciennes variables OIDC. La connexion actuelle nécessite aussi les variables `COMMERCE_*`. Le [complément local](compose.local.yaml) les transmet aux seuls services concernés.

Dans un terminal privé, exécuter ce bloc une fois. Il génère deux mots de passe de démonstration, une paire de clés RSA et un mot de passe pour les bases locales. Il affiche les deux mots de passe de l’interface à la création du fichier. Les conserver dans un gestionnaire de mots de passe. Le fichier `.env.moka-local` est ignoré par Git et le script refuse de l’écraser.

```powershell
@'
const fs = require("node:fs")
const crypto = require("node:crypto")
const random = () => crypto.randomBytes(18).toString("base64url")
const digest = password => {
  const salt = crypto.randomBytes(16)
  const hash = crypto.pbkdf2Sync(password, salt, 600000, 32, "sha256")
  return Buffer.concat([salt, hash]).toString("hex")
}
const pair = crypto.generateKeyPairSync("rsa", { modulusLength: 3072 })
const admin = random()
const viewer = random()
const settings = {
  CUSTOMER_DB_USER: "app",
  CUSTOMER_DB_PASSWORD: random(),
  WEB_ORIGIN: "http://localhost:5173",
  BILLING_OIDC_ENABLED: "false",
  COMMERCE_VERIFY_KEY: pair.publicKey.export({type:"spki",format:"der"}).toString("base64"),
  COMMERCE_SIGNING_KEY: pair.privateKey.export({type:"pkcs8",format:"der"}).toString("base64"),
  COMMERCE_ADMIN_HASH: digest(admin),
  COMMERCE_VIEWER_HASH: digest(viewer)
}
const lines = Object.entries(settings).map(([key, value]) => key + "=" + value)
fs.writeFileSync(".env.moka-local", lines.join("\n") + "\n", {flag:"wx", mode:0o600})
console.log("admin", admin)
console.log("viewer", viewer)
'@ | node
```

Sur macOS ou Linux, exécuter le même JavaScript entre `node <<'JS'` et une ligne finale `JS`, à la place des deux lignes PowerShell qui encadrent le bloc.

Le modèle Compose partage actuellement les variables `CUSTOMER_DB_USER` et `CUSTOMER_DB_PASSWORD` entre les trois conteneurs PostgreSQL, chacun avec sa base `app` et son propre volume. Les variables `INVENTORY_DB_*` et `BILLING_DB_*` du modèle [.env.example](../.env.example) ne pilotent pas ces conteneurs. Dans OCI, les trois bases logiques ont des configurations séparées.

## 2. Démarrer les services et les bases

```sh
docker compose -p moka-local --env-file .env.moka-local -f compose.yaml -f docs/compose.local.yaml config --quiet
docker compose -p moka-local --env-file .env.moka-local -f compose.yaml -f docs/compose.local.yaml up --build -d
docker compose -p moka-local --env-file .env.moka-local -f compose.yaml -f docs/compose.local.yaml ps
```

La première commande contrôle la configuration sans afficher les secrets. Le nom de projet `moka-local` isole les volumes des autres projets Compose. Attendre la disponibilité des services avant de se connecter.

| Service | Vérification locale |
| --- | --- |
| Customer | [Disponibilité sur 8082](http://localhost:8082/actuator/health/readiness) |
| Inventory | [Disponibilité sur 8083](http://localhost:8083/actuator/health/readiness) |
| Billing | [Disponibilité sur 8084](http://localhost:8084/actuator/health/readiness) |

## 3. Ouvrir la caisse

Dans un autre terminal à la racine du dépôt, laisser `VITE_API_URL` vide pour utiliser le [proxy Vite](../frontend/vite.config.js). Vérifier aussi les éventuels fichiers `frontend/.env*` pour éviter d’utiliser les API distantes pendant le développement.

```powershell
npm.cmd --prefix frontend ci
npm.cmd --prefix frontend run dev -- --port 5173 --strictPort
```

Sur macOS et Linux, utiliser `npm` à la place de `npm.cmd`. Ouvrir [http://localhost:5173](http://localhost:5173) et choisir le compte `admin` pour créer des tickets ou `viewer` pour consulter la carte.

## 4. Arrêter et reprendre

Arrêter Vite avec **Ctrl + C**. Arrêter les conteneurs en conservant les volumes et le fichier d’identifiants.

```sh
docker compose -p moka-local --env-file .env.moka-local -f compose.yaml -f docs/compose.local.yaml down
```

Pour reprendre, relancer les étapes 2 et 3. PostgreSQL initialise ses utilisateurs à la création du volume. Changer le mot de passe dans le fichier seul ne modifie pas les bases existantes.

## Diagnostic rapide

| Symptôme | Vérification |
| --- | --- |
| Le formulaire apparaît, mais la connexion échoue | Vérifier que les trois services sont prêts et que Compose a bien chargé les deux fichiers YAML. |
| Le navigateur refuse une requête | Utiliser exactement `http://localhost:5173` et vérifier `WEB_ORIGIN` ainsi que `VITE_API_URL`. |
| Le compte peut lire les données mais ne peut pas modifier la carte | Le compte `viewer` est volontairement limité à la lecture. |
| Une session disparaît après actualisation | Le jeton est conservé en mémoire. Se reconnecter pour obtenir une nouvelle session. |
