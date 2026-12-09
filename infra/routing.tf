data "oci_core_services" "all_oracle_services" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

resource "oci_core_internet_gateway" "ecommerce" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-internet-gateway"
  enabled        = true
}

resource "oci_core_nat_gateway" "ecommerce" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-nat-gateway"
}

resource "oci_core_service_gateway" "ecommerce" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-service-gateway"

  services {
    service_id = data.oci_core_services.all_oracle_services.services[0].id
  }
}

resource "oci_core_route_table" "load_balancer" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-rt-lb-public"

  route_rules {
    description       = "Internet traffic via the public load balancer subnet"
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.ecommerce.id
  }
}

resource "oci_core_route_table" "oke_api" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-rt-oke-api-private"

  route_rules {
    description       = "Oracle Services Network through the Service Gateway"
    destination       = data.oci_core_services.all_oracle_services.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.ecommerce.id
  }

  route_rules {
    description       = "Required internet egress for the private OKE API endpoint"
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.ecommerce.id
  }
}

resource "oci_core_route_table" "oke_workers" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-rt-oke-workers-private"

  route_rules {
    description       = "Oracle Services Network through the Service Gateway"
    destination       = data.oci_core_services.all_oracle_services.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.ecommerce.id
  }

  route_rules {
    description       = "Internet egress for private OKE worker nodes"
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.ecommerce.id
  }
}

resource "oci_core_route_table" "oke_pods" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-rt-oke-pods-private"

  route_rules {
    description       = "Oracle Services Network through the Service Gateway"
    destination       = data.oci_core_services.all_oracle_services.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.ecommerce.id
  }

  route_rules {
    description       = "Internet egress for VCN-native pods"
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.ecommerce.id
  }
}

resource "oci_core_route_table" "postgresql" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = "ecommerce-dev-rt-postgresql-private"
}
