resource "oci_core_vcn" "ecommerce" {
  compartment_id = var.compartment_ocid
  display_name   = "ecommerce-dev-vcn"
  cidr_blocks    = ["10.0.0.0/16"]
  dns_label      = "ecomdev"

  lifecycle {
    precondition {
      condition     = data.oci_identity_compartment.projet.name == "ecommerce-dev"
      error_message = "Le compartiment ciblé doit s’appeler ecommerce-dev; vérifiez compartment_ocid."
    }
  }
}

resource "oci_core_subnet" "load_balancer" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.ecommerce.id
  display_name               = "ecommerce-dev-lb-public"
  cidr_block                 = "10.0.2.0/24"
  dns_label                  = "lbpublic"
  prohibit_public_ip_on_vnic = false
  route_table_id             = oci_core_route_table.load_balancer.id
  security_list_ids          = [oci_core_security_list.project["load_balancer"].id]
}

resource "oci_core_subnet" "oke_api" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.ecommerce.id
  display_name               = "ecommerce-dev-oke-api-private"
  cidr_block                 = "10.0.3.0/28"
  dns_label                  = "okeapi"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.oke_api.id
  security_list_ids          = [oci_core_security_list.project["oke_api"].id]
}

resource "oci_core_subnet" "oke_workers" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.ecommerce.id
  display_name               = "ecommerce-dev-oke-workers-private"
  cidr_block                 = "10.0.10.0/24"
  dns_label                  = "okeworkers"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.oke_workers.id
  security_list_ids          = [oci_core_security_list.project["oke_workers"].id]
}

resource "oci_core_subnet" "oke_pods" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.ecommerce.id
  display_name               = "ecommerce-dev-oke-pods-private"
  cidr_block                 = "10.0.16.0/20"
  dns_label                  = "okepods"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.oke_pods.id
  security_list_ids          = [oci_core_security_list.project["oke_pods"].id]
}

resource "oci_core_subnet" "postgresql" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.ecommerce.id
  display_name               = "ecommerce-dev-postgresql-private"
  cidr_block                 = "10.0.40.0/24"
  dns_label                  = "postgresdb"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.postgresql.id
  security_list_ids          = [oci_core_security_list.project["postgresql"].id]
}
