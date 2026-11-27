# Free local three-tier project

The application runs on the existing local Minikube cluster. **No AWS resources
were created.** Paid deployment is disabled by the user's free-only requirement.

## Run

Start Docker Desktop. In PowerShell 7, from the repository root:

```powershell
.\k8s_local\Start-Local.ps1
kubectl --context=minikube -n workshop port-forward service/frontend 3000:3000
```

Open http://127.0.0.1:3000 and keep the port-forward terminal open. The browser
calls `/api/tasks`; Nginx proxies to `api:8080` inside Kubernetes. Only one
port-forward is needed. The Service port is 3000; the frontend container port
is 8080. A localhost-only background port-forward was left running after tests.

`Start-Local.ps1` requires the retained profile to exist. It uses the installed
Minikube CLI to restore host mappings, addons and kubeconfig, sets the existing
Docker node's CPU allowance to four when available, and waits for the existing
application and storage provisioner. It never recreates/deletes the cluster.
Use it instead of starting the Minikube Docker container directly.

To stop the local cluster without deleting data:

```powershell
minikube stop -p minikube
```

## Rebuild after source changes

```powershell
.\k8s_local\Deploy-Frontend.ps1
```

The existing helper name is retained, but it now builds and loads both local
application images: `project2-frontend:static-v2` and
`project2-backend:stable-v2`. It checks disk/API/DNS health, validates Nginx,
applies only local API/frontend deployments and Services, and waits for rollout.
MongoDB deployment and PVC are never applied or deleted by the helper.

Prerequisites are the existing `minikube` profile, `workshop` namespace,
MongoDB deployment, `mongodb-svc` and bound `mongo-data` PVC. This repairs that
installation; it is not an empty-cluster bootstrap. Keep at least 10 GB free on
Windows C:. The build stops below 5 GB. Windows space, not just Linux's virtual
free space, must be sufficient for the Docker VHDX.

## Repeat the checks

Keep the frontend port-forward running:

```powershell
.\k8s_local\Test-Frontend.ps1
.\k8s_local\Test-ClusterHealth.ps1
.\k8s_local\Test-BackendRecovery.ps1
.\k8s_local\Test-BackendRecovery.ps1 -WithAuth
npm --prefix .\k8s_local ci
npm --prefix .\k8s_local run test:browser
```

Browser testing uses Node 22+, installed Google Chrome and pinned Playwright
1.62.1. Tests create uniquely named disposable tasks and remove only those
tasks. Recovery tests use isolated temporary Docker containers, tmpfs database
paths and localhost port 18080; no user/database volume is mounted.

## Changes

- Frontend: esbuild bundles the unchanged React/Material UI/Axios source into
  hashed static assets. Nginx serves a standalone runtime layer, about **21 MB**
  versus about 1.79 GB for the development image. The old dev server tried to
  spawn Windows PowerShell inside Linux and exited with ENOENT.
- API: `app/backend/db.js` now retries failed initial database connections.
  `index.js` supplies `/readyz` (503 until MongoDB is connected), keeps `/ok`
  for liveness, and handles graceful shutdown. `USE_DB_AUTH=false` is parsed
  correctly. The separate Node 22 local image is about **277 MB**.
- Local health checks: frontend startup/readiness/liveness use `/healthz`.
  API startup/liveness use `/ok`; readiness uses database-aware `/readyz`.
  Longer local probe timeouts avoid the observed false restarts under load.
- Recovery: disk exhaustion caused WSL I/O errors and damaged extracted image
  layers. An identified stale frontend-import lease pinned the unused cache.
  Supported synchronous lease cleanup released it; the damaged chain was
  removed after guards confirmed no current image/container used it. No
  snapshot database edits or volume deletion were performed.
- Networking: native `minikube start` restores the internal control-plane
  hostname that kube-proxy needs. A local kube-proxy host alias also remains
  configured for node IP 192.168.49.2. If the node address changes, update that
  alias. TLS verification was never disabled.

The original AWS `terraform/` and `k8s_manifests/` files and both original
Dockerfiles remain unchanged. Backend JavaScript changed as described above;
the original files were backed up in the verification output directory.
The frontend local builder has a separate lockfile; update it when application
runtime dependencies change. Its API URL is a build argument, not a Kubernetes
environment setting that can alter already-built JavaScript.

## Verified on 27 November 2026

- Real headless Chrome UI: render, add, read, complete, reload persistence and
  delete passed, with no uncaught JavaScript errors. Original task data stayed
  unchanged. Screenshots and the browser version were recorded.
- HTTP: HTML, JS/CSS assets and API create/read/update/delete passed.
- API recovery: initial DB failure produced readiness 503 while liveness stayed
  200; it recovered to readiness 200 without a process restart. Both unauthenticated
  and authenticated MongoDB paths passed in isolated tests.
- Full retained-cluster stop/start passed with no manual API restart. UI/CRUD
  passed again afterward. All application and system pods, including the
  storage provisioner, were Ready.
- Ten authenticated API-server health requests passed after restart, taking
  **138–288 ms**, with no unexpected application restarts during sampling.
- Dynamic storage provisioned a separate 16 MiB claim. A writer and a second
  reader pod passed; the marker remained readable after the full node restart.
  Test pods were removed. **The test PVC `storage-check-953f7697` was retained**
  to honor the no-PVC-deletion instruction.
- Original MongoDB data, PVC UID and volume identity matched the saved
  baseline. Full collection validation had also reported one valid record and
  no errors. Original Docker volumes were preserved.

These are recorded test results, not a guarantee against future host disk or
resource exhaustion. No known local blocker remains in the checked flows.
Published verification evidence is in [docs/verification](../docs/verification/).
The original Chrome screenshots are in [docs/images](../docs/images/), and the
complete project guide is [docs/project-guide.pdf](../docs/project-guide.pdf).

## AWS remains disabled

`aws_next/` contains an unapplied review proposal only. The `NO-AWS-SPEND` guard
blocks both cloud execution helpers, and that behavior was tested. No EKS,
EC2, ECR, IAM role or storage resource was created by this work. Do not run the
original AWS Terraform instructions for a free local setup.

Use only the local frontend Service with these images. The old AWS Service's
implicit target port is 3000, while the local Nginx container listens on 8080.
All helpers use an explicit Minikube context so local work does not target AWS.
