# Préparation uniquement. Tous les indicateurs restent à false tant que les
# valeurs DNS, certificat, WAF, GitHub et les autorisations IAM ne sont pas validées.

variable "enable_public_ingress_addon" {
  description = "Installer l'add-on OCI Native Ingress (création de LB seulement après configuration Kubernetes)."
  type        = bool
  default     = false
}

variable "enable_frontend_bucket" {
  description = "Créer le bucket Object Storage privé du frontend React."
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

locals {
  public_ingress_enabled  = var.enable_public_ingress_addon
  frontend_bucket_enabled = var.enable_frontend_bucket && var.frontend_bucket_name != ""
  devops_project_enabled  = var.enable_devops_project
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

# Base WAF en observation: SQLi requests are logged with CHECK and not blocked.
# Ajouter les règles OWASP complémentaires après revue des routes et faux positifs.
resource "oci_waf_web_app_firewall_policy" "ecommerce" {
  count = local.public_ingress_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  display_name   = "ecommerce-dev-waf-detection"

  actions {
    name = "allow"
    type = "ALLOW"
  }

  actions {
    name = "check"
    type = "CHECK"
  }

  request_access_control {
    default_action_name = "allow"
  }

  request_protection {
    rules {
      name        = "sql-injection-detection"
      type        = "PROTECTION"
      action_name = "check"

      protection_capabilities {
        key         = "942480"
        version     = 2
        action_name = "check"
      }
    }
  }
}

# Le bucket reste privé. Aucun site statique n'est publié par ce bloc.
resource "oci_objectstorage_bucket" "frontend" {
  count = local.frontend_bucket_enabled ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = var.frontend_bucket_name
  namespace      = data.oci_objectstorage_namespace.current.namespace
  access_type    = "NoPublicAccess"
  storage_tier   = "Standard"
  versioning     = "Enabled"
}

data "oci_objectstorage_namespace" "current" {
  compartment_id = var.compartment_ocid
}

# La zone et le RRset ne sont créés que lorsque domaine et IP du LB sont fournis.
# Il faudra aussi déléguer les NS de la zone au registrar avant publication.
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

resource "oci_devops_connection" "github" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

  project_id      = oci_devops_project.ecommerce[0].id
  connection_type = "GITHUB_ACCESS_TOKEN"
  access_token    = var.github_pat_secret_ocid
  display_name    = "ecommerce-github"
}

resource "oci_devops_build_pipeline" "ecommerce" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
      name          = "OCIR_NAMESPACE"
      default_value = var.ocir_namespace
      description   = "OCI Container Registry namespace, supplied from local Terraform configuration"
    }
  }
}

resource "oci_devops_build_pipeline_stage" "build_test" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

  build_pipeline_id = oci_devops_build_pipeline.ecommerce[0].id
  build_pipeline_stage_predecessor_collection {
    items {
      id = oci_devops_build_pipeline.ecommerce[0].id
    }
  }
  build_pipeline_stage_type = "BUILD"
  display_name              = "Tests-build-images-react"
  image                     = "OL8_X86_64_STANDARD_10"
  build_spec_file           = "build_spec.yaml"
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
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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

# Le déploiement reste explicitement approuvé; l’environnement privé n’autorise
# que le runner DevOps placé sur le sous-réseau API à joindre l’API OKE sur 6443.
resource "oci_devops_deploy_artifact" "oke_manifests" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

  project_id   = oci_devops_project.ecommerce[0].id
  display_name = "ecommerce-private-oke-release"
  description  = "Déploiement privé des trois services après approbation manuelle"
  deploy_pipeline_parameters {
    items {
      name          = "OCIR_NAMESPACE"
      default_value = var.ocir_namespace
      description   = "OCI Container Registry namespace, supplied from local Terraform configuration"
    }
    items {
      name          = "BUILDRUN_HASH"
      default_value = "replace-with-build-tag"
      description   = "Tag immuable du build à déployer; vérifier l’artefact OCIR avant approbation"
    }
  }
}

resource "oci_devops_deploy_environment" "oke_private" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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

resource "oci_devops_deploy_stage" "approve_release" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

  deploy_pipeline_id = oci_devops_deploy_pipeline.ecommerce[0].id
  deploy_stage_type  = "MANUAL_APPROVAL"
  display_name       = "Approbation-avant-deploiement"
  deploy_stage_predecessor_collection {
    items {
      id = oci_devops_deploy_pipeline.ecommerce[0].id
    }
  }
  approval_policy {
    approval_policy_type         = "COUNT_BASED_APPROVAL"
    number_of_approvals_required = 1
  }
}

resource "oci_devops_deploy_stage" "oke_release" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

  deploy_pipeline_id                      = oci_devops_deploy_pipeline.ecommerce[0].id
  deploy_stage_type                       = "OKE_DEPLOYMENT"
  display_name                            = "Deployer-commerce"
  namespace                               = "commerce"
  oke_cluster_deploy_environment_id       = oci_devops_deploy_environment.oke_private[0].id
  kubernetes_manifest_deploy_artifact_ids = [oci_devops_deploy_artifact.oke_manifests[0].id]
  deploy_stage_predecessor_collection {
    items {
      id = oci_devops_deploy_stage.approve_release[0].id
    }
  }
}

resource "oci_devops_build_pipeline_stage" "trigger_release" {
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
  count = local.devops_project_enabled && var.github_repository_url != "" && var.github_pat_secret_ocid != "" ? 1 : 0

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
    frontend_bucket_private          = true
    dns_zone_enabled                 = local.dns_zone_enabled
    api_dns_record_enabled           = local.api_dns_record_enabled
    devops_project_enabled           = local.devops_project_enabled
    waf_policy_created               = local.public_ingress_enabled
    waf_policy_mode                  = "detection-only baseline; review before blocking"
    certificate_ocid_required        = true
    waf_policy_ocid_required         = true
    cdn_provider_and_origin_required = true
  }
}
