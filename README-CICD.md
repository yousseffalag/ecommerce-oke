# OCI continuous deployment

Push to `main` to run the signed GitHub trigger `ecommerce-main-signed`. One build compiles React and builds all three backend images. OCI DevOps publishes the frontend to Object Storage, delivers the images to OCIR and triggers the OKE rolling deployment. A frontend update can appear before the backend rollout finishes.

## Open the app

[React frontend](https://ax4p6vudjidq.objectstorage.af-casablanca-1.oci.customer-oci.com/n/ax4p6vudjidq/b/ecommerce-dev-frontend/o/index.html)

Use the full URL including `index.html`. Sign-in and sign-out return to that same file. The browser calls Customer, Inventory and Billing through `https://51-170-139-140.sslip.io`. Customer no longer serves the app. There is no CDN. The build publishes assets with `Cache-Control: no-store` and uploads the entry point last.

## Terraform configuration

Keep the existing repository URL, Vault metadata and release settings in the private Terraform inputs. Preserve the signed webhook. For this environment the frontend settings include

```hcl
enable_frontend_bucket  = true
frontend_bucket_name    = "ecommerce-dev-frontend"
enable_frontend_hosting = true
frontend_api_url        = "https://51-170-139-140.sslip.io"
```

The dedicated bucket allows public reads by object URL and disables anonymous listing. Keep only public assets there. Terraform configures the OIDC callbacks, the build's `VITE_API_URL` and the deployment's `WEB_ORIGIN` for CORS. The three services keep their existing database and OIDC configuration.

## Check delivery

Match the GitHub commit to its OCI build and OKE deployment. The HTML release meta tag identifies the frontend commit. A successful Object Storage upload alone does not confirm backend delivery.

The optional manual check is separate from the pipeline.

```powershell
python scripts/verify-release.py https://51-170-139-140.sslip.io --frontend https://ax4p6vudjidq.objectstorage.af-casablanca-1.oci.customer-oci.com/n/ax4p6vudjidq/b/ecommerce-dev-frontend/o/index.html
```

## Registry diagnosis

OCIR denied layer uploads for the build identity and for the dedicated Vault-backed publisher with read, inspect and update access. The same publisher started and cancelled all three empty uploads (HTTP 202 and 204) with REPOSITORY_CREATE added and the CreateContainerRepository operation excluded. The build policy now uses this rule only on the three named repositories. The publisher's temporary grant was restored to its original restricted policy. The managed pipeline continues to use its own identity. The separate publisher account, group, Vault token and test policy were created via the SDK outside Terraform.
