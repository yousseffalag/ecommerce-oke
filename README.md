# Cloud-Native E-Commerce Platform

A development e-commerce platform built from three Spring Boot services and a React single-page application. The repository also contains Terraform and Kubernetes examples for running the services on Oracle Cloud Infrastructure (OCI).

## Architecture

```text
React / Vite
     |
     +-- /api/customers --> Customer Service --> PostgreSQL (customer)
     +-- /api/products  --> Inventory Service --> PostgreSQL (inventory)
     +-- /bills          --> Billing Service --> PostgreSQL (billing)
                                  |
                                  +--> Customer and Inventory APIs

OCI target: OKE Enhanced, private Kubernetes API, VCN-native CNI,
OCI Vault / External Secrets Operator, OCIR, private PostgreSQL,
OCI Native Ingress, WAF, DNS, Object Storage and OCI DevOps.
```

The Java services use Maven and Spring Boot. The frontend uses React, Vite, and npm. The OCI configuration is kept separate from application source: Terraform definitions are under `infra/`, Kubernetes resources are under `k8s/`, SQL bootstrap scripts are under `sql/`, and the OCI DevOps build specification is `build_spec.yaml`.

## Local development

Requirements: Docker Compose, a Java runtime compatible with the Maven project, and Node.js/npm for frontend work.

1. Copy `.env.example` to `.env` and replace the local development placeholders.
2. Start the local stack with `docker compose up --build`.
3. Build and verify the Java modules with `./mvnw -B verify` (Windows: `./mvnw.cmd -B verify`).
4. Build the frontend with `cd frontend`, `npm ci`, then `npm run build`.

Compose credentials are for local development only. Do not reuse them in OCI or any shared environment. Production credentials belong in OCI Vault and Kubernetes should receive them through External Secrets Operator.

## OCI infrastructure

`infra/` contains Terraform source and the provider lock file. Create a local `infra/terraform.tfvars` from `infra/terraform.tfvars.example` and supply the correct compartment, registry namespace, Bastion settings, and Vault secret references. Keep that local file, Terraform state, and saved plans out of Git. Authenticate with an existing OCI CLI profile; do not place OCI private keys or access tokens in this repository.

The example Terraform enables no public ingress, Object Storage bucket, or OCI DevOps project by default. Review IAM policies, costs, generated plans, DNS ownership, TLS certificates, and the public exposure design before enabling those resources. The Native Ingress template is under `k8s/public-ingress-template.yaml` and requires project-specific placeholders to be filled before use.

## CI/CD direction

`build_spec.yaml` is a starting point for Maven verification, React build, and versioned service images. OCI DevOps configuration is optional and disabled by default. A production pipeline should accept trusted pushes to `main`, keep GitHub credentials in OCI Vault, publish immutable commit-tagged images, require approval before infrastructure changes, and never expose deployment credentials to unapproved pull requests.

## Security

- Never commit `.env`, `*.tfvars`, Terraform state or plans, kubeconfigs, private keys, registry credentials, tokens, or generated diagnostic reports.
- Use example files as templates; replace placeholders locally.
- Treat the public repository as readable by anyone. Review staged files and Git history before the first push.
- Keep external contributions unprivileged until reviewed and merged through the protected default branch.

## License

Add the project license and attribution notices before redistributing this repository.
