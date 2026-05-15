# DevOps E2E Project

End-to-end CI/CD pipeline that deploys a Node.js application to AWS EKS using ArgoCD with blue-green deployments via Argo Rollouts.

## Architecture

```
GitHub (push) → GitHub Actions CI → ECR → GitHub Actions CD → Git commit
                                                                   ↓
                                              ArgoCD (watches git) → Argo Rollouts (blue-green) → EKS
```

### Pipeline Flow

1. **Developer pushes** code to `main` branch
2. **CI Pipeline** runs:
   - Lint (ESLint)
   - Unit tests with coverage (Jest)
   - Security scan — `npm audit` + Trivy filesystem scan
   - Docker build
   - Trivy container image scan
   - Push image to Amazon ECR
3. **CD Pipeline** triggers on CI success:
   - Resolves image tag from the triggering commit SHA
   - Verifies image exists in ECR
   - Updates `k8s/overlays/production/kustomization.yaml` with the new tag
   - Commits and pushes the manifest change (`[skip ci]`)
   - ArgoCD detects the git change and syncs to EKS
   - Argo Rollouts performs a **blue-green** deployment
   - Smoke test validates the new version
   - On failure: automatic rollback via Argo Rollouts

## Project Structure

```
.
├── src/                          # Node.js application
│   ├── app.js                    # Express app (routes, middleware)
│   └── server.js                 # HTTP server with graceful shutdown
├── test/                         # Jest test suite
│   └── app.test.js
├── k8s/                          # Kubernetes manifests
│   ├── base/
│   │   ├── namespace.yaml
│   │   ├── rollout.yaml          # Argo Rollout (blue-green strategy)
│   │   ├── services.yaml         # Active + Preview services
│   │   └── kustomization.yaml
│   └── overlays/production/
│       └── kustomization.yaml    # Image tag updated by CD pipeline
├── argocd/                       # ArgoCD configuration
│   ├── project.yaml              # AppProject — scopes access
│   └── application.yaml          # Application — what/where to deploy
├── terraform/                    # AWS infrastructure as code
│   ├── main.tf                   # Provider & backend
│   ├── variables.tf              # Input variables
│   ├── vpc.tf                    # VPC, subnets, NAT, routes
│   ├── eks.tf                    # EKS cluster & managed node group
│   ├── ecr.tf                    # ECR repository
│   └── outputs.tf                # Cluster & registry outputs
├── scripts/                      # Operational scripts
│   ├── setup-cluster.sh          # Provision infra + install ArgoCD
│   ├── teardown.sh               # Destroy everything
│   └── rollback.sh               # Manual rollback trigger
├── .github/workflows/
│   ├── ci.yaml                   # CI: test → scan → build → push
│   └── cd.yaml                   # CD: update manifest → ArgoCD sync
├── Dockerfile                    # Multi-stage, non-root, alpine
└── package.json
```

## Prerequisites

- AWS account (free tier eligible where possible)
- GitHub account (free)
- Local tools: `aws`, `terraform`, `kubectl`, `helm`

## Cost Considerations

This project is designed to minimize AWS costs:

| Resource | Cost Note |
|---|---|
| EKS Control Plane | ~$0.10/hr ($73/mo) — **not** free tier |
| EC2 Nodes | t3.small Spot instances (~$0.006/hr each) |
| NAT Gateway | ~$0.045/hr + data — single gateway to save cost |
| ECR | 500 MB free tier; lifecycle policy keeps only 10 images |
| Data Transfer | Minimal for this workload |

**Important:** EKS is not free-tier eligible. Estimated cost is ~$3-5/day with this minimal setup. **Run `scripts/teardown.sh` when not in use** to avoid charges.

## Quick Start

### 1. Clone and configure

```bash
git clone https://github.com/YOUR_USERNAME/devopsE2Eproject.git
cd devopsE2Eproject
```

Edit `argocd/application.yaml` — set your GitHub repo URL:
```yaml
source:
  repoURL: https://github.com/YOUR_USERNAME/devopsE2Eproject.git
```

### 2. Configure AWS credentials

```bash
aws configure
# Set: AWS Access Key ID, Secret Access Key, Region (us-east-1)
```

### 3. Provision infrastructure

```bash
./scripts/setup-cluster.sh
```

This will:
- Create VPC, subnets, NAT gateway
- Create EKS cluster with Spot node group
- Create ECR repository
- Install Argo Rollouts
- Install ArgoCD
- Register the ArgoCD application

### 4. Add GitHub secrets

Go to your repo → Settings → Secrets and variables → Actions. Add:

| Secret | Value |
|---|---|
| `AWS_ACCESS_KEY_ID` | Your AWS access key |
| `AWS_SECRET_ACCESS_KEY` | Your AWS secret key |
| `AWS_ACCOUNT_ID` | Your 12-digit AWS account ID |

### 5. Push and deploy

```bash
git add -A
git commit -m "Initial commit"
git push origin main
```

The CI pipeline will run automatically. On success, the CD pipeline deploys to EKS.

### 6. Verify deployment

```bash
# Check ArgoCD UI
kubectl port-forward svc/argocd-server -n argocd 8080:443
# Open https://localhost:8080

# Check rollout status
kubectl argo rollouts status devops-e2e-app -n devops-e2e

# Check the application
kubectl port-forward svc/devops-e2e-active -n devops-e2e 3000:80
curl http://localhost:3000/healthz
```

## Blue-Green Deployment Flow

```
                    ┌─────────────┐
   Production ────→ │ Active Svc  │ ──→ Current (green) pods
   Traffic          └─────────────┘

                    ┌─────────────┐
   Validation ────→ │ Preview Svc │ ──→ New (blue) pods
                    └─────────────┘

   After validation (30s auto-promote):
     - Active service switches to new pods
     - Old pods scale down after 30s delay
     - Old ReplicaSet kept for instant rollback
```

## Rollback

### Automatic (built into CD pipeline)
- If smoke test fails after deployment, the CD pipeline automatically aborts the rollout and rolls back.

### Manual
```bash
# Using the provided script
./scripts/rollback.sh

# Or directly with kubectl
kubectl argo rollouts undo devops-e2e-app -n devops-e2e
```

## Teardown

**Run this when you are done to stop AWS charges:**

```bash
./scripts/teardown.sh
```

This destroys all AWS resources (EKS, VPC, ECR, NAT Gateway).
