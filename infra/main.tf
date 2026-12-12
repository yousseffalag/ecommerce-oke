terraform {
  required_version = ">= 1.12.0"

  # Partial configuration: local and OCI DevOps callers supply backend
  # credentials with `terraform init -backend-config`.
  backend "oci" {}

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
  }
}

provider "oci" {
  auth                = var.oci_auth_type
  region              = "af-casablanca-1"
  config_file_profile = var.oci_auth_type == "APIKey" ? "DEFAULT" : null
}

variable "oci_auth_type" {
  description = "OCI provider authentication mode: APIKey locally or ResourcePrincipal in OCI DevOps."
  type        = string
  default     = "APIKey"

  validation {
    condition     = contains(["APIKey", "ResourcePrincipal"], var.oci_auth_type)
    error_message = "oci_auth_type must be APIKey or ResourcePrincipal."
  }
}

variable "compartment_ocid" {
  description = "OCID du compartiment OCI ecommerce-dev (pas celui de la tenancy)."
  type        = string

  validation {
    condition     = can(regex("^ocid1\\.compartment\\.", var.compartment_ocid))
    error_message = "compartment_ocid doit être l’OCID d’un compartiment OCI, pas l’OCID de la tenancy."
  }
}

data "oci_identity_compartment" "projet" {
  id = var.compartment_ocid
}

output "nom_du_compartiment" {
  description = "Nom du compartiment confirmé par OCI."
  value       = data.oci_identity_compartment.projet.name
}
