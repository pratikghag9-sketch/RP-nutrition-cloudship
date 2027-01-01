# CloudShip: RP Nutrition on AWS

> Taking a real Flask + PostgreSQL e-commerce app from a simple PaaS deployment to a production-style AWS platform with Infrastructure as Code, CI/CD, secrets management and monitoring.

![Status](https://img.shields.io/badge/status-complete-brightgreen)
![Cloud](https://img.shields.io/badge/cloud-AWS-232F3E)
![IaC](https://img.shields.io/badge/IaC-Terraform-7B42BC)
![CI/CD](https://img.shields.io/badge/CI%2FCD-GitHub%20Actions-2088FF)

## Why I chose this project

RP Nutrition (Flask, SQLAlchemy, PostgreSQL, JWT auth) already ran on Render. This project rebuilds its hosting on AWS, so each cloud service is used for a real reason.

**Goals**
- Provision the infrastructure as code with Terraform
- Deploy the backend automatically on `git push`, with no long-lived AWS keys
- Keep secrets out of code
- Monitor, alert and keep costs under control

## Architecture

```mermaid
flowchart TB
    Dev[Developer] -->|git push| GH[GitHub Actions]
    GH -->|push image| ECR[ECR]
    GH -->|deploy| ECS
    User[Users] -->|HTTPS| CF[CloudFront]
    CF -->|static files| S3[Private S3 bucket]
    CF -->|/api/*| ALB[Application Load Balancer]
    ALB --> ECS[ECS Fargate: Flask + Gunicorn]
    ECR -->|image pull| ECS
    ECS --> RDS[(RDS PostgreSQL: private subnets)]
    SM[Secrets Manager] -.->|injected at start| ECS
    ECS --> LOGS[CloudWatch Logs]
    CW[CloudWatch Alarms] --> SNS[SNS email]
```

## Roadmap

| Phase | Scope | Status |
|---|---|---|
| 0 | Account security, billing guardrails, IAM, CLI | Done |
| 1 | Remote state (S3), VPC module | Done |
| 2 | ECR, Secrets Manager, Docker image | Done |
| 3 | ECS Fargate behind an ALB | Done |
| 4 | RDS PostgreSQL in private subnets | Done |
| 5 | CI/CD with GitHub Actions (OIDC) | Done |
| 6 | S3 + CloudFront with HTTPS | Done (no custom domain) |
| 7 | CloudWatch alarms and SNS alerts | Done (admin least privilege pending) |

## AWS services and why each is used

| Service | Purpose |
|---|---|
| VPC | Public and private subnets across 2 AZs |
| IAM | Roles for ECS and the deploy pipeline |
| S3 | Terraform state and static frontend |
| ECR | Private Docker image registry |
| ECS Fargate | Run the container without managing servers |
| ALB | Load balancing and health checks |
| RDS (PostgreSQL) | Managed database, not publicly accessible |
| Secrets Manager | Database URL and JWT secret |
| CloudFront | CDN and HTTPS |
| CloudWatch and SNS | Logs, alarms and email alerts |

## What was built

### Phase 0: Foundation
- Root MFA, no root access keys, budgets and cost alerts
- IAM group and user with MFA, CLI named profile

### Phase 1: Terraform base
- S3 remote state (versioned, encrypted, private) with state locking
- VPC module: 10.20.0.0/16, 2 public and 2 private subnets, Internet Gateway

### Phase 2: Container and secrets
- ECR with immutable tags, scan on push and a lifecycle policy
- `python:3.12-slim` image, non-root user, Gunicorn, `.dockerignore`
- Secret values set through the CLI, not written in code

### Phase 3: Compute
- ALB in public subnets; tasks accept port 8000 only from the ALB
- Separate execution role and task role, deployment circuit breaker

### Phase 4: Database
- RDS `db.t4g.micro`; port 5432 open only to the ECS tasks
- Master password managed by AWS; tables and 12 products loaded with a one-off ECS task

### Phase 5: CI/CD
Pipeline in the backend repository:

```mermaid
flowchart LR
    A[Syntax check] --> B[Build] --> C[Push to ECR] --> D[Scan gate] --> E[Deploy to ECS]
```

- OIDC role limited to the `main` branch of one repository
- Deployment fails if ECS rolls back

### Phase 6: Frontend
- Private S3 bucket readable only by CloudFront (Origin Access Control)
- `/api/*` forwarded to the ALB without caching

### Phase 7: Monitoring
- Alarms: API 5xx errors, ECS CPU, RDS CPU, RDS free storage
- SNS email alert tested

## Problems I faced and fixed

| Problem | Cause | Fix |
|---|---|---|
| Container kept exiting | Syntax error in `app.py` | Fixed code and added a CI syntax check ([incident report](docs/incident-01-startup-crash.md)) |
| API returned HTTP 500 | Stale database password in the secret | Updated the secret and redeployed |
| Pipeline failed at scan step | Result not ready yet | Added wait and retry |
| Scan gate blocked deploy | 2 critical Perl CVEs with no fix available | Time-limited exception until 2027-01-27 |
| Blank page on CloudFront | `index.html` was truncated in Git | Restored it from history |

## Repository structure

```
RP-nutrition-cloudship/
├── bootstrap/   # remote state bucket
├── modules/     # vpc, ecr, secrets, alb, ecs, rds
├── envs/dev/    # environment, OIDC role, frontend, monitoring
└── docs/        # incident report
```

## Cost control
- No NAT Gateway, single-AZ database, one small Fargate task
- ALB, ECS and RDS are destroyed after each session with targeted `terraform destroy`

## Known limitations
- CloudFront to ALB traffic is HTTP, and the ALB is also reachable directly
- Tasks run in public subnets to avoid NAT cost
- The stored database URL goes stale if RDS rotates the password
- After recreating the database, the secret and seed data are set up manually
- The IAM admin group still has broad access

## Security notes
- No credentials, state files or `.tfvars` files are committed
- Account identifiers are left out of this documentation
