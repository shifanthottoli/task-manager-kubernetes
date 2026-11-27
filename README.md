# Task Management System using Docker and Kubernetes

A task management app built with React, Express and MongoDB, deployed on a local Kubernetes cluster with lightweight container images, persistent storage and automated browser/API tests.

**Local deployment: implemented and tested. AWS EKS: infrastructure plan prepared and validated; not deployed.**

![Task manager running locally](docs/images/task-manager.png)

## What this project demonstrates

- Containerizing a web interface, API and database as separate application tiers.
- Building a static React frontend served by Nginx, with a runtime image of about **21 MB** instead of the previous roughly 1.79 GB development image.
- Routing browser API requests through Nginx to an internal Kubernetes Service.
- Keeping MongoDB data on a PersistentVolumeClaim across pod replacement and a tested cluster stop/start.
- Adding database connection retries, database-aware readiness and graceful API shutdown.
- Diagnosing frontend startup failures, host disk exhaustion and Minikube networking problems.
- Verifying task CRUD through HTTP and a real Chrome browser while preserving existing data.

## Architecture

```mermaid
flowchart LR
    Browser["Browser: localhost:3000"] -->|kubectl port-forward| Frontend
    subgraph Minikube["Minikube / namespace: workshop"]
        Frontend["React + Nginx<br/>Service 3000 / container 8080"]
        Frontend -->|/api/tasks| API["Express API<br/>api:8080"]
        API --> MongoDB["MongoDB<br/>mongodb-svc:27017"]
        MongoDB --> PVC["Persistent storage<br/>mongo-data / 1 GiB"]
    end
```

Nginx serves the built React files and forwards `/api/` requests to `http://api:8080`, preserving the request path. The browser uses one origin and needs only one port-forward. MongoDB remains internal to the cluster.

| Layer | Tools |
| --- | --- |
| Interface | React 17, Material UI, Axios |
| Static build and web server | esbuild, Nginx |
| API | Node.js 22 local image, Express, Mongoose |
| Database | MongoDB 7 with persistent storage |
| Local deployment | Docker, Minikube, Kubernetes, kubectl, PowerShell 7 |
| Verification | PowerShell HTTP checks, Playwright 1.62.1, installed Google Chrome |
| Cloud proposal | Terraform, AWS EKS, ECR, EC2, IAM and EBS |

## Run the existing local lab

### Requirements

- Docker Desktop running, plus Minikube, kubectl and PowerShell 7.
- At least **10 GB free on the Windows C: drive** is recommended; the build helper stops below 5 GB.
- The retained `minikube` profile, `workshop` namespace, MongoDB deployment, `mongodb-svc` Service and bound `mongo-data` PVC.

The startup helper is designed for the retained installation used in this project. A new clone does not create that cluster or database automatically. The [local runbook](k8s_local/README.md) explains the prerequisites and preservation behavior.

```powershell
git clone https://github.com/shifanthottoli/task-manager-kubernetes.git
cd task-manager-kubernetes

# Start the retained cluster and wait for readiness.
.\k8s_local\Start-Local.ps1

# Keep this terminal open while using the application.
kubectl --context=minikube -n workshop port-forward service/frontend 3000:3000
```

Open **http://127.0.0.1:3000**. Add a task, mark it complete, reload the page and delete it when finished.

### Rebuild after source changes

```powershell
.\k8s_local\Deploy-Frontend.ps1
```

Despite its retained name, this helper builds and loads both `project2-frontend:static-v2` and `project2-backend:stable-v2`, validates Nginx, applies the local API/frontend resources and waits for rollout. It does not apply or delete MongoDB resources.

### Repeat the checks

Keep the frontend port-forward running. Browser checks also require Node.js 22+ and installed Google Chrome.

```powershell
.\k8s_local\Test-Frontend.ps1
.\k8s_local\Test-ClusterHealth.ps1
.\k8s_local\Test-BackendRecovery.ps1
.\k8s_local\Test-BackendRecovery.ps1 -WithAuth
npm --prefix .\k8s_local ci
npm --prefix .\k8s_local run test:browser
```

Tests create uniquely named disposable tasks and remove only their own tasks. Database recovery checks use isolated temporary Docker containers and in-memory database paths, without mounting user database volumes.

### Stop and resume

```powershell
# Stop the foreground port-forward with Ctrl+C, then:
minikube stop -p minikube

# Next session, after Docker Desktop is ready:
.\k8s_local\Start-Local.ps1
```

The existing cluster and PVC must remain intact. This runbook does not use cluster deletion or Docker volume pruning.

## Health checks and recovery

| Component | Endpoint | Purpose |
| --- | --- | --- |
| Frontend | `/healthz` | Startup, readiness and liveness |
| API | `/ok` | Startup and liveness: the API process is responding |
| API | `/readyz` | Readiness: MongoDB is connected; otherwise return HTTP 503 |

The API retries a failed initial MongoDB connection instead of remaining permanently disconnected. Longer local probe timings allow slow starts without the previously observed false restarts. The frontend Service maps port 3000 to Nginx's container port 8080.

## Verified results

Recorded on **27 November 2026**:

| Check | Recorded outcome |
| --- | --- |
| HTTP and API CRUD | HTML, hashed JS/CSS assets and create/read/update/delete through Nginx passed |
| Real Chrome browser | Add, read, complete, reload persistence and delete passed; no uncaught page errors |
| Database startup recovery | Readiness recovered from 503 to 200 with zero API restarts, with and without MongoDB authentication |
| Retained cluster stop/start | Application and system pods became Ready; browser/API CRUD passed again |
| Kubernetes API-server health | Ten successful authenticated requests, 138-288 ms; no unexpected app restarts during sampling |
| Data preservation | Original task data, PVC identity and bound volume matched the baseline |
| Dynamic storage | A separate test claim's marker survived stop/start; the test claim was retained |

See the [recorded verification files](docs/verification/), [completed-task screenshot](docs/images/completed-task.png) and [17-page project guide](docs/project-guide.pdf). These are dated test results; this repository does not provide continuous monitoring.

## AWS EKS plan

The separate [AWS proposal](aws_next/README.md) was validated with Terraform formatting, validation and a read-only plan: **29 additions, 0 changes and 0 deletions**. It proposes EKS, one `t3.medium` worker, two private ECR repositories, IAM roles, managed addons and encrypted EBS storage in `ap-south-2`.

**No AWS resources were created.** The [`NO-AWS-SPEND`](aws_next/NO-AWS-SPEND) guard keeps both deployment helpers disabled under the free-local decision. The recorded baseline estimate was about **US$111.27 per 730-hour month**, before tax and other charges. EKS is not a free deployment path for this design.

The proposal would use a separate empty cloud database. It does not migrate local MongoDB data. A public website, live EKS CRUD, EBS persistence, CI/CD and a monitoring stack are not claimed as deployed.

## Repository map

```text
app/frontend/        React source, local static Dockerfile and Nginx config
app/backend/         Express API, database retry/readiness and local Dockerfile
k8s_local/           Local manifests, startup/build helpers and automated tests
aws_next/            Validated but unapplied AWS proposal; execution disabled
docs/                Project PDF, screenshots and recorded verification results
terraform/           Original AWS Terraform reference material
k8s_manifests/       Original AWS workload reference material
```

Use `Dockerfile.local` and `k8s_local/` for the current local workflow. The legacy AWS examples are reference material, not a free or current bootstrap guide. The inherited hardcoded demo Secret is omitted from this public snapshot; a [placeholder example](k8s_manifests/mongo/secrets.example.yaml) is provided instead. Machine-specific Terraform plans, account variables, state, kubeconfigs and generated secrets are excluded from Git.

## Scope and next steps

This is a single-node learning project with one replica per component. Useful next phases include a documented fresh-cluster bootstrap, CI/CD, user authentication, HTTPS, monitoring and scheduled backup/restore. Persistent storage alone is not a backup strategy.

## Acknowledgment

The starting application and original AWS examples came from [LondheShubham153/three-tier-eks-iac](https://github.com/LondheShubham153/three-tier-eks-iac). This repository builds on that foundation with the local static-image workflow, startup/network/storage repairs, API resilience, automated verification and project documentation described above.
