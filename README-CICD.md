# OCI continuous deployment handoff

As of December 12, 2026, the CI/CD changes are on the local branch `ci/parallel-release`. Production still uses the manually deployed release. The other checkout is being used for the public HTTPS rollout.

## Completed

- Commit `1abf433` makes the release template deploy Customer, Inventory and Billing using the existing cluster ConfigMaps. Application releases preserve the live web origin, database settings and OIDC configuration.
- The build checks for the frontend OIDC settings before packaging React, even when the optional Object Storage upload is disabled. Terraform formatting and backend-disabled validation passed with the locked OCI provider.
- `scripts/verify-release.py` checks the React entry page, its module scripts, and anonymous access to the three protected read endpoints. Local fixture tests covered a passing release and a failure where an API accepted anonymous requests. The script is available for manual execution and still needs a post-deployment stage.

## Remaining steps in order

1. The active Vault credential is configured. OCI validated the external GitHub connection after the connection and build identities received scoped secret access.
2. Terraform provisioned the build pipeline and its three stages, four artifacts, private OKE environment, deployment pipeline and stage, push trigger and scoped release IAM policy. Both the first and subsequent main builds have user approval.
3. Commit `ed8c515` reached GitHub main. Connect the GitHub push webhook using the OCI trigger URL and signing secret. Keep those values local. For future Terraform operations, retain the GitHub repository URL and secret OCID as inputs. Omitting them can plan deletion of the pipelines. Reconcile the separate HTTPS worktree before a full apply.
4. Public TLS, React and all three anonymous API checks passed at the hostname below. OCI rejected the first build request with HTTP 409 because project logging is disabled. No runner started. A 30-day service log and log group are prepared on the branch. After logging approval, apply the logging plan and retry one release from main. Match the source commit to the three OCIR image tags, running pod digests and successful rollouts. Record elapsed time.
5. Run the command below with the verified public origin. Add it as a post-deployment check and verify the failure/rollback path in a controlled release. Confirm an authenticated browser can load customer, inventory and billing data. The anonymous check does not exercise signed-in flows.

```powershell
python scripts/verify-release.py https://51-170-139-140.sslip.io
```

The hostname above is the candidate from the concurrent rollout. The CI/CD work has made no changes to live ingress, OIDC, GitHub webhooks or production deployments.
