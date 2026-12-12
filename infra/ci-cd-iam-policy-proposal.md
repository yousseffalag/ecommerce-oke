# OCI DevOps IAM proposal

Status: proposal only. These statements have not been created or applied.
Replace every placeholder with an OCI OCID after the DevOps project, pipelines,
Vault secret, bucket, and OKE cluster have been verified. Keep the GitHub PAT in
OCI Vault; Terraform receives only its secret OCID.

## Resource-principal groups

Create separate dynamic groups for the two pipeline resource principals. To
avoid matching unrelated pipelines in `ecommerce-dev`, use the exact resource
OCID in each matching rule after Terraform creates the pipeline:

```text
ALL {resource.type = 'devopsbuildpipeline', resource.compartment.id = '<ECOMMERCE_DEV_COMPARTMENT_OCID>', resource.id = '<BUILD_PIPELINE_OCID>'}
ALL {resource.type = 'devopsdeploypipeline', resource.compartment.id = '<ECOMMERCE_DEV_COMPARTMENT_OCID>', resource.id = '<DEPLOY_PIPELINE_OCID>'}
```

If the tenancy's dynamic-group rule editor rejects `resource.id`, stop and use a
dedicated tag-based rule after validating the tag namespace. Do not broaden the
rule to every DevOps resource in the tenancy.

## Build pipeline permissions

The build pipeline needs to read only the GitHub PAT secret, publish images to
the three existing Customer/Inventory/Billing repositories, upload static
files only to the private frontend bucket, and read/trigger only resources in
this DevOps project and pipeline:

```text
Allow dynamic-group ecommerce-devops-build to read secret-family in compartment ecommerce-dev where all {target.vault.id = '<VAULT_OCID>', target.secret.id = '<GITHUB_PAT_SECRET_OCID>'}

Allow dynamic-group ecommerce-devops-build to manage repos in compartment ecommerce-dev where all {target.repo.name = 'ecommerce/customer-service', any {request.permission = 'REPOSITORY_READ', request.permission = 'REPOSITORY_UPDATE'}}
Allow dynamic-group ecommerce-devops-build to manage repos in compartment ecommerce-dev where all {target.repo.name = 'ecommerce/inventory-service', any {request.permission = 'REPOSITORY_READ', request.permission = 'REPOSITORY_UPDATE'}}
Allow dynamic-group ecommerce-devops-build to manage repos in compartment ecommerce-dev where all {target.repo.name = 'ecommerce/billing-service', any {request.permission = 'REPOSITORY_READ', request.permission = 'REPOSITORY_UPDATE'}}

Allow dynamic-group ecommerce-devops-build to manage objects in compartment ecommerce-dev where all {target.bucket.name = '<PRIVATE_FRONTEND_BUCKET_NAME>', any {request.permission = 'OBJECT_CREATE', request.permission = 'OBJECT_OVERWRITE', request.permission = 'OBJECT_INSPECT'}}

Allow dynamic-group ecommerce-devops-build to read devops-connection in compartment ecommerce-dev where all {target.project.id = '<DEVOPS_PROJECT_OCID>'}
Allow dynamic-group ecommerce-devops-build to read devops-deploy-artifact in compartment ecommerce-dev where all {target.project.id = '<DEVOPS_PROJECT_OCID>'}
Allow dynamic-group ecommerce-devops-build to manage devops-build-run in compartment ecommerce-dev where all {target.build-pipeline.id = '<BUILD_PIPELINE_OCID>'}
Allow dynamic-group ecommerce-devops-build to manage devops-deployment in compartment ecommerce-dev where all {target.pipeline.id = '<DEPLOY_PIPELINE_OCID>'}
```

Do not grant `REPOSITORY_CREATE`, delete, or repository-management permissions:
the three repositories already exist. Omit the Object Storage statement when
the optional bucket upload is disabled. The policy must be reviewed with OCI
IAM before it is applied; a denied operation should lead to a narrowly scoped
addition, not `manage all-resources`.

## OKE deployment permissions

The deployment pipeline reads the project artifacts and updates only the
existing cluster. The cluster policy is conditioned on the target cluster OCID:

```text
Allow dynamic-group ecommerce-devops-deploy to read devops-deploy-artifact in compartment ecommerce-dev where all {target.project.id = '<DEVOPS_PROJECT_OCID>'}
Allow dynamic-group ecommerce-devops-deploy to manage clusters in compartment ecommerce-dev where all {target.cluster.id = '<OKE_CLUSTER_OCID>'}
```

Oracle's DevOps examples use `manage cluster` for OKE delivery. The condition
limits that permission to the existing cluster; the deployment pipeline is
not given permission to create or delete node pools. Private endpoint network
channel setup may require additional permissions on the human identity that
creates the DevOps environment. Review those separately and scope them to the
existing API subnet and deployment NSG.

## GitHub and pull-request trust boundary

The repository is public, so OCI's GitHub connection needs only the
`public_repo` scope to read its source. Store the PAT in Vault. Configure the
GitHub webhook separately in the repository settings with the trigger URL and
secret returned by OCI DevOps; this does not require adding webhook-management
scope to the PAT. Configure the OCI trigger for `PUSH` on `main` only. No
pull-request event is configured, and no workflow from an external fork may
receive OCI credentials or invoke the deployment pipeline.

## Human operator permissions

Creating the OCI DevOps project, connection, build/deploy pipelines, Vault
secret, and any IAM policies is a separate human/admin permission set. It is
not granted to either pipeline dynamic group. Terraform `apply` for this
infrastructure remains a manual operation after state migration, a reviewed
plan, and explicit approval.
