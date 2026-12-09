variable "postgres_admin_secret_ocid" {
  description = "OCID du secret OCI Vault utilisé comme mot de passe administrateur PostgreSQL."
  type        = string
  sensitive   = true
}

variable "postgres_admin_secret_version" {
  description = "Version active du secret Vault contenant le mot de passe administrateur PostgreSQL."
  type        = string
  sensitive   = true
}

resource "oci_psql_db_system" "customer" {
  compartment_id              = var.compartment_ocid
  display_name                = "ecommerce-dev-postgresql"
  description                 = "Base PostgreSQL privée de développement pour customer-service"
  db_version                  = "18"
  shape                       = "VM.Standard.E5.Flex"
  instance_count              = 1
  instance_ocpu_count         = 1
  instance_memory_size_in_gbs = 16

  credentials {
    username = "ecommerce_admin"

    password_details {
      password_type  = "VAULT_SECRET"
      secret_id      = var.postgres_admin_secret_ocid
      secret_version = var.postgres_admin_secret_version
    }
  }

  network_details {
    subnet_id = oci_core_subnet.postgresql.id
    nsg_ids   = [oci_core_network_security_group.ecommerce["postgresql"].id]
  }

  storage_details {
    availability_domain   = data.oci_identity_availability_domains.casablanca.availability_domains[0].name
    is_regionally_durable = false
    system_type           = "OCI_OPTIMIZED_STORAGE"
  }

  freeform_tags = {
    project     = "ecommerce-oke"
    environment = "dev"
    service     = "customer-service"
  }

  lifecycle {
    precondition {
      condition     = data.oci_identity_compartment.projet.name == "ecommerce-dev"
      error_message = "La base PostgreSQL ne peut être créée que dans le compartiment ecommerce-dev."
    }
  }
}

output "postgres_customer_endpoint" {
  description = "Adresse IP privée du point d'accès PostgreSQL customer."
  value       = oci_psql_db_system.customer.network_details[0].primary_db_endpoint_private_ip
}

output "postgres_customer_connection_template" {
  description = "Modèle JDBC TLS à enregistrer dans le secret Vault customer-db-url après création."
  value       = "jdbc:postgresql://${oci_psql_db_system.customer.network_details[0].primary_db_endpoint_private_ip}:5432/customer?sslmode=require"
}
