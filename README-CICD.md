# OCI continuous deployment handoff

As of December 12, 2026, the CI/CD changes are on the local branch `ci/parallel-release`. Production still uses the manually deployed release. The other checkout is being used for the public HTTPS rollout.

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

The hostname above is the candidate from the concurrent rollout. The CI/CD work has made no changes to live ingress, OIDC, GitHub webhooks or production deployments.
