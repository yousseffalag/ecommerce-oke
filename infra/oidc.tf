variable "enable_oidc_apps" {
  description = "Create the combined API resource and public SPA client in the selected OCI Identity Domain."
  type        = bool
  default     = false
}

variable "oidc_identity_domain_ocid" {
  description = "OCID of the OCI IAM Identity Domain used by the application."
  type        = string
  default     = ""
}

variable "oidc_api_audience" {
  description = "Audience URI for Customer, Inventory, and Billing API access tokens."
  type        = string
  default     = "https://ecommerce-dev-api/"
}

variable "oidc_additional_redirect_origins" {
  description = "Additional HTTPS origins allowed as OIDC redirect and post-logout redirect URIs."
  type        = list(string)
  default     = []
}

locals {
  oidc_apps_enabled  = var.enable_oidc_apps && var.oidc_identity_domain_ocid != "" && local.public_ingress_enabled
  frontend_callbacks = local.frontend_hosting ? [local.frontend_entry] : []
  ecommerce_api_scopes = [
    "customers.read",
    "customers.write",
    "products.read",
    "products.write",
    "bills.read",
    "bills.write",
  ]
  oidc_scope_fqs  = [for scope in local.ecommerce_api_scopes : "${trimsuffix(var.oidc_api_audience, "/")}/${scope}"]
  oidc_public_url = local.public_ingress_enabled ? "https://${oci_core_public_ip.public_ingress[0].ip_address}" : ""
}

data "oci_identity_domain" "ecommerce_oidc" {
  count     = local.oidc_apps_enabled ? 1 : 0
  domain_id = var.oidc_identity_domain_ocid
}

resource "oci_identity_domains_setting" "ecommerce_oidc" {
  count = local.oidc_apps_enabled ? 1 : 0

  idcs_endpoint = data.oci_identity_domain.ecommerce_oidc[0].url
  setting_id    = "Settings"
  schemas       = ["urn:ietf:params:scim:schemas:oracle:idcs:Settings"]

  # Spring resource servers must fetch the domain's public signing keys to
  # validate access-token signatures. Preserve the existing CSR setting.
  csr_access                 = "none"
  signing_cert_public_access = true

  # The provider importer records the singleton ID but does not populate the
  # read-only setting_id field from the imported Settings resource.
  lifecycle {
    ignore_changes = [setting_id]
  }
}

data "oci_identity_domains_apps" "existing" {
  count         = local.oidc_apps_enabled ? 1 : 0
  idcs_endpoint = data.oci_identity_domain.ecommerce_oidc[0].url
  app_count     = 1000
  attributes    = "name,displayName,isOPCService,infrastructure,isOAuthClient,isOAuthResource"
}

resource "oci_identity_domains_app" "ecommerce_api" {
  count = local.oidc_apps_enabled ? 1 : 0

  idcs_endpoint = data.oci_identity_domain.ecommerce_oidc[0].url
  display_name  = "ecommerce-dev-api"
  name          = "ecommerce_dev_api"
  active        = true
  schemas = [
    "urn:ietf:params:scim:schemas:oracle:idcs:App",
    "urn:ietf:params:scim:schemas:oracle:idcs:extension:OCITags",
  ]
  audience                  = var.oidc_api_audience
  is_oauth_resource         = true
  is_oauth_client           = true
  client_type               = "public"
  allowed_grants            = ["authorization_code"]
  allowed_operations        = ["onBehalfOfUser"]
  redirect_uris             = distinct(concat(local.frontend_callbacks, ["${local.oidc_public_url}/"], [for origin in var.oidc_additional_redirect_origins : "${trimsuffix(origin, "/")}/"]))
  logout_uri                = "${local.oidc_public_url}/"
  post_logout_redirect_uris = distinct(concat(local.frontend_callbacks, [local.oidc_public_url], flatten([for origin in var.oidc_additional_redirect_origins : [trimsuffix(origin, "/"), "${trimsuffix(origin, "/")}/"]])))
  allow_offline             = false

  based_on_template {
    value = "CustomBrowserMobileTemplateId"
  }

  dynamic "scopes" {
    for_each = local.ecommerce_api_scopes
    content {
      value            = scopes.value
      display_name     = scopes.value
      description      = "${scopes.value} access for the ecommerce API"
      requires_consent = false
    }
  }

  dynamic "allowed_scopes" {
    for_each = local.oidc_scope_fqs
    content {
      fqs = allowed_scopes.value
    }
  }
}

output "ecommerce_oidc_configuration" {
  description = "Public OIDC settings for React and the Spring resource servers."
  value = local.oidc_apps_enabled ? {
    authority    = data.oci_identity_domain.ecommerce_oidc[0].url
    issuer       = "https://identity.oraclecloud.com/"
    jwks_uri     = "${data.oci_identity_domain.ecommerce_oidc[0].url}/admin/v1/SigningCert/jwk"
    audience     = var.oidc_api_audience
    client_id    = oci_identity_domains_app.ecommerce_api[0].name
    scope        = join(" ", local.oidc_scope_fqs)
    redirect_uri = local.frontend_hosting ? local.frontend_entry : "${local.oidc_public_url}/"
  } : null
}

output "ecommerce_non_oracle_identity_app_count" {
  description = "Count of non-Oracle apps already present in the configured identity domain."
  value = local.oidc_apps_enabled ? length([
    for app in data.oci_identity_domains_apps.existing[0].apps : app
    if app.is_opc_service != true && app.infrastructure != true
  ]) : null
}

output "ecommerce_oidc_name_collisions" {
  description = "Whether the intended app name already exists in the selected identity domain."
  value = local.oidc_apps_enabled ? {
    api = anytrue([
      for app in data.oci_identity_domains_apps.existing[0].apps : app.name == "ecommerce_dev_api"
    ])
    spa = anytrue([
      for app in data.oci_identity_domains_apps.existing[0].apps : app.name == "ecommerce_dev_spa"
    ])
  } : null
}
