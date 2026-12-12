# Public access and CI/CD preparation

Status: partially implemented. The Terraform state is remote in a private,
versioned OCI Object Storage bucket. The private React bucket exists and the
current frontend build was uploaded to it. OKE already has the Native Ingress
Controller and cert-manager add-ons, the project ingress IAM policy, a WAF
policy, and a reserved public IPv4. The public Ingress and listener have not
been applied, so no API is currently exposed. The OIDC public PKCE application
is active and anonymous JWKS reads are enabled. The three deployments still
run the previously published images; the local JWT-protected code has not yet
been delivered to OKE. The six desired replicas and three workers remain in
place.

## Application delivery

The public React application continues to use the existing Customer,
Inventory and Billing features. No business endpoints or service behavior
were changed.

The prepared trusted-branch flow is:

1. An OCI DevOps GitHub trigger starts only on `PUSH` to `main`. There is no
   pull-request trigger. External pull requests therefore do not receive OCI
   credentials or run privileged build/deploy stages.
2. The OCI DevOps managed build runs Maven `verify` for the three services,
   `npm ci`, any configured frontend tests, and the React production build.
   There is currently no frontend test script in `frontend/package.json`; the
   pipeline reports that and still builds React.
3. The build creates three local OCI DevOps Docker image artifacts. The
   Deliver Artifacts stage publishes them to the existing OCIR repositories
   with the full source commit hash as the tag. No OCIR auth token is placed
   in the build spec.
4. The optional private Object Storage upload runs only when the bucket name
   is configured. It requires the HTTPS API URL and OIDC authority/client ID
   at build time, so an unconfigured login page cannot be published by
   accident. `index.html` is uploaded with `no-cache`; other assets receive a
   short cache lifetime.
5. A deployment pipeline applies the three Deployment
   objects from `k8s/ci-release-template.yaml` into `commerce`. It retains
   each service's existing ConfigMaps, Vault-synced Secrets, image pull
   secret, `postgres_access` request, pool toleration, readiness checks and
   topology constraints. The HPA remains the owner of replica count, so a
   release does not reset a live scale-out to two replicas.

The OCI OKE deployment stage has automated rollback enabled for a failed
stage. That stage applies Kubernetes manifests; it is not yet a business smoke
test. A separate post-deployment test for all three readiness endpoints and
the private Customer/Inventory/Billing flows must be added and verified before
calling rollback-on-health-failure complete. This avoids claiming that an
HTTP-level check already runs.

OCI build pipelines run on an Oracle-managed OL8 runner and the OCI CLI,
Terraform and OCI SDKs use the build pipeline resource principal. Oracle's
standard runner currently supplies JDK 17; the build spec installs GraalVM
21 before Maven because the services target Java 21. The current build spec
uses `terraform init -backend=false`, `validate`, and `fmt -check`; it
deliberately does not run `plan` against an empty runner state.

## OCI DevOps and Terraform state

The OCI DevOps project, external GitHub connection, and pipelines are not yet
created. The GitHub PAT must exist as a secret in OCI Vault, and the IAM
proposal in
[`infra/ci-cd-iam-policy-proposal.md`](../infra/ci-cd-iam-policy-proposal.md)
must be finalized against the actual pipeline OCIDs before creation.

The existing Terraform state was migrated to the private, versioned OCI
Object Storage backend and refreshed successfully. A current full plan reports
no differences when the supplied PostgreSQL secret OCID and version are
included. The build spec still runs `terraform init -backend=false`, `validate`,
and `fmt -check`; it deliberately does not plan against an empty state. The
future infrastructure flow must use the same remote state with a published
plan and a separate manual approval before `apply`. Terraform apply is not
triggered by an application push.

## Public API and HTTPS

[`k8s/public-ingress-template.yaml`](../k8s/public-ingress-template.yaml)
prepares OCI Native Ingress for the existing API paths:

| Public path | Kubernetes Service | Backend port |
| --- | --- | ---: |
| `/api/customers` | `customer-service-test-228` | 8082 |
| `/api/products` | `inventory-service-test-228` | 8083 |
| `/bills` | `billing-service-test-228` | 8084 |

Native Ingress can route directly to VCN-native pod IPs. The intended public
listener is HTTPS on 443, with the dedicated LB NSG and WAF policy attached to
the IngressClass. The Spring services currently serve HTTP. The template
explicitly terminates TLS at the OCI load balancer and sends HTTP to pod
backends over the private VCN; end-to-end TLS would require configuring TLS
in all three Spring services first.

Without a custom domain, the candidate API URL is the reserved public IPv4 and
the TLS certificate must contain that IP as an IP Subject Alternative Name.
The prepared cert-manager issuer requests a short-lived IP certificate and the
Ingress TLS Secret is imported by Native Ingress into OCI Certificates. This
renewal path still needs a live end-to-end test. The manifest is a template
only; no public route or listener is active. Do not apply it until the new
JWT-enabled service images are deployed and their API denial/authorization
checks pass privately.

The WAF policy returns HTTP 403 for matches on protection capability 942480. Verify association with the load balancer before release.

## React Object Storage and CDN without a custom domain

The React bucket is `NoPublicAccess`, and the current build artifacts were
uploaded privately. There is no public bucket URL or pre-authenticated request
in the React bundle. OCI Object Storage does not itself serve this private
bucket as a CDN. The prepared application build also copies the React assets
into the Customer image so the same HTTPS Ingress can serve the UI at `/` and
the protected APIs on their existing paths.

A no-custom-domain option to evaluate is a Cloudflare Worker on its generated
`workers.dev` hostname, proxying cached static requests to an OCI API Gateway
and a small OCI Function that reads the private Object Storage bucket with a
resource principal. This keeps the bucket private and avoids an OCI signing
key in the CDN. It adds an external provider, an API Gateway/Function origin,
an account-specific worker hostname, provider credentials in Vault and a
cache-purge step. No Cloudflare resources or provider credentials are present
in the repo. This provider and its charges are outside the OCI-only budget
approval. No CDN has been created. For the first public validation, the React
bundle can be served by the Customer image over the same HTTPS load balancer;
the private bucket remains the artifact copy. A CDN requires a separately
approved compatible provider or domain-supported OCI design.

## IAM and trust boundaries

The IAM proposal separates the build and deployment pipeline identities. It
limits the build to the one GitHub PAT secret, three existing OCIR repos and,
when enabled, the single private frontend bucket. The deploy identity is
limited to the DevOps project and existing OKE cluster. It does not grant the
pipeline permission to create or delete worker pools. It is not yet applied.

The current pod image pull secret `commerce/customer-ocir` remains separate
from the build identity and keeps repository read access only. Build
credentials, GitHub PAT, CDN API tokens and Terraform variables must never be
committed or printed in pipeline logs.

## Cost estimate for validation

Reference estimate in USD, before tenancy credits, negotiated rates, traffic,
or Casablanca-specific confirmation. Existing three OKE workers and the
Enhanced cluster are excluded because they are already running.

| New resource/use | Indicative monthly amount | Assumptions |
| --- | ---: | --- |
| OCI DevOps project, trigger and deployment pipeline | `$0` service charge | Oracle lists DevOps pipeline use and deployment to OCI compute as no-additional-charge. |
| Managed CI build runner | about `$0.46` for 20 builds of 30 minutes; `$2.30` at 50 hours per month | The pipeline uses 1 OCPU/8 GB. Conservative E5 reference: `$0.030/OCPU-hour + $0.002/GB-hour`; only runner CPU and memory time are charged. |
| Existing private frontend and state buckets | `$0` while aggregate usage stays within the first 10 GB and 50,000 requests/month | Oracle Africa price list: over 10 GB is `$0.0255/GB-month`; over 50,000 requests is `$0.0034` per additional 10,000. |
| First Flexible Load Balancer at 10 Mbps | `$0` under the first-instance and first-10-Mbps allowance | The Ingress is capped at 10 Mbps. This assumes the tenancy qualifies for Oracle's non-government allowance. |
| First WAF and up to 10 million requests/month | `$0` under the first-instance and first-10-million-requests allowance | Above the allowance, Oracle lists `$0.60` per additional million requests and `$5/month` per additional active WAF instance. |
| OCI Certificates | `$0` | Oracle Africa price list lists the Certificates service as free. |
| Public IPv4 | Already reserved in the current Terraform state | No second public IP is planned. Outbound transfer from Africa is free for the first 10 TB/month. |
| CDN proxy/origin and cache purges | Not estimated | Provider and traffic are unselected; the candidate Worker plus API Gateway/Function path needs a region/usage quote. |
| Short-lived IP certificate rotation | No CA fee assumed | Rotation automation and OCI certificate operations must be tested; no certificate automation resource is currently declared. |

Cost references are Oracle's [global price list](https://www.oracle.com/cloud/price-list/),
[Africa price list](https://www.oracle.com/africa-fr/cloud/price-list/),
[WAF/LB allowance](https://www.oracle.com/security/cloud-security/web-application-firewall/),
and [reserved public IP announcement](https://blogs.oracle.com/cloud-infrastructure/release-announcement-reserved-public-ips-are-now-available-on-oracle-cloud-infrastructure).
At 10 Mbps and one WAF, expected incremental spend is about `$0.46/month` at
10 runner-hours, or `$2.30/month` at a conservative 50 runner-hours, plus any
storage beyond the existing first 10 GB allowance. This excludes the existing
OKE cluster, workers, PostgreSQL, and network. Recheck the tenancy eligibility
in Oracle's Cost Estimator before creating the public LB; the monthly cap is
`$15`.

## Required inputs and readiness gates

1. Create a GitHub classic PAT with the public_repo scope (also grants public write access),
   save it directly as an OCI Vault secret, and provide only the secret OCID
   and active version. OCI's GitHub connection uses the PAT to read the public
   repository; the GitHub push webhook is configured separately.
2. Finalize the IAM statements in
   [`infra/ci-cd-iam-policy-proposal.md`](../infra/ci-cd-iam-policy-proposal.md).
3. Configure the signed GitHub webhook for push events only.
4. The OIDC authority, public client, audience, and API scopes are now
   configured. The reserved-IP redirect must be validated after the HTTPS
   listener is live.
5. Review exact OCI Cost Estimator output and the plan before provisioning
   the load balancer or enabling DevOps runner usage. Do not run `terraform
   apply` as part of a push-triggered application release.

## Verification notes

The application release template omits `.spec.replicas` so existing HPA scale
and the six currently active replicas are not reset by a routine build. The
HPA minimum is already two per service. The template includes three Deployments. Cluster configuration owns the web origin and OIDC settings. The release does not own ConfigMaps, Secrets, Services, HPAs,
PDBs or ingress.

No custom-domain DNS record is prepared because no domain was purchased. The
remaining dependencies are the GitHub PAT in Vault, finalized CI IAM access,
and successful private JWT authorization checks
against newly built images. The certificate issuance/rotation and public
Ingress still need validation. No broad credentials or public bucket access
are used.

## Official references

- [OCI DevOps build specification](https://docs.oracle.com/en-us/iaas/Content/devops/using/build_specs.htm)
- [OCI DevOps build runner runtimes](https://docs.oracle.com/en-us/iaas/Content/devops/using/runtime_details.htm)
- [Install GraalVM/JDK 21 in OCI DevOps](https://docs.oracle.com/en-us/iaas/Content/devops/using/graalvm.htm)
- [OCI DevOps Deliver Artifacts stage](https://docs.oracle.com/en-us/iaas/Content/devops/using/deliverartifact-stage.htm)
- [OCI DevOps OKE deployment and rollback](https://docs.oracle.com/en-us/iaas/Content/devops/using/deploy_oke.htm)
- [OCI Resource Manager and Terraform jobs](https://docs.oracle.com/en-us/iaas/Content/ResourceManager/Concepts/resource-manager-and-terraform.htm)
- [OCI DevOps manual approval stage](https://docs.oracle.com/en-us/iaas/Content/devops/using/approval_stage.htm)
- [OCI DevOps IAM policy examples](https://docs.oracle.com/en-us/iaas/Content/devops/using/devops_iampolicies.htm)
- [OCI Native Ingress resources](https://docs.oracle.com/en-us/iaas/Content/ContEng/Tasks/contengsettingupnativeingresscontroller-createresources.htm)
- [OCI Native Ingress HTTPS, WAF and annotations](https://docs.oracle.com/en-us/iaas/Content/ContEng/Tasks/contengsettingupnativeingresscontroller-configuring.htm)
- [Let's Encrypt IP-address certificates](https://letsencrypt.org/2026/01/15/6day-and-ip-general-availability)
- [OCI DevOps GitHub connection and Vault PAT](https://docs.oracle.com/en-us/iaas/Content/devops/using/create_connection.htm)
