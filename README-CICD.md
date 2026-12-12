# OCI continuous deployment handoff

As of December 12, 2026, the CI/CD changes are on the local branch `ci/parallel-release`. Verify the live release SHA using the checks below. The other checkout is being used for the public HTTPS rollout.

## Completed

- Commit `1abf433` makes the release template deploy Customer, Inventory and Billing using the existing cluster ConfigMaps. Application releases preserve the live web origin, database settings and OIDC configuration.
- The build checks for the frontend OIDC settings before packaging React, even when the optional Object Storage upload is disabled. Terraform formatting and backend-disabled validation passed with the locked OCI provider.
- `scripts/verify-release.py` checks the React entry page, its module scripts, and anonymous access to the three protected read endpoints. Local fixture tests covered a passing release and a failure where an API accepted anonymous requests. The script is available for manual execution and still needs a post-deployment stage.

## Live configuration

The GitHub push webhook is connected to the OCI trigger `ecommerce-main-signed`. The original Terraform trigger has no registered webhook. Preserve the signed trigger when reconciling state. The signed push of `4779dec` received HTTP 202 and launched a build for that commit. OCI logging is enabled with 30-day retention. The first manual attempt hit missing native-image libraries, so the pipeline now uses OpenJDK 21.

The private Terraform inputs include the repository URL and Vault secret OCID. Supply both with every plan to prevent accidental removal of pipeline resources. The CI checkout uses the main checkout's terraform.tfvars plus ignored infra/local-release.tfvars.json. Reconcile HTTPS changes before a full apply.

## Verify delivery

Check the latest build for the main commit, the three registry artifacts, and the matching deployment in OCI DevOps. Verify all three OKE rollouts and sign in to exercise the APIs. Run the public checks below after deployment. Automatic smoke checks and a controlled rollback test remain pending.

```powershell
python scripts/verify-release.py https://51-170-139-140.sslip.io
```

The public hostname previously passed the React and signed-out API checks. Verify the HTML release meta tag against the full GitHub commit SHA after rollout. The private bucket copy can update before OCIR accepts the images, so the bucket alone cannot confirm a deployment.

## Registry diagnosis

OCIR denied layer uploads for the build identity and for the dedicated Vault-backed publisher with read, inspect and update access. The same publisher started and cancelled all three empty uploads (HTTP 202 and 204) with REPOSITORY_CREATE added and the CreateContainerRepository operation excluded. The build policy now uses this rule only on the three named repositories. The publisher's temporary grant was restored to its original restricted policy. The managed pipeline continues to use its own identity. The separate publisher account, group, Vault token and test policy were created via the SDK outside Terraform.
