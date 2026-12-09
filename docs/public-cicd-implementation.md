# Préparation accès public et CI/CD OCI

État: préparation locale; aucun `apply`, add-on, bucket, DNS, WAF, pipeline, LB public ou route publique n'a été créé dans cette étape.

## Architecture cible

* OCI Native Ingress Controller sur le cluster Enhanced et CNI OCI VCN-native. Dans ce mode, le LB cible directement les IP des pods. Le modèle `k8s/public-ingress-template.yaml` conserve les routes `/api/customers`, `/api/products` et `/bills` et utilise les ports backend actuels 8082, 8083 et 8084.
* HTTPS du client au LB avec un certificat Certificates Service. Les services Spring Boot écoutent actuellement en HTTP; le modèle désactive le TLS backend à l'intérieur du VCN. Pour un chiffrement de bout en bout, il faudra d'abord configurer TLS dans les trois backends et leurs sondes.
* WAF associé via l'annotation Native Ingress. Son mode, ses règles OWASP et le WAF OCID sont à fixer avant de publier le DNS.
* Bucket Object Storage privé pour `frontend/dist`. Un CDN ne doit pas rendre le bucket public; il faut choisir un fournisseur et vérifier son mécanisme d'origine privée authentifiée. Aucune URL PAR persistante ne sera placée dans React.
* OCI DNS A record pour `api.<domaine>` après acquisition de l'adresse LB; délégation de la zone au registrar requise. Le frontend aura un hostname distinct et les URI de redirection OIDC/CORS correspondantes.

## Pré-requis et droits à approuver avant activation

`infra/public-cicd-prep.tf` garde tous ses indicateurs à `false`. L'activation Native Ingress nécessite la politique workload identity officielle, restreinte à ce cluster Enhanced, au namespace `native-ingress-controller-system` et au ServiceAccount `oci-native-ingress-controller`. Actions OCI demandées par l'add-on: `manage load-balancers`, `use virtual-network-family`, gestion/lecture des ressources Certificates, `read public-ips`, `manage floating-ips`, `manage waf-family` et `read cluster-family`, uniquement dans `ecommerce-dev`. La syntaxe complète et les étapes sont documentées par Oracle dans les prérequis Native Ingress.

Pour l'étape CI/CD OCI DevOps, créer un groupe dynamique dédié aux ressources DevOps et demander un policy review distinct avant activation:

```text
Allow dynamic-group <ecommerce-devops-builders> to read secret-family in compartment ecommerce-dev
Allow dynamic-group <ecommerce-devops-builders> to manage repos in compartment ecommerce-dev
Allow dynamic-group <ecommerce-devops-deployers> to read all-artifacts in compartment ecommerce-dev
Allow dynamic-group <ecommerce-devops-deployers> to manage cluster in compartment ecommerce-dev
```

Ces verbes OCI sont ceux documentés par Oracle pour build et déploiement. Avant la création, réduire `manage repos` aux trois dépôts nommés si les conditions IAM `target.repo.name` sont acceptées par l'analyse de politique de la tenancy. Le principal de build ne doit pas réutiliser `customer-oke-puller` (lecture seule). Le PAT GitHub doit être saisi dans Vault, puis seul son OCID passe à Terraform. Le workflow de déploiement vers OKE privé nécessite aussi un environnement DevOps et un chemin réseau privé; le plan des NSG/subnet et le rôle de deployment pipeline devront être revus séparément.

## Pipeline préparée

`build_spec.yaml` exécute `./mvnw -B verify`, `npm ci`, `npm run build` et fabrique les trois images avec Podman sur un runner OCI DevOps OL8. Le Terraform prépare le projet, la connexion GitHub Vault-backed, le managed build stage et un déclencheur `PUSH` limité à la branche configurée. Les artefacts OCIR et le sync Object Storage demandent encore leurs ressources/permissions de livraison; ne pas ajouter d'auth token dans le build spec. Les images doivent ensuite être taguées par commit/build ID et déployées par OCI DevOps vers l'environnement OKE privé. Le build d'image doit utiliser le mode de livraison OCI DevOps approuvé vers OCIR, puis mettre à jour les Deployments par digest.

La racine actuelle ne contient ni dépôt Git initialisé, ni URL GitHub, ni domaine, ni certificat, ni OCID du PAT GitHub. Ces champs restent vides par défaut; aucun webhook ne peut être activé avant de les renseigner.

## OIDC et sécurité

Conserver OAuth Authorization Code + PKCE pour React, aucune clé client dans le navigateur, validation de l'émetteur/JWKS/audience côté Spring et scopes de lecture/écriture. Billing garde son identité client-credentials distincte pour Customer/Inventory. Avant publication, fournir l'issuer OIDC, l'audience API, le client public React et les redirections HTTPS. Aucun secret OIDC ne doit être une valeur de ConfigMap.

## Estimation incrémentale de validation

Hypothèses: région Maroc, 730 h/mois, un bucket de 5 GB, 20 builds/mois de 20 minutes, première instance LB et WAF du tenancy disponibles. Les tarifs Oracle publics sont des références globales; le calcul final Casablanca doit être confirmé dans OCI Cost Estimator.

| Ressource | Estimation incrémentale de validation |
|---|---:|
| OKE cluster Enhanced et 3 workers existants | 0 USD additionnel dans cette étape; coût courant non inclus |
| Deux pods/service et HPA min 2 | 0 USD tant qu'ils tiennent sur les 2 workers existants; HPA max 6 n'ajoute pas de capacité par lui-même |
| Native Ingress controller | Pas de VM dédiée; le LB est géré par l'add-on |
| Public Flexible Load Balancer | 0 USD dans l'hypothèse du premier LB et ≤10 Mbps gratuits; au-delà, débit/IPv4 selon compteur régional |
| OCI WAF | 0 USD dans l'hypothèse du premier WAF et ≤10 millions de requêtes/mois; au-delà du quota, facturation à vérifier |
| Bucket React privé 5 GB | Environ 0,13 USD/mois avec le tarif de référence 0,0255 USD/GB-mois, hors requêtes/egress |
| OCI DevOps builds | Environ 0,31 USD/mois pour 6 h de runner (20 × 18 min); dépend du temps effectif. Projet, pipeline et déploiement n'ont pas de frais de service annoncés séparément |
| DNS + certificat | Zone/queries selon le tarif régional; certificats importés ou gérés selon le CA et le cycle choisi |
| CDN + origine privée | Non chiffrable avant le fournisseur, la distribution, le trafic et le mécanisme d'origine. Un proxy/API Gateway/Function peut ajouter des coûts. |

Référence de prix de base calculable pour les coûts déjà courants: E5 1 OCPU/8 GB vaut environ 0,046 USD/h sur la liste globale (0,030 OCPU + 8 × 0,002 mémoire), soit 33,58 USD/mois par worker; trois workers environ 100,74 USD/mois. L'Enhanced cluster est affiché à 0,13106 USD/h dans la page régionale Oracle, soit environ 95,67 USD/mois. Ces coûts existent déjà et ne sont pas déclenchés par le présent fichier.

## Entrées nécessaires pour terminer les plans

1. URL HTTPS du dépôt GitHub et branche de livraison.
2. OCID de secret Vault contenant un PAT GitHub à portée minimale `contents:read`/webhook requise.
3. Domaine enregistré, hostname API et frontend, et méthode de validation DNS du certificat.
4. Choix du mode WAF (détection puis blocage) et seuils.
5. CDN retenu et confirmation du mécanisme d'accès à l'origine privée.
6. Valeurs OIDC: issuer, audience, client React, redirect URIs et scopes; secret client credentials Billing dans Vault.
7. Confirmation/approbation des politiques IAM Native Ingress et OCI DevOps, puis revue du plan avant chaque activation.

## Vérification de préparation — 2026-12-09

Terraform est formaté et `terraform validate` réussit. Les changements restent inactifs par défaut (`enable_public_ingress_addon`, `enable_frontend_bucket`, `enable_devops_project` sont `false`). Aucun plan d’exposition publique ni `apply` n’a été exécuté.

La pipeline préparée comprend maintenant :

- Un build GitHub déclenché par `PUSH`, tests Maven, build React, et fabrication d’images Customer/Inventory/Billing avec un tag de build unique.
- Une étape OCI DevOps de livraison des trois images aux artefacts OCIR versionnés; aucun jeton OCIR n’est stocké dans le dépôt.
- Une étape Object Storage optionnelle via identité de ressource OCI CLI, uniquement si `FRONTEND_BUCKET_NAME` est configuré; le bucket Terraform reste privé.
- Un artefact Kubernetes issu des manifests actuels, gardant `postgres_access`, TLS et les contraintes de placement, puis une étape de déploiement dans `commerce` via endpoint privé. L’approbation manuelle précède le déploiement.
- Un NSG runner DevOps dédié qui limite son accès à l’API OKE privée à TCP 6443. Ces règles ne sont créées que lorsque `enable_devops_project=true`.

Il reste nécessaire de fournir l’URL et la branche GitHub, l’OCID Vault du PAT, et d’approuver les policies IAM dynamiques limitées aux ressources. Le BuildSpec n’a pas encore été exécuté par OCI DevOps; la substitution du tag, la publication des artefacts, l’upload Object Storage et le déploiement OKE devront être vérifiés au premier build avant d’autoriser des livraisons automatiques.

Native Ingress, WAF, DNS et bucket restent préparés mais désactivés. Le certificat HTTPS et le domaine n’ont pas été fournis. Le CDN reste à sélectionner, avec son mode d’accès authentifié à l’origine privée; aucune ressource CDN n’est déclarée tant que ce choix n’est pas établi.

### Mise à jour de l’estimation

Le runner DevOps standard est estimé à 2 OCPU et 8 Go. Avec le tarif de référence E5 global de 0,076 USD/h pour cette taille, 20 builds de 18 à 20 minutes représentent environ 0,46 à 0,51 USD/mois. Le calcul antérieur à 0,31 USD utilisait par erreur le tarif d’un worker 1 OCPU/8 Go.

À `maxReplicas=6` pour chacun des trois Deployments, les seules requests CPU des 18 pods atteignent 3,6 OCPU. Les deux workers applicatifs actuels fournissent 2 OCPU bruts au total; le HPA ne peut donc pas atteindre ce maximum avec la capacité actuelle. Deux workers E5 1 OCPU/8 Go supplémentaires constitueraient un plancher brut théorique d’environ 67,16 USD/mois; les ressources réservées et DaemonSets peuvent exiger plus. Aucun worker n’est ajouté dans ce changement.

Le montant ci-dessus ne comprend pas le cluster Enhanced ni les trois workers déjà en service, estimés en référence à environ 196,41 USD/mois (95,67 USD cluster + 100,74 USD nœuds), ni PostgreSQL, volumes, sauvegardes ou trafic. Les premières offres Load Balancer et WAF peuvent être sans frais jusqu’aux seuils publiés, sous réserve d’éligibilité de la tenancy; le bucket privé de 5 Go reste autour de 0,13 USD/mois hors requêtes et egress. Le coût CDN, DNS et certificat dépend du fournisseur, du domaine et du volume de trafic.

## Publication HTTPS sans domaine personnalisé

Depuis janvier 2026, Let's Encrypt émet des certificats publics pour IPv4/IPv6, mais leur validité est limitée à six jours. Le parcours possible est donc: réserver une IPv4 stable pour le Load Balancer, émettre et renouveler automatiquement le certificat IP, importer chaque certificat renouvelé dans OCI Certificates, puis laisser Native Ingress associer son OCID au listener HTTPS. OCI Native Ingress accepte les certificats importés; OCI ne les renouvelle pas automatiquement. Le mécanisme ACME et la mise à jour du certificat importé doivent donc être automatisés et testés avant d'ouvrir le port 443. Aucune clé privée ni clé ACME ne doit être commitée; les valeurs restent dans Vault et l'émission/rotation doit être confiée à une identité OCI limitée. Le CDN et la validation navigateur du frontend sur IP restent à vérifier séparément.

## Limites avant une activation CI/CD

Le buildspec livre des images à des artefacts OCI DevOps avec des tags basés sur le commit source; le namespace OCIR est fourni par la configuration locale, pas inscrit dans le code public. Le déclencheur est limité aux événements `PUSH` sur `main`; aucun événement Pull Request ne déclenche les étapes privilégiées. Le déploiement OKE garde une approbation manuelle.

La pipeline Terraform n'est pas activable tant que l'état local existant n'est pas migré vers un backend distant privé. Un runner éphémère sans cet état ferait un plan trompeur. Il faut préparer un stockage d'état privé, approuver son coût et ses règles IAM, migrer l'état sans le réinitialiser, puis tester `fmt`, `validate` et `plan`; l'étape `apply` restera derrière approbation. Le contrôle post-déploiement et le rollback applicatif automatiques restent à ajouter et à valider dans OCI DevOps. L'invalidation CDN attend encore le choix du fournisseur et de son API d'origine privée.

Sans domaine enregistré, il n'y a pas de nom DNS contrôlé pour le frontend/API. Un certificat IP public de courte durée peut protéger HTTPS, mais son renouvellement toutes les six journées augmente le risque d'interruption; la configuration reste au stade de préparation.
