# AWS EKS deployment proposal

**Status: prepared and validated, not deployed.** The project currently runs locally on Minikube. The `NO-AWS-SPEND` file blocks `Apply-Reviewed.ps1` and `Deploy-App.ps1` before they can create resources, preserving the free-local decision.

## Prepared design

- Region: `ap-south-2` (Hyderabad); reviewed EKS version: `1.37`, standard support.
- One AL2023 `t3.medium` managed worker with an encrypted 20 GiB gp3 root disk.
- A VPC with two public subnets; the worker stays in one availability zone so the single MongoDB EBS volume remains schedulable.
- Private/public Kubernetes API endpoints, with public access restricted to the administrator's reviewed IPv4 `/32`.
- IAM service roles, explicit administrator access, five managed addons and EBS CSI Pod Identity.
- Two private ECR repositories, immutable tags and application images referenced by digest.
- A separate MongoDB StatefulSet with generated cloud-only credentials and an encrypted 1 GiB gp3 volume.
- Cluster deletion protection and database storage-retention settings.
- Application access through a local port-forward. No NAT Gateway, application load balancer, SSH access or public website is included.

The cloud database would start empty. The local database and original Minikube PVC are not migrated or changed. A single worker and a single MongoDB instance are not highly available.

## Validation already performed

On 27 November 2026:

- Terraform 1.17.2 was checksum-verified and AWS provider 6.74.0 was signature-verified; the provider lockfile is included.
- Formatting, validation and an authenticated read-only Terraform plan passed.
- The reviewed plan proposed **29 additions, 0 changes and 0 deletions**.
- Supported cluster/addon versions and the intended region/account were checked read-only.
- The workload YAML passed a server-side schema dry run against Kubernetes 1.37.
- Both execution helpers were verified to stop while `NO-AWS-SPEND` exists.

No `terraform apply`, ECR push or live AWS application rollout was performed. Live AWS networking, EBS provisioning, cloud CRUD and restart persistence remain to be tested after a future approved deployment.

## Cost snapshot

These are dated estimates from 27 November 2026, not a billing cap or Free Tier promise.

| Item | Rate used | Approximate 730-hour month |
| --- | ---: | ---: |
| EKS standard control plane | US$0.10/hour | US$73.00 |
| One Linux t3.medium | US$0.0448/hour | US$32.70 |
| One in-use public IPv4 | US$0.005/hour | US$3.65 |
| 21 GiB gp3 storage | US$0.0912/GB-month | US$1.92 |
| Baseline total | About US$3.66/day | **US$111.27/month** |

Tax, transfer, ECR storage, surplus CPU credits and temporary upgrade capacity are additional. AWS billing would continue when the local PC is off; retained storage would also keep billing.

Sources: [EKS pricing](https://aws.amazon.com/eks/pricing/), [VPC/public IPv4 pricing](https://aws.amazon.com/vpc/pricing/) and the recorded AWS Price List API review. See [cost-estimate.json](cost-estimate.json) and the [project guide](../docs/project-guide.pdf).

## Public files and private review artifacts

- `main.tf`: proposed infrastructure.
- `app.yaml`: proposed cloud workloads.
- `.terraform.lock.hcl`: reviewed provider dependency lock.
- `Apply-Reviewed.ps1`: guarded helper that expects the exact reviewed binary plan, fingerprint, account and administrator IP.
- `Deploy-App.ps1`: guarded build/push/workload helper using a separate cloud kubeconfig.
- `NO-AWS-SPEND`: active free-local execution guard.

The account-specific variables, saved binary/JSON/text plans, fingerprint, permission review, state, kubeconfig and generated credentials are intentionally not committed. The helper cannot use a private plan that is absent from a new clone.

Any future deployment requires a fresh review of identity, IP restriction, current versions, prices and saved-plan contents before paid execution. Keep the guard active under the current free-local decision. No automatic cluster, PVC or volume cleanup is included.

The original `../terraform/` and `../k8s_manifests/` directories remain historical reference material; they are not the configuration validated for this proposal.
