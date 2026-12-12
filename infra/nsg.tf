variable "acme_directory_ipv4" {
  description = "Verified IPv4 of the ACME endpoint. Recheck DNS before renewals."
  type        = string
  default     = ""
  validation {
    condition     = var.acme_directory_ipv4 == "" || can(cidrnetmask("${var.acme_directory_ipv4}/32"))
    error_message = "Supply a single IPv4 address without a prefix."
  }
}

locals {
  nsgs = merge({
    load_balancer    = "ecommerce-dev-nsg-lb-public"
    oke_api          = "ecommerce-dev-nsg-oke-api-private"
    oke_workers      = "ecommerce-dev-nsg-oke-workers"
    oke_pods         = "ecommerce-dev-nsg-oke-pods-vcn-native"
    application_pods = "ecommerce-dev-nsg-application-pods"
    postgresql       = "ecommerce-dev-nsg-postgresql"
    }, var.enable_devops_project ? {
    devops_deployer = "ecommerce-dev-nsg-devops-oke-deployer"
  } : {})

  nsg_rules = merge({
    lb_https_ingress = {
      group       = "load_balancer", direction = "INGRESS", peer_type = "CIDR_BLOCK", peer = "0.0.0.0/0", protocol = "6", port_min = 443, port_max = 443, icmp_type = null, icmp_code = null,
      description = "Public HTTPS listener on the OCI Native Ingress load balancer"
    }
    lb_http_acme_ingress = {
      group       = "load_balancer", direction = "INGRESS", peer_type = "CIDR_BLOCK", peer = "0.0.0.0/0", protocol = "6", port_min = 80, port_max = 80, icmp_type = null, icmp_code = null,
      description = "HTTP-01 ACME certificate validation only; no application HTTP route"
    }
    lb_to_acme_solver_8089 = {
      group       = "load_balancer", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "6", port_min = 8089, port_max = 8089, icmp_type = null, icmp_code = null,
      description = "HTTP-01 certificate challenge traffic to cert-manager solver pods"
    }
    lb_to_application_pods_8082 = {
      group       = "load_balancer", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "application_pods", protocol = "6", port_min = 8082, port_max = 8082, icmp_type = null, icmp_code = null,
      description = "Native Ingress backend and TCP health checks for customer-service pods"
    }
    lb_to_application_pods_8083 = {
      group       = "load_balancer", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "application_pods", protocol = "6", port_min = 8083, port_max = 8083, icmp_type = null, icmp_code = null,
      description = "Native Ingress backend and TCP health checks for inventory-service pods"
    }
    lb_to_application_pods_8084 = {
      group       = "load_balancer", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "application_pods", protocol = "6", port_min = 8084, port_max = 8084, icmp_type = null, icmp_code = null,
      description = "Native Ingress backend and TCP health checks for billing-service pods"
    }
    lb_to_workers_oke = {
      group       = "load_balancer", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "OKE VCN-native networking requirement for load balancer and worker communication"
    }
    lb_from_workers_oke = {
      group       = "load_balancer", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "OKE VCN-native networking requirement for worker and load balancer communication"
    }

    api_from_workers_6443 = {
      group       = "oke_api", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "Worker nodes to private Kubernetes API"
    }
    api_from_workers_12250 = {
      group       = "oke_api", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "6", port_min = 12250, port_max = 12250, icmp_type = null, icmp_code = null,
      description = "Worker nodes to OKE control plane"
    }
    api_from_workers_icmp = {
      group       = "oke_api", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery from worker nodes"
    }
    api_from_pods_6443 = {
      group       = "oke_api", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "VCN-native pods to private Kubernetes API"
    }
    api_from_pods_12250 = {
      group       = "oke_api", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "6", port_min = 12250, port_max = 12250, icmp_type = null, icmp_code = null,
      description = "VCN-native pods to OKE control plane"
    }
    api_from_bastion_6443 = {
      group       = "oke_api", direction = "INGRESS", peer_type = "CIDR_BLOCK", peer = "${oci_bastion_bastion.ecommerce.private_endpoint_ip_address}/32", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "Private kubectl access only from the OCI Bastion private endpoint"
    }
    api_to_workers_10250 = {
      group       = "oke_api", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "6", port_min = 10250, port_max = 10250, icmp_type = null, icmp_code = null,
      description = "Kubernetes API endpoint to worker kubelets"
    }
    api_to_workers_icmp = {
      group       = "oke_api", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery from API endpoint to workers"
    }
    api_to_pods = {
      group       = "oke_api", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "OKE control plane to VCN-native pods"
    }
    api_to_oracle_https = {
      group       = "oke_api", direction = "EGRESS", peer_type = "SERVICE_CIDR_BLOCK", peer = "oracle_services", protocol = "6", port_min = 443, port_max = 443, icmp_type = null, icmp_code = null,
      description = "Kubernetes API endpoint to OKE through the Service Gateway"
    }

    workers_from_workers = {
      group       = "oke_workers", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Required worker-node intercommunication"
    }
    workers_to_workers = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Required worker-node intercommunication"
    }
    workers_from_pods = {
      group       = "oke_workers", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "VCN-native pod to worker communication"
    }
    workers_to_pods = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Worker to VCN-native pod communication"
    }
    workers_from_api_10250 = {
      group       = "oke_workers", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "6", port_min = 10250, port_max = 10250, icmp_type = null, icmp_code = null,
      description = "Kubernetes API endpoint to worker kubelets"
    }
    workers_from_api_icmp = {
      group       = "oke_workers", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery from API endpoint"
    }
    workers_from_lb_oke = {
      group       = "oke_workers", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "load_balancer", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "OKE VCN-native networking requirement for load balancer and worker communication"
    }
    workers_to_lb_oke = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "load_balancer", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "OKE VCN-native networking requirement for worker and load balancer communication"
    }
    workers_to_api_6443 = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "Worker nodes to Kubernetes API"
    }
    workers_to_api_12250 = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "6", port_min = 12250, port_max = 12250, icmp_type = null, icmp_code = null,
      description = "Worker nodes to OKE control plane"
    }
    workers_to_oracle = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "SERVICE_CIDR_BLOCK", peer = "oracle_services", protocol = "6", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Worker nodes to OKE and Oracle services through Service Gateway"
    }
    workers_to_oracle_icmp = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "SERVICE_CIDR_BLOCK", peer = "oracle_services", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery to Oracle Services Network"
    }
    workers_from_icmp = {
      group       = "oke_workers", direction = "INGRESS", peer_type = "CIDR_BLOCK", peer = "0.0.0.0/0", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery to worker nodes"
    }
    workers_to_icmp = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "CIDR_BLOCK", peer = "0.0.0.0/0", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery from worker nodes"
    }
    workers_to_internet_https = {
      group       = "oke_workers", direction = "EGRESS", peer_type = "CIDR_BLOCK", peer = "0.0.0.0/0", protocol = "6", port_min = 443, port_max = 443, icmp_type = null, icmp_code = null,
      description = "Optional HTTPS node egress through NAT for external image registries"
    }

    pods_from_api = {
      group       = "oke_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Kubernetes API endpoint to VCN-native pods"
    }
    pods_from_workers = {
      group       = "oke_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Worker nodes to VCN-native pods"
    }
    pods_from_load_balancer_acme_8089 = {
      group       = "oke_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "load_balancer", protocol = "6", port_min = 8089, port_max = 8089, icmp_type = null, icmp_code = null,
      description = "HTTP-01 challenge validation from the public LB to cert-manager solver pods"
    }
    pods_from_pods = {
      group       = "oke_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Required pod-to-pod communication"
    }
    pods_to_pods = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_pods", protocol = "all", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "Required pod-to-pod communication"
    }
    pods_to_api_6443 = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "VCN-native pods to Kubernetes API"
    }
    pods_to_api_12250 = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "6", port_min = 12250, port_max = 12250, icmp_type = null, icmp_code = null,
      description = "VCN-native pods to OKE control plane"
    }
    pods_to_workers_kubelet_metrics = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_workers", protocol = "6", port_min = 10250, port_max = 10250, icmp_type = null, icmp_code = null,
      description = "Metrics Server pods to worker kubelet metrics endpoint"
    }
    pods_to_oracle = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "SERVICE_CIDR_BLOCK", peer = "oracle_services", protocol = "6", port_min = null, port_max = null, icmp_type = null, icmp_code = null,
      description = "VCN-native pods to Oracle Services Network through Service Gateway"
    }
    pods_to_oracle_icmp = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "SERVICE_CIDR_BLOCK", peer = "oracle_services", protocol = "1", port_min = null, port_max = null, icmp_type = 3, icmp_code = 4,
      description = "Path MTU discovery to Oracle Services Network"
    }

    application_pods_to_postgresql = {
      group       = "application_pods", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "postgresql", protocol = "6", port_min = 5432, port_max = 5432, icmp_type = null, icmp_code = null,
      description = "Database-authorized application pods to PostgreSQL"
    }
    application_pods_from_load_balancer_8082 = {
      group       = "application_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "load_balancer", protocol = "6", port_min = 8082, port_max = 8082, icmp_type = null, icmp_code = null,
      description = "Native Ingress traffic and backend health checks to customer-service pods"
    }
    application_pods_from_load_balancer_8083 = {
      group       = "application_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "load_balancer", protocol = "6", port_min = 8083, port_max = 8083, icmp_type = null, icmp_code = null,
      description = "Native Ingress traffic and backend health checks to inventory-service pods"
    }
    application_pods_from_load_balancer_8084 = {
      group       = "application_pods", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "load_balancer", protocol = "6", port_min = 8084, port_max = 8084, icmp_type = null, icmp_code = null,
      description = "Native Ingress traffic and backend health checks to billing-service pods"
    }
    postgresql_from_application_pods = {
      group       = "postgresql", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "application_pods", protocol = "6", port_min = 5432, port_max = 5432, icmp_type = null, icmp_code = null,
      description = "PostgreSQL connections from application_pods only"
    }
    }, local.public_ingress_enabled && var.acme_directory_ipv4 != "" ? {
    pods_to_acme_directory = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "CIDR_BLOCK", peer = "${var.acme_directory_ipv4}/32", protocol = "6", port_min = 443, port_max = 443, icmp_type = null, icmp_code = null,
      description = "ACME account registration and certificate renewal over HTTPS"
    }
    pods_to_acme_self_check = {
      group       = "oke_pods", direction = "EGRESS", peer_type = "CIDR_BLOCK", peer = "${oci_core_public_ip.public_ingress[0].ip_address}/32", protocol = "6", port_min = 80, port_max = 80, icmp_type = null, icmp_code = null,
      description = "HTTP-01 self-check on the reserved public load balancer IP"
    }
    } : {}, var.enable_devops_project ? {
    devops_deployer_to_api_6443 = {
      group       = "devops_deployer", direction = "EGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "oke_api", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "Private OCI DevOps deployment runner to the OKE API endpoint"
    }
    api_from_devops_deployer_6443 = {
      group       = "oke_api", direction = "INGRESS", peer_type = "NETWORK_SECURITY_GROUP", peer = "devops_deployer", protocol = "6", port_min = 6443, port_max = 6443, icmp_type = null, icmp_code = null,
      description = "Allow only the OCI DevOps deploy environment NSG to reach private Kubernetes API"
    }
  } : {})
}

resource "oci_core_network_security_group" "ecommerce" {
  for_each = local.nsgs

  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = each.value
}

resource "oci_core_network_security_group_security_rule" "ecommerce" {
  for_each = local.nsg_rules

  network_security_group_id = oci_core_network_security_group.ecommerce[each.value.group].id
  direction                 = each.value.direction
  protocol                  = each.value.protocol
  stateless                 = false
  description               = each.value.description

  source = each.value.direction == "INGRESS" ? (
    each.value.peer_type == "NETWORK_SECURITY_GROUP" ? oci_core_network_security_group.ecommerce[each.value.peer].id :
    each.value.peer_type == "SERVICE_CIDR_BLOCK" ? data.oci_core_services.all_oracle_services.services[0].cidr_block : each.value.peer
  ) : null
  source_type = each.value.direction == "INGRESS" ? each.value.peer_type : null

  destination = each.value.direction == "EGRESS" ? (
    each.value.peer_type == "NETWORK_SECURITY_GROUP" ? oci_core_network_security_group.ecommerce[each.value.peer].id :
    each.value.peer_type == "SERVICE_CIDR_BLOCK" ? data.oci_core_services.all_oracle_services.services[0].cidr_block : each.value.peer
  ) : null
  destination_type = each.value.direction == "EGRESS" ? each.value.peer_type : null

  dynamic "tcp_options" {
    for_each = each.value.protocol == "6" && each.value.port_min != null ? [1] : []
    content {
      destination_port_range {
        min = each.value.port_min
        max = each.value.port_max
      }
    }
  }

  dynamic "icmp_options" {
    for_each = each.value.protocol == "1" && each.value.icmp_type != null ? [1] : []
    content {
      type = each.value.icmp_type
      code = each.value.icmp_code
    }
  }
}
