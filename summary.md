<!--
RMIT University Vietnam
Course: COSC2767|COSC2805 Systems Deployment and Operations
Semester: 2026B
Assessment: Assignment 2
Author: YOUR TEAM
ID: YOUR STUDENT IDS
Created date: 21/08/2026
Last modified: 21/08/2026
Acknowledgement: RMIT assignment brief, supplied RMIT Store repository, and official AWS, Docker, Jenkins, Ansible, Prometheus, Grafana, Django, Vue, and Playwright documentation; AI-assisted drafting with OpenAI Codex.
-->

# Assignment 2 Summary

## The Assignment In Plain Language

The team acts as a DevOps consultancy for Tom, the developer of the RMIT Store. The supplied Django, Vue, and PostgreSQL application works, but it originally had no automated tests, container images, pipeline, scalable deployment, shared media storage, monitoring, or dependable rollback process.

The assignment is not primarily about adding store features. It is about making every release safe, visible, repeatable, scalable, and recoverable. A complete submission must prove that one GitHub update can automatically pass through continuous integration, staging deployment, deployment tests, and production deployment. A failed test or unhealthy staging release must stop production and alert the team.

The assessed result has four parts:

1. Working source code and all pipeline/infrastructure artifacts in the assigned private GitHub repository.
2. A professional report named `Document.pdf`, with decisive screenshots and architecture diagrams.
3. One unlisted YouTube presentation and live demonstration of no more than 20 minutes.
4. A correctly organized Canvas ZIP containing the source snapshot, report, links, and AI declaration.

## What Must Be Demonstrated

### Nine Core Requirements

| Requirement | What the marker needs to see | Implementation in this repository |
|---|---|---|
| AWS cloud integration | AWS is used for a credible, scalable deployment | VPC, EC2, ALB, ECR, RDS, S3, IAM, Secrets Manager, SNS, and CloudWatch in `infrastructure/cloudformation.yml` |
| Containerized services | Frontend and backend run as Docker containers; database choice is justified | Multi-stage Vue/nginx image, Django/Gunicorn image, local Compose, managed PostgreSQL RDS |
| Continuous integration | Every GitHub update starts build and test stages | Multibranch/webhook-compatible `Jenkinsfile` |
| Continuous deployment | Staging is deployed and tested before automatic production deployment | Staging gate followed by production blue-green stages in `Jenkinsfile` |
| Testing framework | Unit, integration, Web UI, smoke, and failure behavior are tested | Django tests, Vitest cart tests, Playwright storefront tests, and `scripts/smoke-check.sh` |
| Automation tool | Build, test, publish, migrate, deploy, report, and notify are automated | Declarative Jenkins pipeline |
| Configuration management | Hosts are configured consistently from code | Ansible playbooks and roles under `ansible/` |
| Automated alerting | Build, test, and deployment failures notify the team | Jenkins Email Extension, Alertmanager email receiver, SNS/CloudWatch alarms |
| Orchestration | Containers can be deployed, updated, scaled, and rolled back | Docker Swarm stacks under `deploy/` and monitoring stack under `monitoring/` |

### Advanced Requirements

| Requirement | Implementation |
|---|---|
| Infrastructure as Code | CloudFormation provisions the AWS architecture from one parameterized template |
| Monitoring and alerting | `/metrics`, Prometheus, Grafana dashboard, Alertmanager rules, CloudWatch, and SNS |
| Advanced deployment | Production blue-green slots use immutable images, inactive-slot verification, ALB traffic switching, and rollback |
| Additional enhancements | S3 shared media, IAM instance roles, generated secrets, ECR scanning/lifecycle, Trivy and npm audit gates, exact build identity checks, versioned Swarm secrets/configs, RDS backup retention, and explicit migration policy |

## Proposed Runtime Architecture

```mermaid
flowchart LR
    U[Users] --> SALB[Staging ALB]
    U --> PALB[Production ALB]
    SALB --> SF[Staging frontend replicas]
    SF --> SB[Staging Django replicas]
    PALB --> BF[Active blue or green frontend replicas]
    BF --> BB[Django backend replicas]
    SB --> SRDS[(Staging PostgreSQL RDS)]
    BB --> PRDS[(Production PostgreSQL RDS)]
    SB --> S3[(Private S3 media bucket)]
    BB --> S3
    BB --> MET[/metrics]
    MET --> PROM[Prometheus]
    PROM --> GRAF[Grafana]
    PROM --> AM[Alertmanager email]
```

The frontend is an nginx container containing a Vite build artifact. It generates `config.js` when the container starts, so the same immutable image can move from staging to production without rebuilding. nginx serves the SPA and proxies API and health requests to Django.

The backend is a non-root Django/Gunicorn container. Schema migration is a separate one-shot release task and does not run in every replica. Static files are collected by the container entrypoint. Separate private staging and production RDS databases prevent staging tests or migrations from changing production data. S3 owns uploaded media, so multiple backend replicas see the same files.

Production has blue and green Swarm stacks on separate published ports. The inactive slot is deployed first, tested through its validation listener, and then selected by changing the main ALB listener. The previous stack remains available for fast traffic rollback.

## Proposed CI/CD Flow

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant GH as GitHub
    participant J as Jenkins
    participant ECR as Amazon ECR
    participant S as Staging Swarm
    participant P as Production Swarm/ALB

    Dev->>GH: Push commit to assigned private repository
    GH->>J: Webhook event
    J->>J: npm ci, Vitest, Vite build
    J->>J: Build frontend and backend images once
    J->>J: Django unit/integration tests with PostgreSQL
    J->>J: npm audit, Django deploy check, Trivy scans
    J->>ECR: Push git-SHA-tagged images
    J->>S: Run migration and deploy staging
    J->>S: Health, readiness, version, and Playwright tests
    alt staging failed
        J->>J: Stop release, rollback staging, email team
    else staging passed
        J->>P: Deploy inactive production slot
        J->>P: Verify candidate health and exact version
        J->>P: Switch ALB listener to candidate
        J->>P: Verify public production URL
        alt production verification failed
            J->>P: Restore previous ALB target
            J->>J: Email team
        end
    end
```

## Why These Decisions Fit The Problem

### Docker Swarm Instead Of Kubernetes

The assignment allows either. Swarm is selected because the application has only two stateless application services and the project lasts about four weeks. It still demonstrates replicas, overlay networks, service discovery, health checks, rolling updates, constraints, secrets, configs, and rollback while requiring fewer control-plane resources and less operational setup than Kubernetes. The report should acknowledge that Kubernetes or ECS would be a stronger choice for a larger production organization.

### RDS Instead Of A Database Container

PostgreSQL is stateful and must survive container replacement. RDS provides managed backups, patching, encrypted storage, private networking, monitoring, and optional Multi-AZ failover. It avoids scheduling a single database container on ephemeral EC2 storage. The cost tradeoff is acceptable for the stronger reliability demonstration, and small defaults limit assignment cost.

### S3 Instead Of Local Media

Local `server/media/` storage breaks as soon as requests are distributed across backend replicas. S3 makes product images shared and durable. The EC2 role supplies AWS credentials, so no long-lived access key is committed or copied to containers.

### Build Once And Promote

Both images are tagged with the exact Git commit and built once. Staging and production consume the same image references. Runtime `config.js` supplies the frontend API URL. This prevents staging from testing a different artifact than production.

### Explicit Migrations

Running migrations in every backend replica creates races. `scripts/run-migrations.sh` starts one temporary container before the new application stack. A blue-green code rollback cannot automatically reverse a schema. Migrations therefore need the expand-and-contract rule: add backward-compatible schema first, deploy compatible code, remove old schema only in a later release. A database snapshot is the disaster-recovery path, not the normal release rollback path.

## Test Strategy

| Test layer | Purpose | Current examples |
|---|---|---|
| Backend unit | Fast validation of isolated business rules | Luhn validation, card brand/CVC rules, expiry boundaries, approved cards, decline codes, sensitive-data handling |
| Frontend unit | Fast validation of browser-side state rules | Cart merging, quantity limits, subtotal/count, preserving cart on failed checkout |
| Backend integration | Proves API, ORM, PostgreSQL, transactions, and authorization work together | Catalogue database query, successful order totals/stock, decline leaves no order/stock change, customer/admin access |
| Web UI | Proves browser, frontend, backend, and database are connected | Storefront renders, navigation reaches catalogue, readiness and exact version are visible |
| Deployment smoke | Cheap release gate immediately after deployment | `/healthz/`, `/readyz/`, `/api/version/`, frontend root |
| Failure tests | Proves unsafe releases are stopped | Unavailable database makes readiness fail; wrong version fails smoke check; test failure prevents later Jenkins stages |

The most important proof is not only that tests pass. The video must also intentionally make one build or environment fail, show that production was not changed, and show the failure notification.

## What Is Already Implemented Locally

- Official Django/Vue application imported under this repository.
- Frontend and backend Dockerfiles plus local PostgreSQL Compose environment.
- Backend unit/integration tests and frontend unit tests.
- Playwright deployment test and exact-version smoke test.
- Prometheus-compatible application metrics endpoint.
- Jenkins pipeline with quality gates, immutable image publication, staging, production, notifications, and rollback traps.
- Docker Swarm application and monitoring manifests.
- CloudFormation AWS architecture.
- Ansible host configuration and Swarm initialization.
- Prometheus, Alertmanager, Grafana provisioning, and dashboard.
- Deployment, migration, blue-green, smoke, ECR, and rollback scripts.
- Placeholder environment files that contain no real credentials.

## What Still Requires The Team

Local files cannot create assessment proof by themselves. The following work must be completed by the registered team:

1. Replace every `YOUR TEAM`, `YOUR STUDENT IDS`, link, email, domain, and AWS placeholder.
2. Review and understand every generated artifact; the team is responsible for correctness and academic integrity.
3. Use only the assigned private RMIT organization repository and build genuine incremental branch/commit history.
4. Provision the team's AWS account, configure hosts, Jenkins, credentials, agents, webhook, and email.
5. Create environment-specific Swarm secrets/configs from AWS values without committing them.
6. Run the full pipeline against live staging and production and resolve environment-specific issues.
7. Capture one decisive screenshot beside each report requirement, plus supporting appendix screenshots.
8. Demonstrate success, intentional failure, blocked production, notification, scaling, blue-green switching, and rollback.
9. Write the team-specific report analysis, reflection, known bugs, guest lecture reflection, and contribution table.
10. Export the report as `Document.pdf`, make the video, populate `Github.txt` and `Youtube.txt`, and include the required AI declaration PDF.
11. Compare the final Canvas source snapshot to the final private-repository commit and test the ZIP on a clean lab computer.

The exact remote actions are in `online.md`. The full operational sequence is in `my_instructions.md`.

## Evidence That Must Be Captured

At minimum, capture readable screenshots of:

- CloudFormation stack resources and successful outputs.
- RDS, S3, ECR, ALB target groups, EC2 instances, IAM roles, CloudWatch alarm, and SNS subscription.
- Ansible recap showing successful configuration.
- Docker Swarm nodes and replicated application services.
- Jenkins webhook-triggered pipeline with all stages green.
- Published JUnit test results and security scan artifacts.
- Staging and production storefronts with different URLs.
- `/api/version/` proving the promoted commit.
- A failing pipeline where production stages are skipped and email is received.
- Grafana application/infrastructure dashboard and one firing/resolved alert.
- Blue-green inactive slot verification, listener cutover, and rollback to the previous version.
- Replica scaling and requests continuing while a task is stopped.

Do not put all evidence only in the appendix. The brief requires one decisive screenshot in the report body next to each requirement.

## Submission Checklist

The final file must be named `COSC2767_A2_[GroupName].zip` and contain:

- Source code identical to the final commit in the assigned private repository.
- `Document.pdf`.
- `Github.txt` with the complete assigned private repository URL.
- `Youtube.txt` with the unlisted presentation URL.
- `COSC2767_Condition3_Declaration_[GroupName].pdf`.

Do not include `node_modules`, `client/dist`, Python virtual environments, `server/staticfiles`, `server/media`, `.env` secrets, or the video file.
