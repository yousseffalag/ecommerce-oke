# OCI continuous deployment

Push to `main` to run the signed GitHub trigger `ecommerce-main-signed`. One build compiles React and builds all three backend images. OCI DevOps publishes the frontend to Object Storage, delivers the images to OCIR and triggers the OKE rolling deployment. A frontend update can appear before the backend rollout finishes.

## Open the app

[React frontend](https://ax4p6vudjidq.objectstorage.af-casablanca-1.oci.customer-oci.com/n/ax4p6vudjidq/b/ecommerce-dev-frontend/o/index.html)

Use the full URL including `index.html`. Sign in directly on this page. The browser calls Customer, Inventory and Billing through `https://51-170-139-140.sslip.io`. Customer no longer serves the app. There is no CDN. The build publishes assets with `Cache-Control: no-store` and uploads the entry point last.

## Moka Coffee Shop

The French dashboard groups payments by Casablanca date. Daily order counts use creation time. Sales, units sold and average basket use paid tickets only. Existing invoices are included. The dashboard uses the paginated `GET /bills/history` endpoint and resolves names from the current products and customers.

In **Caisse**, choose a walk-in (customer ID 0) or an existing customer. **Encaisser** records a payment already received at the counter. **Mettre en attente** leaves the ticket unpaid until staff confirm receipt in **Commandes**. Prices are verified at checkout and captured on each line. The application does not process card transactions.

Inventory initializes twelve café products on startup, skipping existing IDs and names. Prices are starter prices in DH and can be edited in **Produits**. Quantity limits a single ticket, with zero marking an unavailable item. There is no automatic stock deduction. Product photographs are mapped by ID or menu name. See [photo sources](frontend/photos/SOURCES.md).

## Local application accounts

The browser signs in through `POST /api/customers/auth/login`. Only Customer receives the signing key and salted password hashes. All three APIs verify the signature, issuer, audience, expiry and required scopes. Billing forwards the caller's session to Customer and Inventory.

- `admin` can read and write customers, products and bills.
- `viewer` has read access only.
- Tokens stay in browser memory for 30 minutes. Reloading or signing out clears the local session. A previously issued token remains valid until it expires.
- On the provisioning laptop, the Windows account that created the accounts can use `Show-Comptoir-Accounts.cmd` in the parent folder. The passwords are stored in a Windows-encrypted file under `%LOCALAPPDATA%\Comptoir`. Keep them out of Git, build logs and the frontend.

The `commerce` namespace needs Secret `comptoir-login-v1` before rollout. For replacement, generate a fresh RSA key pair (3072 bits), with `private-key` holding base64 PKCS#8 DER and `public-key` holding base64 X.509 SubjectPublicKeyInfo DER. Each of `admin-hash` and `viewer-hash` is hex of a random 16-byte salt followed by a 32-byte PBKDF2-HMAC-SHA256 digest at 600000 iterations. Update credentials securely and restart the affected deployments to pick up new Secret values. Rotating the signing key requires all three services to reload the new keys.

## Terraform configuration

Keep the existing repository URL, Vault metadata and release settings in the private Terraform inputs. Preserve the signed webhook. For this environment the frontend settings include

```hcl
enable_frontend_bucket  = true
frontend_bucket_name    = "ecommerce-dev-frontend"
enable_frontend_hosting = true
frontend_api_url        = "https://51-170-139-140.sslip.io"
```

The dedicated bucket allows public reads by object URL and disables anonymous listing. Keep only public assets there. Terraform configures the build's `VITE_API_URL` and the deployment's `WEB_ORIGIN` for CORS. The three services keep their existing database configuration. Legacy OCI Identity resources remain provisioned for rollback.

## Check delivery

Match the GitHub commit to its OCI build and OKE deployment. The HTML release meta tag identifies the frontend commit. A successful Object Storage upload alone does not confirm backend delivery.

The optional manual check is separate from the pipeline.

```powershell
python scripts/verify-release.py https://51-170-139-140.sslip.io --frontend https://ax4p6vudjidq.objectstorage.af-casablanca-1.oci.customer-oci.com/n/ax4p6vudjidq/b/ecommerce-dev-frontend/o/index.html
```

## Registry diagnosis

OCIR denied layer uploads for the build identity and for the dedicated Vault-backed publisher with read, inspect and update access. The same publisher started and cancelled all three empty uploads (HTTP 202 and 204) with REPOSITORY_CREATE added and the CreateContainerRepository operation excluded. The build policy now uses this rule only on the three named repositories. The publisher's temporary grant was restored to its original restricted policy. The managed pipeline continues to use its own identity. The separate publisher account, group, Vault token and test policy were created via the SDK outside Terraform.
