# ESO access to the Customer Vault secrets

Create one OCI IAM policy for OKE Workload Identity. Install the policy at the tenancy policy scope; the statement grants read access only in `ecommerce-dev`, only for this Enhanced cluster's ESO service account, only in the Customer Vault, and only for the four named Customer secrets.

```text
Allow any-user to read secret-bundles in compartment ecommerce-dev where all {
  request.principal.type = 'workload',
  request.principal.namespace = 'external-secrets',
  request.principal.service_account = 'external-secrets',
  request.principal.cluster_id = '__OKE_CLUSTER_OCID__',
  target.vault.id = '__OKE_CLUSTER_OCID__',
  any {
    target.secret.name = 'customer-db-admin-password',
    target.secret.name = 'customer-db-url',
    target.secret.name = 'customer-db-username',
    target.secret.name = 'customer-db-password'
  }
}
```

The grant is `read secret-bundles`; it grants no secret creation, update, deletion, or access to other secrets. The three application secrets are not currently present in `ecommerce-dev`; create them in this Vault before expecting `customer-service-db` to sync. The administrator secret is ACTIVE and its current version is 2.

The matching workload identity is the `external-secrets` ServiceAccount in namespace `external-secrets` on cluster `ecommerce-dev-oke`.

## Separate read-only identity for OKE image pulls

The Customer image repository is private. Do not put the publisher/admin token into Kubernetes. For pulls, create a dedicated IAM group `ecommerce-dev-ocir-pull`, a dedicated user such as `customer-oke-puller`, and add that user to the group. Create this second policy statement in the tenancy policy scope:

```text
Allow group ecommerce-dev-ocir-pull to read repos in compartment ecommerce-dev where target.repo.name = 'ecommerce/customer-service'
```

Generate an auth token for the dedicated pull user and use it only for the `commerce/customer-ocir` image pull Secret. The existing admin user's auth token can be used locally for publishing, but must not be copied into Kubernetes.
