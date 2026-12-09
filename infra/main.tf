terraform {
  required_version = ">= 1.5.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
  }
}

provider "oci" {
  region              = "af-casablanca-1"
  config_file_profile = "DEFAULT"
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
