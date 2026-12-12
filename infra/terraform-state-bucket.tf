variable "enable_terraform_state_bucket" {
  description = "Create the private, versioned Object Storage bucket used by the OCI Terraform backend."
  type        = bool
  default     = false
}

variable "terraform_state_bucket_name" {
  description = "Private Object Storage bucket name for the Terraform state backend."
  type        = string
  default     = "ecommerce-dev-terraform-state"
}

resource "oci_objectstorage_bucket" "terraform_state" {
  count = var.enable_terraform_state_bucket ? 1 : 0

  compartment_id = var.compartment_ocid
  name           = var.terraform_state_bucket_name
  namespace      = data.oci_objectstorage_namespace.current.namespace
  access_type    = "NoPublicAccess"
  storage_tier   = "Standard"
  versioning     = "Enabled"

  freeform_tags = {
    Project   = "ecommerce-dev"
    ManagedBy = "Terraform"
    Purpose   = "terraform-state"
  }
}
