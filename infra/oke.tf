variable "oke_worker_image_id" {
  description = "Regional OKE worker image OCID compatible with the selected Kubernetes version."
  type        = string
}

data "oci_identity_availability_domains" "casablanca" {
  compartment_id = var.compartment_ocid
}

data "oci_identity_fault_domains" "casablanca" {
  availability_domain = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
  compartment_id      = var.compartment_ocid
}

data "oci_limits_resource_availability" "e5_cores" {
  compartment_id      = var.compartment_ocid
  service_name        = "compute"
  limit_name          = "standard-e5-core-count"
  availability_domain = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
}

data "oci_limits_resource_availability" "e5_memory" {
  compartment_id      = var.compartment_ocid
  service_name        = "compute"
  limit_name          = "standard-e5-memory-count"
  availability_domain = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
}

data "oci_limits_resource_availability" "enhanced_clusters" {
  compartment_id = var.compartment_ocid
  service_name   = "container-engine"
  limit_name     = "enhanced-cluster-count"
}

locals {
  oke_kubernetes_version = "v1.37.1"
  oke_worker_image_id    = var.oke_worker_image_id
  oke_fault_domains      = [for fd in data.oci_identity_fault_domains.casablanca.fault_domains : fd.name]
}

resource "oci_containerengine_cluster" "ecommerce" {
  compartment_id     = var.compartment_ocid
  kubernetes_version = local.oke_kubernetes_version
  name               = "ecommerce-dev-oke"
  type               = "ENHANCED_CLUSTER"
  vcn_id             = oci_core_vcn.ecommerce.id

  cluster_pod_network_options {
    cni_type = "OCI_VCN_IP_NATIVE"
  }

  endpoint_config {
    is_public_ip_enabled = false
    nsg_ids              = [oci_core_network_security_group.ecommerce["oke_api"].id]
    subnet_id            = oci_core_subnet.oke_api.id
  }
}

resource "oci_containerengine_node_pool" "system" {
  compartment_id     = var.compartment_ocid
  cluster_id         = oci_containerengine_cluster.ecommerce.id
  kubernetes_version = local.oke_kubernetes_version
  name               = "ecommerce-dev-system"
  node_shape         = "VM.Standard.E5.Flex"

  node_shape_config {
    ocpus         = 1
    memory_in_gbs = 8
  }

  node_source_details {
    image_id    = local.oke_worker_image_id
    source_type = "IMAGE"
  }

  node_config_details {
    size    = 1
    nsg_ids = [oci_core_network_security_group.ecommerce["oke_workers"].id]

    placement_configs {
      availability_domain = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
      fault_domains       = [local.oke_fault_domains[0]]
      subnet_id           = oci_core_subnet.oke_workers.id
    }

    node_pool_pod_network_option_details {
      cni_type          = "OCI_VCN_IP_NATIVE"
      max_pods_per_node = 31
      pod_nsg_ids       = [oci_core_network_security_group.ecommerce["oke_pods"].id]
      pod_subnet_ids    = [oci_core_subnet.oke_pods.id]
    }
  }
}

resource "oci_containerengine_node_pool" "applications" {
  compartment_id     = var.compartment_ocid
  cluster_id         = oci_containerengine_cluster.ecommerce.id
  kubernetes_version = local.oke_kubernetes_version
  name               = "ecommerce-dev-applications"
  node_shape         = "VM.Standard.E5.Flex"

  node_shape_config {
    ocpus         = 1
    memory_in_gbs = 8
  }

  node_source_details {
    image_id    = local.oke_worker_image_id
    source_type = "IMAGE"
  }

  node_config_details {
    size    = 2
    nsg_ids = [oci_core_network_security_group.ecommerce["oke_workers"].id]

    placement_configs {
      availability_domain = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
      fault_domains       = [local.oke_fault_domains[1], local.oke_fault_domains[2]]
      subnet_id           = oci_core_subnet.oke_workers.id
    }

    node_pool_pod_network_option_details {
      cni_type = "OCI_VCN_IP_NATIVE"
    }
  }

  secondary_vnics {
    create_vnic_details {
      subnet_id             = oci_core_subnet.oke_pods.id
      assign_public_ip      = false
      ip_count              = 16
      application_resources = ["postgres_access"]
      display_name          = "ecommerce-dev-postgres-app-pods"
      nsg_ids = [
        oci_core_network_security_group.ecommerce["oke_pods"].id,
        oci_core_network_security_group.ecommerce["application_pods"].id,
      ]
    }

    display_name = "ecommerce-dev-postgres-app-pods"
  }
}

output "oke_cluster_configuration" {
  description = "Configuration OKE proposée; les workers ne sont pas créés avant application du plan."
  value = {
    compartment_name            = data.oci_identity_compartment.projet.name
    kubernetes_version          = local.oke_kubernetes_version
    availability_domain         = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
    fault_domains               = local.oke_fault_domains
    cni                         = "OCI_VCN_IP_NATIVE"
    endpoint_private            = true
    node_shape                  = "VM.Standard.E5.Flex"
    ocpus_per_worker            = 1
    memory_gb_per_worker        = 8
    worker_count                = 3
    image_id                    = local.oke_worker_image_id
    app_resource_name           = "postgres_access"
    available_e5_ocpus          = data.oci_limits_resource_availability.e5_cores.available
    available_e5_memory_gb      = data.oci_limits_resource_availability.e5_memory.available
    available_enhanced_clusters = data.oci_limits_resource_availability.enhanced_clusters.available
  }
}
