# Moka Coffee Shop

**Application de caisse et de suivi des ventes pour un café, déployée sur Oracle Cloud Infrastructure à Casablanca.**

[Ouvrir Moka](https://ax4p6vudjidq.objectstorage.af-casablanca-1.oci.customer-oci.com/n/ax4p6vudjidq/b/ecommerce-dev-frontend/o/index.html) · [Démarrage local](docs/demarrage-local.md) · [Architecture déployée](#architecture-déployée) · [Schéma OCI V5](#architecture-cible-v5) · [CI/CD](#livraison-continue) · [Limites et améliorations](#limites-et-améliorations)

Moka permet à une équipe de prendre une commande, de la mettre en attente et d’enregistrer le règlement au comptoir. Le responsable peut consulter les encaissements en dirhams, comparer les ventes sur 7 ou 30 jours et modifier la carte. L’interface est en français et s’adapte au mobile.

| Interface | Services | Données | Infrastructure et livraison |
| --- | --- | --- | --- |
| React 19, Vite 6 | Java 21, Spring Boot 4, Spring Security, OpenFeign | PostgreSQL, Spring Data JPA | Terraform, OCI DevOps, OCIR, Kubernetes OKE |

[![Tableau de bord Moka avec les encaissements, les commandes du jour et les meilleures ventes](docs/apercus/tableau-de-bord.png)](docs/apercus/tableau-de-bord.png)

*Captures réalisées avec des données de démonstration.* [Voir la caisse](docs/apercus/caisse.png) · [Voir les commandes sur mobile](docs/apercus/commandes-mobile.png)

## Du comptoir au tableau de bord

1. **Caisse** — Le vendeur choisit un client enregistré ou « Client de passage », puis ajoute les articles au ticket. La carte initiale propose douze boissons et pâtisseries.
2. **Validation** — Le service de facturation interroge le catalogue pour contrôler les quantités et les prix. Si un tarif a changé depuis l’ouverture du panier, la caisse demande une actualisation.
3. **Règlement** — « Encaisser » enregistre un paiement déjà reçu. « Mettre en attente » conserve le ticket ouvert. L’équipe peut le retrouver dans **Commandes**, confirmer son règlement et imprimer le reçu.
4. **Suivi** — Le tableau de bord distingue la date de création du ticket de celle de son règlement. Les calculs utilisent le fuseau `Africa/Casablanca`.

**Exemple.** Deux cappuccinos à 24 DH et un croissant à 14 DH donnent un ticket de **62 DH**. S’il est créé lundi et réglé mardi, la commande compte pour lundi. Les 62 DH et les trois articles vendus comptent pour mardi. Le panier moyen divise les montants encaissés par le nombre de tickets réglés sur la période.

## Architecture déployée

L’environnement de référence est `ecommerce-dev`, dans la région `af-casablanca-1`. Le navigateur télécharge les fichiers de React depuis Object Storage et exécute l’application localement. Il contacte ensuite les trois API par une adresse HTTPS commune. Customer Service assure la connexion et la gestion des clients, sans servir le frontend.

```mermaid
flowchart TB
    UI["Navigateur · React"] -->|"Fichiers HTTPS"| OS["OCI Object Storage<br/>Interface et photos"]
    UI -->|"Requêtes API"| LB["Load Balancer public<br/>HTTPS 443"]
    subgraph OKE["OKE"]
        B["Billing · 8084<br/>Tickets et règlements"]
        C["Customer · 8082<br/>Connexion et clients"]
        I["Inventory · 8083<br/>Carte et tarifs"]
        B -->|"Client enregistré"| C
        B -->|"Articles et prix"| I
    end
    LB -->|"/api/customers"| C
    LB -->|"/bills"| B
    LB -->|"/api/products"| I
    subgraph DB[" "]
        DC[("customer")]
        DBI[("billing")]
        DI[("inventory")]
    end
    C --> DC
    B --> DBI
    I --> DI
    classDef moka fill:#174637,color:#fff,stroke:#174637
    classDef service fill:#e8f4eb,color:#18362c,stroke:#50876c
    classDef data fill:#fff2d8,color:#624118,stroke:#b98949
    class UI,LB moka
    class C,B,I service
    class DC,DI,DBI,OS data
    style OKE fill:#f5faf6,stroke:#7da88e,color:#163c30
    style DB fill:#fffaf0,stroke:#c59a5d,color:#624118
```

Le contrôleur OCI Native Ingress configure le répartiteur de charge. Celui-ci distribue les requêtes reçues sur `https://51-170-139-140.sslip.io` aux trois services du namespace `commerce` dans Oracle Kubernetes Engine (OKE). Les trois bases logiques partagent un système PostgreSQL privé. Pour ouvrir la caisse, utiliser le lien **Ouvrir Moka** avec son chemin complet jusqu’à `index.html`.

### Contrats des services

| Service | Principales routes | Responsabilité et données |
| --- | --- | --- |
| [Customer](customer-service/src/main/java/net/ayoub/customerservice/) | `POST /api/customers/auth/login`, `GET` et `POST /api/customers`, `PATCH /api/customers/{id}` | Authentifie le personnel. Enregistre les fiches des clients dans `customer`. |
| [Inventory](inventory-service/src/main/java/net/ayoub/inventoryservice/) | `GET` et `POST /api/products`, `PATCH /api/products/{id}` | Gère le nom, le prix et la quantité maximale par ticket dans `inventory`. Le démarrage préserve les articles existants. |
| [Billing](billing-service/src/main/java/net/ayoub/billingservice/) | `POST /bills`, `GET /bills/{id}`, `GET /bills/history?page=0`, `POST /bills/{id}/payments` | Enregistre les tickets et leurs lignes dans `billing`. Conserve le prix unitaire de chaque vente et la date du premier règlement. |

Les [scripts SQL](sql/) séparent les données par service. Billing conserve des identifiants de client et de produit et utilise les API internes pour obtenir leurs détails. Le client de passage porte l’identifiant réservé `0`. L’historique renvoie 100 tickets par page, du plus récent au plus ancien.

<details>
<summary>Exemple de création d’un ticket en attente</summary>

Un administrateur connecté envoie `POST /bills` avec un jeton Bearer. Les identifiants et les tarifs de cet exemple correspondent à la carte initiale.

```json
{
  "customerId": 0,
  "paid": false,
  "items": [
    { "productId": "moka-cappuccino", "quantity": 2, "expectedPrice": 24 },
    { "productId": "moka-croissant", "quantity": 1, "expectedPrice": 14 }
  ]
}
```

Une création réussie renvoie `201` et le ticket. Après réception du règlement, `POST /bills/{id}/payments` renseigne `paidAt`. Répéter cette confirmation conserve la date initiale. Répéter la création peut produire un deuxième ticket.

</details>

### Connexion et droits

| Compte local | Droits |
| --- | --- |
| `admin` | Consulter et modifier les clients et la carte, créer des tickets et confirmer les règlements. |
| `viewer` | Consulter le tableau de bord, la carte, les clients et les tickets en lecture seule. |

Le [contrôleur de connexion](customer-service/src/main/java/net/ayoub/customerservice/config/LoginController.java) vérifie les mots de passe hachés avec PBKDF2 et signe un JWT RSA valable **30 minutes**. Seul Customer reçoit la clé privée et les empreintes des mots de passe. Chaque API vérifie la signature, l’émetteur, l’audience, l’expiration et les droits demandés. Billing transmet le jeton de l’appelant lors des échanges internes.

React garde le jeton en mémoire. Recharger la page ou se déconnecter efface la session du navigateur. Un jeton déjà émis reste valable jusqu’à son expiration. L’accès public aux fichiers de l’interface ne donne aucun droit sur les données métier.

### Réseau et exploitation

Le [VCN](infra/network.tf) couvre `10.0.0.0/16`. Terraform définit un [cluster OKE Enhanced](infra/oke.tf) avec un nœud système, deux nœuds applicatifs et le réseau natif du VCN. Les groupes de sécurité [NSG](infra/nsg.tf) et les [tables de routage](infra/routing.tf) séparent les flux.

| Zone | Sous-réseau | Usage |
| --- | --- | --- |
| Répartiteur public | `10.0.2.0/24` | Entrée HTTPS des API et terminaison TLS. |
| API Kubernetes privée | `10.0.3.0/28` | Administration sur le port 6443 et déploiement par OCI DevOps. |
| Nœuds OKE | `10.0.10.0/24` | Exécution des charges système et applicatives. |
| Pods | `10.0.16.0/20` | Adresses privées des services Spring Boot. |
| PostgreSQL | `10.0.40.0/24` | [Un système PostgreSQL 18 à une instance](infra/postgres.tf), trois bases logiques, port 5432. |
| Bastion | `10.0.50.0/24` | [Tunnel temporaire](infra/bastion.tf) vers l’API privée pour l’administration. |

- **Accès sortants.** La Service Gateway donne accès aux services Oracle couverts par les routes du VCN. La NAT Gateway porte les sorties Internet des sous-réseaux privés concernés.
- **Secrets.** Les manifestes External Secrets référencent OCI Vault pour les connexions aux bases. Le secret Kubernetes `comptoir-login-v1` fournit les clés et les empreintes de connexion. Aucune de ces valeurs ne doit figurer dans Git ou dans le build React.
- **Disponibilité.** Le [manifeste de livraison](k8s/ci-release-template.yaml) définit les sondes de démarrage, de disponibilité et de vie ainsi que la répartition des pods entre nœuds. Il laisse la gestion du nombre de réplicas aux autoscalers existants.
- **Exposition.** Le bucket dédié autorise la lecture des fichiers par URL sans liste publique. Les fichiers portent `Cache-Control: no-store`. Le frontend utilise `VITE_API_URL` pour joindre les API et les services utilisent `WEB_ORIGIN` pour autoriser l’origine du navigateur.

## Architecture cible V5

La V5 présente une trajectoire d’évolution de la plateforme. Elle utilise les exemples génériques `myapp.com`, User, Order et Payment. Les routes et services de Moka sont ceux de la section [Contrats des services](#contrats-des-services).

[![Architecture globale OCI V5, du navigateur au CDN, au cluster OKE privé et aux systèmes PostgreSQL](docs/architecture/OCI_Architecture_Globale_V5.jpg)](docs/architecture/OCI_Architecture_Globale_V5.jpg)

[Ouvrir le schéma en pleine résolution](docs/architecture/OCI_Architecture_Globale_V5.jpg) · [Télécharger la source Draw.io modifiable](docs/architecture/OCI_Architecture_Globale_V5.drawio)

Le fichier Draw.io contient trois pages — **Architecture globale OCI**, **CDN, sécurité et résilience**, **OKE et autoscaling**.

| Sujet | Moka aujourd’hui | Cible représentée dans la V5 |
| --- | --- | --- |
| Frontend | Object Storage accessible directement, sans CDN | Nom de domaine dédié, CDN, cache et origine privée avec accès signé |
| Identité | Deux comptes locaux, JWT émis par Customer | Fournisseur OIDC, Authorization Code avec PKCE |
| Métier | Customer, Inventory et Billing. Billing enregistre les règlements | Exemple User, Order et Payment avec paiements isolés |
| Transport | HTTPS public et appels HTTP internes configurés entre services | HTTPS entre composants, politiques réseau et identités de service |
| Données | Trois bases logiques sur une instance partagée | Systèmes multinœuds séparés et procédures de restauration validées |
| Exploitation | Sondes Kubernetes, journaux de livraison et taille des pools définie dans Terraform | Supervision applicative, traces APM et adaptation du nombre de nœuds |

La [configuration Terraform](infra/public-cicd-prep.tf) prévoit aussi une politique WAF ciblée sur une règle d’injection SQL. Son association effective au répartiteur doit être contrôlée dans l’environnement concerné. La présence du WAF sur le schéma ne suffit pas à établir la couverture des API.

## Livraison continue

Un push sur `main` déclenche la chaîne applicative via le webhook GitHub signé `ecommerce-main-signed`. Le [fichier de build](build_spec.yaml) décrit la compilation et les tests. Les [ressources OCI DevOps](infra/public-cicd-prep.tf) relient la publication des images au déploiement privé.

```mermaid
flowchart LR
    GH["GitHub<br/>Push sur main"] --> CI["OCI DevOps<br/>Tests et build"]
    CI --> OS["Object Storage<br/>Publication React"]
    OS --> REG["OCIR<br/>3 images par SHA"]
    REG --> K["OKE privé<br/>Déploiement"]
    classDef moka fill:#174637,color:#fff,stroke:#174637
    classDef data fill:#fff2d8,color:#624118,stroke:#b98949
    class GH,CI,K moka
    class OS,REG data
```

1. Le build exécute Maven, vérifie le format et la validité de Terraform, teste les calculs de vente et compile React. **Le pipeline applicatif n’exécute pas `terraform apply`.**
2. Il construit les trois images avec Podman. Le SHA complet du commit identifie les images et apparaît dans la balise HTML `meta[name="release"]`.
3. Il envoie les ressources statiques dans le bucket, puis publie `index.html` en dernier. La livraison des images à OCI Container Registry (OCIR) précède le déploiement OKE.
4. OCI DevOps déploie les trois services dans `commerce`. Le modèle Kubernetes est un artefact intégré à Terraform. Si son contenu change, mettre à jour cet artefact après examen du plan avant de lancer la livraison concernée.

**Vérifier une livraison.** Comparer le SHA GitHub, le build OCI, les trois tags OCIR et les images réellement déployées. Vérifier séparément le SHA du frontend. Le retour arrière automatique de l’étape OKE ne restaure pas les fichiers déjà publiés dans Object Storage.

<details>
<summary>Contrôler les déploiements depuis un contexte kubectl connecté au cluster privé</summary>

```sh
kubectl -n commerce get deployments,pods,hpa
kubectl -n commerce rollout status deployment/customer-service-test-228
kubectl -n commerce rollout status deployment/inventory-service-test-228
kubectl -n commerce rollout status deployment/billing-service-test-228
kubectl -n commerce get deployments -o custom-columns="SERVICE:.metadata.name,IMAGE:.spec.template.spec.containers[*].image"
```

Les noms ci-dessus correspondent au manifeste de livraison de cet environnement. Les modèles génériques de `k8s/` peuvent utiliser d’autres noms. Voir aussi le [guide CI/CD](README-CICD.md).

</details>

## Développement local

Pour ouvrir l’interface avec des API authentifiées, suivre le [guide Docker Compose et Vite](docs/demarrage-local.md). Il détaille la configuration des bases et la création de clés réservées au poste de développement.

Pour vérifier le code sans accès à OCI, utiliser un JDK 21, le wrapper Maven du dépôt et Node.js 22 avec npm. Depuis la racine du dépôt, sous PowerShell, exécuter les commandes suivantes.

```powershell
.\mvnw.cmd -B verify
npm.cmd --prefix frontend ci
node --test frontend/sales.test.js
npm.cmd --prefix frontend run build
```

Sous Linux ou macOS, utiliser `./mvnw -B verify` et remplacer `npm.cmd` par `npm`. Les tests Spring utilisent H2 et les tests du tableau de bord s’exécutent avec Node.js. Ils couvrent notamment les rôles, le menu initial, les prix, l’historique, le règlement et les dates. La validation complète du parcours dans un navigateur reste distincte.

### Où intervenir dans le dépôt

| Chemin | Contenu |
| --- | --- |
| [frontend/](frontend/) | Écrans React, [calculs des ventes](frontend/sales.js), styles et [crédits photographiques](frontend/photos/SOURCES.md) |
| [customer-service/](customer-service/) · [inventory-service/](inventory-service/) · [billing-service/](billing-service/) | Modules Maven, contrôleurs, règles métier et tests Spring |
| [sql/](sql/) | Création des bases et tables, scripts d’initialisation |
| [infra/](infra/) | Réseau, sécurité, OKE, PostgreSQL, stockage et DevOps gérés par Terraform |
| [k8s/](k8s/) | Ressources Kubernetes, initialisation des bases, secrets externes et modèles Ingress |
| [scripts/](scripts/) | Outils d’exploitation et de vérification de livraison |
| [docs/architecture/](docs/architecture/) | Export JPEG et source Draw.io de la V5 |

Pour une nouvelle infrastructure, partir de [`terraform.tfvars.example`](infra/terraform.tfvars.example) et vérifier les paramètres du backend OCI, les droits IAM, les références Vault et les coûts avant toute application. Les options publiques et DevOps sont configurables. Les fichiers locaux `.env`, les valeurs Terraform, les états, les plans, les clés et les jetons doivent rester hors du dépôt.

## Limites et améliorations

Les priorités proposées partent des risques pour l’activité du café. Les évolutions de la V5 peuvent ensuite être décidées en fonction du trafic, du coût et du niveau de disponibilité recherché.

| Priorité | Limite et conséquence | Amélioration proposée |
| --- | --- | --- |
| 1 · Fiabilité des ventes | Une requête de création rejouée après une coupure peut créer deux tickets. Les montants utilisent des nombres flottants. | Ajouter une clé d’idempotence à la création, utiliser des décimaux pour les montants et tester les reprises après coupure. |
| 1 · Continuité | Une seule instance PostgreSQL concentre les trois bases. Le dépôt ne démontre pas une restauration complète. | Définir la perte de données et le délai de reprise acceptables, puis chronométrer une restauration isolée avant de dimensionner la haute disponibilité. |
| 1 · Accès | Deux comptes partagés limitent la traçabilité. La limitation des tentatives de connexion est propre à chaque réplique. | Prévoir des comptes nominatifs, un journal d’actions et une limitation commune aux répliques, en conservant une connexion adaptée au personnel. |
| 2 · Stock | La quantité borne un ticket. Une vente ne décrémente pas le stock disponible pour la suivante. | Enregistrer les mouvements de stock, gérer les annulations et tester deux ventes concurrentes du dernier article. |
| 2 · Paiements | La caisse enregistre un règlement reçu au comptoir. Elle ne débite aucune carte et ne gère pas les remboursements. | Si le besoin apparaît, intégrer un prestataire de paiement et rapprocher chaque transaction de son ticket. |
| 2 · Déploiement | Chaque push reconstruit les trois services. Le nouveau frontend peut devenir visible avant les API compatibles. | Filtrer les changements documentaires, cibler les modules modifiés et promouvoir une version du frontend après validation du backend. |
| 3 · Volume et performance | Le navigateur parcourt toutes les pages de l’historique pour calculer les indicateurs. Les photos sont téléchargées sans cache. | Agréger les indicateurs côté Billing, paginer les recherches côté serveur, puis mesurer l’intérêt du cache et d’un CDN. |
| 3 · Exploitation | Les sondes de santé ne mesurent ni le temps d’encaissement ni les erreurs vues par le personnel. | Suivre les latences et erreurs par route, tester les alertes et ajouter un parcours de recette sur un environnement isolé. |
