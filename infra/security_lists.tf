locals {
  project_security_lists = {
    load_balancer = "ecommerce-dev-sl-lb-public"
    oke_api       = "ecommerce-dev-sl-oke-api-private"
    oke_workers   = "ecommerce-dev-sl-oke-workers-private"
    oke_pods      = "ecommerce-dev-sl-oke-pods-private"
    postgresql    = "ecommerce-dev-sl-postgresql-private"
  }
}

resource "oci_core_security_list" "project" {
  for_each = local.project_security_lists

  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.ecommerce.id
  display_name   = each.value

}
