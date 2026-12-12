# Préparation uniquement. Tous les indicateurs restent à false tant que les
# valeurs DNS, certificat, WAF, GitHub et les autorisations IAM ne sont pas validées.

variable "enable_public_ingress_addon" {
  description = "Installer l'add-on OCI Native Ingress (création de LB seulement après configuration Kubernetes)."
  type        = bool
  default     = false
}

variable "enable_frontend_bucket" {
  description = "Créer le bucket Object Storage du frontend React."
  type        = bool
  default     = false
}

variable "enable_devops_project" {
  description = "Créer les ressources OCI DevOps une fois les entrées GitHub et IAM prêtes."
  type        = bool
  default     = false
}

variable "public_domain_name" {
  description = "Domaine enregistré et contrôlé par le projet (ex. example.ma)."
  type        = string
  default     = ""
}

variable "api_public_ipv4" {
  description = "IPv4 du LB créé par Native Ingress; utilisée uniquement pour préparer le RRset API."
  type        = string
  default     = ""
}

variable "frontend_bucket_name" {
  description = "Nom globalement unique du bucket privé React."
  type        = string
  default     = ""
}

variable "github_repository_url" {
  description = "URL HTTPS du dépôt GitHub contenant ce projet."
  type        = string
  default     = ""
}

variable "github_branch" {
  description = "Branche surveillée par OCI DevOps."
  type        = string
  default     = "main"
}

variable "github_pat_secret_ocid" {
  description = "OCID du secret Vault contenant le PAT GitHub; jamais la valeur du PAT."
  type        = string
  default     = ""
  sensitive   = true
}

variable "ocir_namespace" {
  description = "OCI Container Registry tenancy namespace configured outside public source."
  type        = string
  default     = ""
}

variable "enable_frontend_hosting" {
  description = "Allow direct object reads without listing in the dedicated React bucket."
  type        = bool
  default     = false
  validation {
    condition     = !var.enable_frontend_hosting || (var.enable_frontend_bucket && var.frontend_bucket_name != "" && var.frontend_api_url != "")
    error_message = "Direct hosting requires the frontend bucket and HTTPS API origin."
  }
}

variable "frontend_api_url" {
  description = "Public HTTPS API origin compiled into the React application."
  validation {
    condition     = var.frontend_api_url == "" || can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?$", var.frontend_api_url))
    error_message = "Use an HTTPS origin without a trailing slash."
  }
  type    = string
  default = ""
}

variable "oidc_authority" {
  description = "OIDC issuer/authority URL; public configuration, not a secret."
  type        = string
  default     = ""
}

variable "oidc_client_id" {
  description = "Public SPA client ID for Authorization Code + PKCE."
  type        = string
  default     = ""
}

variable "oidc_scope" {
  description = "Space-delimited OIDC/API scopes compiled into React."
  type        = string
  default     = "https://ecommerce-dev-api/customers.read https://ecommerce-dev-api/customers.write https://ecommerce-dev-api/products.read https://ecommerce-dev-api/products.write https://ecommerce-dev-api/bills.read https://ecommerce-dev-api/bills.write"
}

locals {
  public_ingress_enabled  = var.enable_public_ingress_addon
  frontend_bucket_enabled = var.enable_frontend_bucket && var.frontend_bucket_name != ""
  frontend_hosting        = var.enable_frontend_hosting
  frontend_origin         = "https://${data.oci_objectstorage_namespace.current.namespace}.objectstorage.af-casablanca-1.oci.customer-oci.com"
  frontend_entry          = "${local.frontend_origin}/n/${data.oci_objectstorage_namespace.current.namespace}/b/${var.frontend_bucket_name}/o/index.html"
  devops_project_enabled  = var.enable_devops_project
  app_pipeline_enabled    = local.devops_project_enabled && var.github_repository_url != "" && nonsensitive(var.github_pat_secret_ocid != "")
  dns_zone_enabled        = var.enable_public_ingress_addon && var.public_domain_name != ""
  api_dns_record_enabled  = local.dns_zone_enabled && var.api_public_ipv4 != ""
}

# Le cluster est Enhanced: l'add-on peut utiliser l'identité de workload OCI.
# Il crée le contrôleur; le Load Balancer est ensuite géré par Native Ingress
# depuis l'IngressClassParameters et les annotations Kubernetes.
resource "oci_containerengine_addon" "native_ingress" {
  count = local.public_ingress_enabled ? 1 : 0

  addon_name                       = "NativeIngressController"
  cluster_id                       = oci_containerengine_cluster.ecommerce.id
  remove_addon_resources_on_delete = false
  version                          = "v1.4.7"

  depends_on = [
    oci_containerengine_addon.cert_manager,
    oci_identity_policy.native_ingress,
  ]

  configurations {
    key   = "authType"
    value = "workloadIdentity"
  }

  configurations {
    key   = "compartmentId"
    value = var.compartment_ocid
  }

  configurations {
    key   = "loadBalancerSubnetId"
    value = oci_core_subnet.load_balancer.id
  }
}

resource "oci_containerengine_addon" "cert_manager" {
  count = local.public_ingress_enabled ? 1 : 0

  addon_name                       = "CertManager"
  cluster_id                       = oci_containerengine_cluster.ecommerce.id
  remove_addon_resources_on_delete = false
  version                          = "v1.21.3"
}

resource "oci_identity_policy" "native_ingress" {
  count = local.public_ingress_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = "ecommerce-dev-native-ingress-workload"
  description    = "Least-privilege workload identity for the OKE Native Ingress add-on in ecommerce-dev."

  statements = [for permission in [
    "manage load-balancers",
    "use virtual-network-family",
    "manage cabundles",
    "manage cabundle-associations",
    "manage leaf-certificates",
    "read leaf-certificate-bundles",
    "manage leaf-certificate-versions",
    "manage certificate-associations",
    "read certificate-authorities",
    "manage certificate-authority-associations",
    "read certificate-authority-bundles",
    "read public-ips",
    "manage floating-ips",
    "manage waf-family",
    "read cluster-family",
  ] : "Allow any-user to ${permission} in compartment ${data.oci_identity_compartment.projet.name} where all {request.principal.type = 'workload', request.principal.namespace = 'native-ingress-controller-system', request.principal.service_account = 'oci-native-ingress-controller', request.principal.cluster_id = '${oci_containerengine_cluster.ecommerce.id}'}"]
}

# This baseline blocks the selected SQL-injection capability and allows other traffic.
# Expand managed rules only after reviewing traffic and false positives.
resource "oci_core_public_ip" "public_ingress" {
  count = local.public_ingress_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  display_name   = "ecommerce-dev-public-ingress-ip"
  lifetime       = "RESERVED"
  # Native Ingress owns the attachment to the load balancer.
  lifecycle {
    ignore_changes = [private_ip_id]
  }
}

resource "oci_waf_web_app_firewall_policy" "ecommerce" {
  count = local.public_ingress_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  display_name   = "ecommerce-dev-waf-sqli-block"

  actions {
    name = "allow"
    type = "ALLOW"
  }

  actions {
    name = "block"
    type = "RETURN_HTTP_RESPONSE"
    code = 403
  }

  request_access_control {
    default_action_name = "allow"
  }

  request_protection {
    rules {
      name        = "sql-injection-detection"
      type        = "PROTECTION"
      action_name = "block"

      protection_capabilities {
        key     = "942480"
        version = 2
      }
    }
  }
}

# Public object reads are limited to the dedicated frontend bucket.
resource "oci_objectstorage_bucket" "frontend" {
  count = local.frontend_bucket_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = var.frontend_bucket_name
  namespace      = data.oci_objectstorage_namespace.current.namespace
  access_type    = local.frontend_hosting ? "ObjectReadWithoutList" : "NoPublicAccess"
  storage_tier   = "Standard"
  versioning     = "Enabled"
}

data "oci_objectstorage_namespace" "current" {
  compartment_id = var.compartment_ocid
}

# DNS is optional and disabled for the no-custom-domain path.
resource "oci_dns_zone" "public" {
  count = local.dns_zone_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = var.public_domain_name
  zone_type      = "PRIMARY"
}

resource "oci_dns_rrset" "api" {
  count = local.api_dns_record_enabled ? 1 : 0

  domain          = "api.${var.public_domain_name}"
  rtype           = "A"
  zone_name_or_id = oci_dns_zone.public[0].name

  items {
    domain = "api.${var.public_domain_name}"
    rdata  = var.api_public_ipv4
    rtype  = "A"
    ttl    = 300
  }
}

# La connexion n'est créée que quand l'URL GitHub et l'OCID du secret PAT sont
# renseignés. Le jeton lui-même reste exclusivement dans OCI Vault.
resource "oci_devops_project" "ecommerce" {
  count = local.devops_project_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = "ecommerce-devops"
  notification_config {
    topic_id = oci_ons_notification_topic.devops[0].id
  }
  description = "Build et déploiement contrôlés de la plateforme ecommerce"
}

resource "oci_ons_notification_topic" "devops" {
  count = local.devops_project_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = "ecommerce-devops-notifications"
  description    = "Build notifications for ecommerce"
}

resource "oci_logging_log_group" "devops" {
  count          = local.app_pipeline_enabled ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "ecommerce-devops"
}

resource "oci_logging_log" "devops" {
  count              = local.app_pipeline_enabled ? 1 : 0
  display_name       = "ecommerce-build-and-deploy"
  log_group_id       = oci_logging_log_group.devops[0].id
  log_type           = "SERVICE"
  is_enabled         = true
  retention_duration = 30
  configuration {
    source {
      category    = "all"
      resource    = oci_devops_project.ecommerce[0].id
      service     = "devops"
      source_type = "OCISERVICE"
    }
  }
}

resource "oci_devops_connection" "github" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id      = oci_devops_project.ecommerce[0].id
  connection_type = "GITHUB_ACCESS_TOKEN"
  access_token    = var.github_pat_secret_ocid
  display_name    = "ecommerce-github"
}

resource "oci_identity_policy" "devops_github_secret" {
  count = local.app_pipeline_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = "ecommerce-devops-github-secret"
  description    = "Read the GitHub source credential for this connection and build pipeline"
  statements = [
    for principal in [oci_devops_connection.github[0].id, oci_devops_build_pipeline.ecommerce[0].id] :
    "Allow any-user to read secret-bundles in compartment id ${var.compartment_ocid} where all {request.principal.id = '${principal}', target.secret.id = '${var.github_pat_secret_ocid}'}"
  ]
}

resource "oci_devops_build_pipeline" "ecommerce" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id   = oci_devops_project.ecommerce[0].id
  display_name = "ecommerce-build"
  description  = "Tests backend/frontend, fabrique les images et prépare les assets React"

  build_pipeline_parameters {
    items {
      name          = "BUILDRUN_HASH"
      default_value = "set-by-managed-build"
      description   = "Tag immuable produit depuis OCI_BUILD_RUN_ID; vérifier la valeur du build avant publication"
    }
    items {
      name          = "FRONTEND_BUCKET_NAME"
      default_value = local.frontend_bucket_enabled ? var.frontend_bucket_name : ""
      description   = "Bucket privé d’assets React; vide tant que la publication n’est pas autorisée"
    }
    items {
      name          = "REGISTRY_NAMESPACE"
      default_value = var.ocir_namespace
      description   = "OCI Container Registry namespace, supplied from local Terraform configuration"
    }
    items {
      name          = "VITE_API_URL"
      default_value = var.frontend_api_url != "" ? var.frontend_api_url : "/"
      description   = "Public HTTPS API base URL; required before frontend assets can be published"
    }
    items {
      name          = "VITE_OIDC_AUTHORITY"
      default_value = var.oidc_authority
      description   = "OIDC issuer URL; required before frontend assets can be published"
    }
    items {
      name          = "VITE_OIDC_CLIENT_ID"
      default_value = var.oidc_client_id
      description   = "Public SPA client ID; required before frontend assets can be published"
    }
    items {
      name          = "VITE_OIDC_SCOPE"
      default_value = var.oidc_scope
      description   = "OIDC/API scopes"
    }
  }
}

data "oci_identity_compartment" "pipeline_project" {
  count = local.app_pipeline_enabled ? 1 : 0
  id    = var.compartment_ocid
}

resource "oci_identity_dynamic_group" "registry_publisher" {
  count          = local.app_pipeline_enabled ? 1 : 0
  compartment_id = data.oci_identity_compartment.pipeline_project[0].compartment_id
  name           = "ecommerce-ocir-build"
  description    = "Only the ecommerce build pipeline can publish service images"
  matching_rule  = "ALL {resource.type = 'devopsbuildpipeline', resource.id = '${oci_devops_build_pipeline.ecommerce[0].id}'}"
}

resource "oci_identity_policy" "devops_release" {
  count = local.app_pipeline_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = "ecommerce-devops-release"
  description    = "Access for the existing commerce build and OKE release pipelines"
  statements = concat([
    # OCIR checks REPOSITORY_CREATE when initiating an image layer upload.
    for service in ["customer", "inventory", "billing"] :
    "Allow dynamic-group id ${oci_identity_dynamic_group.registry_publisher[0].id} to {REPOSITORY_READ, REPOSITORY_UPDATE, REPOSITORY_INSPECT, REPOSITORY_CREATE} in compartment id ${var.compartment_ocid} where all {request.operation != 'CreateContainerRepository', target.repo.name = 'ecommerce/${service}-service'}"
    ], [
    "Allow any-user to read devops-family in compartment id ${var.compartment_ocid} where any {request.principal.id = '${oci_devops_build_pipeline.ecommerce[0].id}', request.principal.id = '${oci_devops_deploy_pipeline.ecommerce[0].id}'}",
    # CreateDeployment does not supply the stored target.pipeline.id attribute.
    "Allow any-user to {DEVOPS_DEPLOYMENT_CREATE} in compartment id ${var.compartment_ocid} where request.principal.id = '${oci_devops_build_pipeline.ecommerce[0].id}'",
    "Allow any-user to manage cluster in compartment id ${var.compartment_ocid} where all {request.principal.id = '${oci_devops_deploy_pipeline.ecommerce[0].id}', target.cluster.id = '${oci_containerengine_cluster.ecommerce.id}'}",
    "Allow any-user to read subnets in compartment id ${var.compartment_ocid} where all {request.principal.id = '${oci_devops_deploy_pipeline.ecommerce[0].id}', request.operation = 'GetSubnet'}"
    ], local.frontend_bucket_enabled ? [
    "Allow any-user to read buckets in compartment id ${var.compartment_ocid} where all {request.principal.id = '${oci_devops_build_pipeline.ecommerce[0].id}', target.bucket.name = '${var.frontend_bucket_name}'}",
    "Allow any-user to manage objects in compartment id ${var.compartment_ocid} where all {request.principal.id = '${oci_devops_build_pipeline.ecommerce[0].id}', target.bucket.name = '${var.frontend_bucket_name}', any {request.permission = 'OBJECT_CREATE', request.permission = 'OBJECT_OVERWRITE', request.permission = 'OBJECT_INSPECT'}}"
  ] : [])
}

resource "oci_devops_build_pipeline_stage" "build_test" {
  count = local.app_pipeline_enabled ? 1 : 0

  build_pipeline_id = oci_devops_build_pipeline.ecommerce[0].id
  build_pipeline_stage_predecessor_collection {
    items {
      id = oci_devops_build_pipeline.ecommerce[0].id
    }
  }
  build_pipeline_stage_type          = "BUILD"
  display_name                       = "Tests-build-images-react"
  image                              = "OL8_X86_64_STANDARD_10"
  build_spec_file                    = "build_spec.yaml"
  stage_execution_timeout_in_seconds = 3600
  build_runner_shape_config {
    build_runner_type = "CUSTOM"
    ocpus             = 1
    memory_in_gbs     = 8
  }
  build_source_collection {
    items {
      connection_type = "GITHUB"
      branch          = var.github_branch
      connection_id   = oci_devops_connection.github[0].id
      name            = "ecommerce"
      repository_url  = var.github_repository_url
    }
  }
}

# Les tags sont uniques par build et les artefacts DevOps publient les images
# seulement après la réussite des tests. Les images :ci restent de simples
# sorties locales du build pour satisfaire outputArtifacts.
resource "oci_devops_deploy_artifact" "customer_image" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id                 = oci_devops_project.ecommerce[0].id
  deploy_artifact_type       = "DOCKER_IMAGE"
  argument_substitution_mode = "SUBSTITUTE_PLACEHOLDERS"
  display_name               = "customer-service-image"
  deploy_artifact_source {
    deploy_artifact_source_type = "OCIR"
    image_uri                   = "af-casablanca-1.ocir.io/${var.ocir_namespace}/ecommerce/customer-service:$${BUILDRUN_HASH}"
  }
}

resource "oci_devops_deploy_artifact" "inventory_image" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id                 = oci_devops_project.ecommerce[0].id
  deploy_artifact_type       = "DOCKER_IMAGE"
  argument_substitution_mode = "SUBSTITUTE_PLACEHOLDERS"
  display_name               = "inventory-service-image"
  deploy_artifact_source {
    deploy_artifact_source_type = "OCIR"
    image_uri                   = "af-casablanca-1.ocir.io/${var.ocir_namespace}/ecommerce/inventory-service:$${BUILDRUN_HASH}"
  }
}

resource "oci_devops_deploy_artifact" "billing_image" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id                 = oci_devops_project.ecommerce[0].id
  deploy_artifact_type       = "DOCKER_IMAGE"
  argument_substitution_mode = "SUBSTITUTE_PLACEHOLDERS"
  display_name               = "billing-service-image"
  deploy_artifact_source {
    deploy_artifact_source_type = "OCIR"
    image_uri                   = "af-casablanca-1.ocir.io/${var.ocir_namespace}/ecommerce/billing-service:$${BUILDRUN_HASH}"
  }
}

resource "oci_devops_build_pipeline_stage" "deliver_images" {
  count = local.app_pipeline_enabled ? 1 : 0

  build_pipeline_id = oci_devops_build_pipeline.ecommerce[0].id
  build_pipeline_stage_predecessor_collection {
    items {
      id = oci_devops_build_pipeline_stage.build_test[0].id
    }
  }
  build_pipeline_stage_type = "DELIVER_ARTIFACT"
  display_name              = "Publier-images-OCIR"
  deliver_artifact_collection {
    items {
      artifact_id   = oci_devops_deploy_artifact.customer_image[0].id
      artifact_name = "customer-image"
    }
    items {
      artifact_id   = oci_devops_deploy_artifact.inventory_image[0].id
      artifact_name = "inventory-image"
    }
    items {
      artifact_id   = oci_devops_deploy_artifact.billing_image[0].id
      artifact_name = "billing-image"
    }
  }
}

# Trusted pushes to main deploy the application automatically. Terraform apply
# remains a separate, manually approved operation after a reviewed plan.
resource "oci_devops_deploy_artifact" "oke_manifests" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id                 = oci_devops_project.ecommerce[0].id
  deploy_artifact_type       = "KUBERNETES_MANIFEST"
  argument_substitution_mode = "SUBSTITUTE_PLACEHOLDERS"
  display_name               = "ecommerce-oke-manifests"
  deploy_artifact_source {
    deploy_artifact_source_type = "INLINE"
    base64encoded_content       = base64encode(file("${path.module}/../k8s/ci-release-template.yaml"))
  }
}

resource "oci_devops_deploy_pipeline" "ecommerce" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id   = oci_devops_project.ecommerce[0].id
  display_name = "ecommerce-private-oke-release"
  description  = "Private rolling release of the three production Deployments"
  deploy_pipeline_parameters {
    items {
      name          = "WEB_ORIGIN"
      default_value = local.frontend_hosting ? local.frontend_origin : local.oidc_public_url
      description   = "Browser origin permitted by the three APIs"
    }
    items {
      name          = "REGISTRY_NAMESPACE"
      default_value = var.ocir_namespace
      description   = "OCI Container Registry namespace, supplied from local Terraform configuration"
    }
    items {
      name          = "BUILDRUN_HASH"
      default_value = "replace-with-build-tag"
      description   = "Immutable commit tag produced by the trusted main build"
    }
    items {
      name          = "FRONTEND_BUCKET_NAME"
      default_value = local.frontend_bucket_enabled ? var.frontend_bucket_name : ""
      description   = "Frontend assets bucket"
    }
    items {
      name          = "VITE_API_URL"
      default_value = var.frontend_api_url != "" ? var.frontend_api_url : "/"
      description   = "Public HTTPS API base URL"
    }
    items {
      name          = "VITE_OIDC_AUTHORITY"
      default_value = var.oidc_authority
      description   = "OIDC issuer URL"
    }
    items {
      name          = "VITE_OIDC_CLIENT_ID"
      default_value = var.oidc_client_id
      description   = "Public SPA client ID"
    }
    items {
      name          = "VITE_OIDC_SCOPE"
      default_value = var.oidc_scope
      description   = "OIDC/API scopes"
    }
  }
}

resource "oci_devops_deploy_environment" "oke_private" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id              = oci_devops_project.ecommerce[0].id
  deploy_environment_type = "OKE_CLUSTER"
  display_name            = "ecommerce-dev-oke-private"
  description             = "Accès privé via le sous-réseau API et un NSG DevOps dédié"
  cluster_id              = oci_containerengine_cluster.ecommerce.id
  network_channel {
    network_channel_type = "PRIVATE_ENDPOINT_CHANNEL"
    subnet_id            = oci_core_subnet.oke_api.id
    nsg_ids              = [oci_core_network_security_group.ecommerce["devops_deployer"].id]
  }
}

resource "oci_devops_deploy_stage" "oke_release" {
  count = local.app_pipeline_enabled ? 1 : 0

  deploy_pipeline_id                      = oci_devops_deploy_pipeline.ecommerce[0].id
  deploy_stage_type                       = "OKE_DEPLOYMENT"
  display_name                            = "Deployer-commerce"
  namespace                               = "commerce"
  oke_cluster_deploy_environment_id       = oci_devops_deploy_environment.oke_private[0].id
  kubernetes_manifest_deploy_artifact_ids = [oci_devops_deploy_artifact.oke_manifests[0].id]
  rollback_policy {
    policy_type = "AUTOMATED_STAGE_ROLLBACK_POLICY"
  }
  deploy_stage_predecessor_collection {
    items {
      id = oci_devops_deploy_pipeline.ecommerce[0].id
    }
  }
}

resource "oci_devops_build_pipeline_stage" "trigger_release" {
  count = local.app_pipeline_enabled ? 1 : 0

  build_pipeline_id = oci_devops_build_pipeline.ecommerce[0].id
  build_pipeline_stage_predecessor_collection {
    items {
      id = oci_devops_build_pipeline_stage.deliver_images[0].id
    }
  }
  build_pipeline_stage_type      = "TRIGGER_DEPLOYMENT_PIPELINE"
  display_name                   = "Demarrer-release-apres-publication"
  deploy_pipeline_id             = oci_devops_deploy_pipeline.ecommerce[0].id
  is_pass_all_parameters_enabled = true
}

resource "oci_devops_trigger" "github_push" {
  count = local.app_pipeline_enabled ? 1 : 0

  project_id     = oci_devops_project.ecommerce[0].id
  connection_id  = oci_devops_connection.github[0].id
  trigger_source = "GITHUB"
  display_name   = "ecommerce-main-push"

  actions {
    type              = "TRIGGER_BUILD_PIPELINE"
    build_pipeline_id = oci_devops_build_pipeline.ecommerce[0].id
    filter {
      trigger_source = "GITHUB"
      events         = ["PUSH"]
      include {
        head_ref = var.github_branch
      }
    }
  }
}

output "public_cicd_preparation" {
  description = "État des ressources publiques/CI-CD optionnelles. Aucun endpoint public n'est activé par défaut."
  value = {
    native_ingress_addon_enabled     = local.public_ingress_enabled
    frontend_bucket_enabled          = local.frontend_bucket_enabled
    frontend_bucket_private          = !local.frontend_hosting
    frontend_url                     = local.frontend_hosting ? local.frontend_entry : null
    dns_zone_enabled                 = local.dns_zone_enabled
    api_dns_record_enabled           = local.api_dns_record_enabled
    devops_project_enabled           = local.devops_project_enabled
    waf_policy_created               = local.public_ingress_enabled
    waf_policy_mode                  = "block selected SQL injection rule 942480; allow remaining requests"
    certificate_ocid_required        = true
    reserved_public_ipv4_ocid        = local.public_ingress_enabled ? oci_core_public_ip.public_ingress[0].id : null
    reserved_public_ipv4             = local.public_ingress_enabled ? oci_core_public_ip.public_ingress[0].ip_address : null
    waf_policy_ocid_required         = true
    cdn_provider_and_origin_required = false
  }
}

output "public_ingress_bindings" {
  description = "Resource identifiers consumed by the rendered Kubernetes ingress manifests."
  value = local.public_ingress_enabled ? {
    compartment_id          = var.compartment_ocid
    load_balancer_subnet_id = oci_core_subnet.load_balancer.id
    load_balancer_nsg_id    = oci_core_network_security_group.ecommerce["load_balancer"].id
    public_ip_id            = oci_core_public_ip.public_ingress[0].id
    public_ipv4             = oci_core_public_ip.public_ingress[0].ip_address
    waf_policy_id           = oci_waf_web_app_firewall_policy.ecommerce[0].id
  } : null
}
