# OCI continuous deployment handoff

As of December 12, 2026, the CI/CD changes are on the local branch `ci/parallel-release`. Production still uses the manually deployed release. The other checkout is being used for the public HTTPS rollout.

## Completed

- Commit `1abf433` makes the release template deploy Customer, Inventory and Billing using the existing cluster ConfigMaps. Application releases preserve the live web origin, database settings and OIDC configuration.
- The build checks for the frontend OIDC settings before packaging React, even when the optional Object Storage upload is disabled. Terraform formatting and backend-disabled validation passed with the locked OCI provider.
- `scripts/verify-release.py` checks the React entry page, its module scripts, and anonymous access to the three protected read endpoints. Local fixture tests covered a passing release and a failure where an API accepted anonymous requests. The script is available for manual execution and still needs a post-deployment stage.

## Remaining steps in order

1. Store the GitHub credential in OCI Vault as `ecommerce-dev-github-pat`. A metadata lookup found zero active secrets with that name in the project compartment. Supply the secret OCID to Terraform through private configuration.
2. Integrate this branch with the latest HTTPS changes on main. Configure `github_repository_url` and `github_pat_secret_ocid` alongside the existing DevOps project configuration. Review the plan against current remote state and confirm runner charges before enabling builds.
3. Provision the GitHub connection, pipelines, environment and trigger. Finalize the build and deploy identities and their scoped access using `infra/ci-cd-iam-policy-proposal.md`. Configure the signed push webhook for main in GitHub.
4. After the concurrent HTTPS rollout is stable, run one release from main. Match the source commit to the three OCIR image tags, running pod digests and successful rollouts. Record elapsed time.
5. Run the command below with the verified public origin. Add it as a post-deployment check and verify the failure/rollback path in a controlled release. Confirm an authenticated browser can load customer, inventory and billing data. The anonymous check does not exercise signed-in flows.

```powershell
python scripts/verify-release.py https://51-170-139-140.sslip.io
```

The hostname above is the candidate from the concurrent rollout. The CI/CD work has made no changes to live ingress, OIDC, GitHub webhooks or production deployments.
