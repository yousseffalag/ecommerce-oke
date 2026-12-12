variable "bastion_client_cidr" {
  description = "Public IPv4 CIDR allowed to create OCI Bastion sessions."
  type        = string
}

variable "bastion_public_key_path" {
  description = "Path to the SSH public key used for Bastion sessions."
  type        = string
  default     = ""
}

variable "oke_api_private_ip" {
  description = "Private OKE API endpoint IPv4 address targeted through Bastion."
  type        = string
  default     = "10.0.3.9"
}

variable "enable_bastion_session" {
  description = "Opt in to creating a short-lived Bastion session with Terraform."
  type        = bool
  default     = false
}

locals {
  bastion_client_cidr        = var.bastion_client_cidr
  bastion_session_public_key = var.enable_bastion_session ? trimspace(file(pathexpand(var.bastion_public_key_path))) : null
}

resource "oci_core_route_table" "bastion" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-rt-bastion-private"
}

resource "oci_core_security_list" "bastion" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-sl-bastion-private"

  egress_security_rules {
    description      = "OCI Bastion endpoint to the private OKE API only"
    destination      = "10.0.3.9/32"
    destination_type = "CIDR_BLOCK"
    protocol         = "6"
    stateless        = false

    tcp_options {
      min = 6443
      max = 6443
    }
  }
}

resource "oci_core_subnet" "bastion" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.ecommerce.id
  display_name               = "ecommerce-dev-bastion-private"
  cidr_block                 = "10.0.50.0/24"
  dns_label                  = "bastion"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.bastion.id
  security_list_ids          = [oci_core_security_list.bastion.id]
}

resource "oci_bastion_bastion" "ecommerce" {
  bastion_type                 = "STANDARD"
  compartment_id               = var.compartment_ocid
  name                         = "ecommerce-dev-bastion"
  target_subnet_id             = oci_core_subnet.bastion.id
  client_cidr_block_allow_list = [local.bastion_client_cidr]
  max_session_ttl_in_seconds   = 3600
}

resource "oci_bastion_session" "oke_api" {
  count = var.enable_bastion_session ? 1 : 0

  bastion_id             = oci_bastion_bastion.ecommerce.id
  display_name           = "ecommerce-dev-oke-api-kubectl"
  session_ttl_in_seconds = 3600

  key_details {
    public_key_content = local.bastion_session_public_key
  }

  target_resource_details {
    session_type                       = "PORT_FORWARDING"
    target_resource_private_ip_address = var.oke_api_private_ip
    target_resource_port               = 6443
  }
}
