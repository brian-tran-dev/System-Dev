<!--
RMIT University Vietnam
Course: COSC2767|COSC2805 Systems Deployment and Operations
Semester: 2026B
Assessment: Assignment 2
Author: YOUR TEAM
ID: YOUR STUDENT IDS
Created date: 21/08/2026
Last modified: 21/08/2026
Acknowledgement: RMIT assignment brief, supplied RMIT Store documentation, and official AWS, Docker, Jenkins, Ansible, Prometheus, Grafana, Django, Vue, and Playwright documentation; AI-assisted drafting with OpenAI Codex.
-->

# Complete Step-By-Step Instructions

This runbook starts from a clean operator computer and ends with a tested submission. Commands are examples and must be reviewed before execution. All GitHub, AWS, remote-host, email, DNS, and YouTube changes are also isolated in `online.md`. No real credential belongs in this repository.

## Phase 0: Understand The Target Result

1. Read `summary.md` before running anything.
2. Read the assignment brief and the upstream application documentation later in `README.md`.
3. Agree as a team on the Project Manager, Technical Lead, task ownership, contribution percentages, AWS region, domains, and cost limit.
4. Decide which member controls the AWS account and which member controls Jenkins credentials.
5. Record team decisions in private project notes and GitHub issues.
6. Treat this repository as a starting implementation that the team must review, understand, run, and prove. Configuration files alone are not assessment evidence.

## Phase 1: Personalize The Repository

1. Search for every placeholder:

```bash
grep -RInE 'YOUR TEAM|YOUR STUDENT IDS|REPLACE_|example\.edu|example\.com' . \
  --exclude-dir=.git --exclude='sysd-assignment2.pdf'
```

2. Replace authors and IDs only with the people who actually contributed to each file.
3. Keep the acknowledgement line and add any other resources the team uses.
4. Replace team/repository/video placeholders in the assignment overview at the top of `README.md`.
5. Do not replace secret placeholders with real secrets in tracked files.
6. Verify `.gitignore` excludes `.env`, `.env.*`, build output, media, virtual environments, and dependencies while allowing `*.example` templates.
7. Confirm no generated directory is tracked:

```bash
git status --short
git ls-files | grep -E '(^|/)(node_modules|dist|\.venv|staticfiles|media)/' && exit 1 || true
```

## Phase 2: Install Local Prerequisites

Install these on the development/operator computer:

- Git.
- Docker Engine 24+ and Docker Compose v2.
- Node.js 18+ and npm.
- Python 3.12+ and `venv`.
- AWS CLI v2.
- Ansible Core.
- Session Manager plugin.
- `jq` and a YAML parser such as `yq`.
- Optional validation tools: `cfn-lint`, `ansible-lint`, and `shellcheck`.

Verify versions:

```bash
git --version
docker --version
docker compose version
node --version
npm --version
python3 --version
aws --version
ansible-playbook --version
jq --version
```

Use the RMIT lab versions if the marking computer has stricter constraints.

## Phase 3: Run The Application Manually First

The assignment specifically asks the team to understand the manual process before automating it.

### Backend

1. Start a local PostgreSQL service. The easiest isolated option is:

```bash
docker run --name rmit-store-postgres \
  -e POSTGRES_DB=rmit_store \
  -e POSTGRES_USER=rmit \
  -e POSTGRES_PASSWORD=rmit \
  -p 5432:5432 -d postgres:17-alpine
```

2. Create a virtual environment and install backend dependencies:

```bash
cd server
python3 -m venv .venv
. .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
```

3. Create a local ignored `.env` from `server/.env.example`.
4. Set development values including:

```dotenv
DJANGO_SETTINGS_MODULE=config.settings.dev
SECRET_KEY=local-development-only
DATABASE_URL=postgres://rmit:rmit@127.0.0.1:5432/rmit_store
ALLOWED_HOSTS=localhost,127.0.0.1
CLIENT_URL=http://localhost:5173
```

5. Apply migrations, collect static files, seed data, and start Django:

```bash
python manage.py migrate
python manage.py collectstatic --noinput
python manage.py seed_demo \
  --admin-email admin@rmit.edu.au \
  --admin-password 'Choose-A-Local-Password!' \
  --demo-users
python manage.py runserver 0.0.0.0:8000
```

6. If the seed command differs in the supplied version, use the exact command documented in the upstream section of `README.md`.
7. Verify `http://localhost:8000/healthz/`, `/readyz/`, `/api/version/`, `/api/docs/`, and `/metrics`.

### Frontend

1. Open a second terminal:

```bash
cd client
npm ci
npm run dev
```

2. Open `http://localhost:5173`.
3. Browse products, register, sign in, add to cart, and test checkout with `4242 4242 4242 4242`.
4. Repeat with decline card `4000 0000 0000 0002` and verify no order/stock change.
5. Record the painful manual steps; each should now map to Jenkins, Docker, Ansible, or a deployment script.

## Phase 4: Run Local Automated Tests

### Frontend Unit Tests

```bash
cd client
npm ci
npm test
npm run build
```

Expected result: the cart-store suite passes and `client/dist/` is generated locally but remains ignored.

### Backend Unit Tests Without PostgreSQL

```bash
cd server
. .venv/bin/activate
DJANGO_SETTINGS_MODULE=config.settings.test \
TEST_DATABASE_URL=postgres://unused:unused@127.0.0.1:5432/unused \
python manage.py test apps.orders.tests.PaymentLogicTests --verbosity 2
```

### Full Backend Integration Tests With PostgreSQL

1. Ensure the test PostgreSQL instance is running.
2. Run:

```bash
cd server
. .venv/bin/activate
DJANGO_SETTINGS_MODULE=config.settings.test \
TEST_DATABASE_URL=postgres://rmit:rmit@127.0.0.1:5432/rmit_store \
python manage.py test --verbosity 2
```

3. The database user must be allowed to create the temporary Django test database.
4. Confirm the suite covers catalogue access, order transaction behavior, decline behavior, authorization, readiness, version, and metrics.

### Static Checks

```bash
python -m compileall -q server
bash -n scripts/*.sh ci/*.sh ci/e2e/*.sh server/docker-entrypoint.sh client/docker-entrypoint.d/*.sh
node --check ci/e2e/playwright.config.cjs
node --check ci/e2e/storefront.spec.cjs
jq empty monitoring/grafana/dashboards/rmit-store-overview.json
git diff --check
```

## Phase 5: Run The Containerized Application Locally

1. Build all containers:

```bash
docker compose build
```

2. Start PostgreSQL first:

```bash
docker compose up -d db
```

3. Run the one-shot migration explicitly:

```bash
docker compose run --rm --entrypoint python server manage.py migrate --noinput
```

4. Optionally seed data:

```bash
docker compose run --rm --entrypoint python server manage.py seed_demo \
  --admin-email admin@rmit.edu.au \
  --admin-password 'Choose-A-Local-Password!' \
  --demo-users
```

5. Start the application:

```bash
docker compose up -d server client
docker compose ps
```

6. Open `http://localhost:8080`.
7. Verify nginx proxies these paths:

```bash
curl --fail http://localhost:8080/healthz/
curl --fail http://localhost:8080/readyz/
curl --fail http://localhost:8080/api/version/
curl --fail http://localhost:8000/metrics
```

8. Confirm runtime configuration:

```bash
curl --fail http://localhost:8080/config.js
```

9. Stop and clean local services when finished:

```bash
docker compose down
```

10. Use `docker compose down -v` only when the local PostgreSQL data may be deleted.

## Phase 6: Review Container Design

1. Confirm `client/Dockerfile` uses a Node build stage and a small nginx runtime stage.
2. Confirm source code and `node_modules` are absent from the frontend runtime image.
3. Confirm `server/Dockerfile` installs dependencies before copying source for build caching.
4. Confirm Django runs as the non-root `django` user.
5. Confirm migrations are not in `server/docker-entrypoint.sh`; only the release task runs migration.
6. Confirm both images expose health checks through the Swarm manifests.
7. Scan locally if Trivy is available:

```bash
trivy image --severity HIGH,CRITICAL rmit-store-client
trivy image --severity HIGH,CRITICAL rmit-store-server
```

## Phase 7: Validate Infrastructure And Configuration Code Offline

Run all available validators before touching AWS:

```bash
cfn-lint infrastructure/cloudformation.yml
ansible-playbook -i ansible/inventory/hosts.yml ansible/playbooks/site.yml --syntax-check
ansible-lint ansible/
shellcheck scripts/*.sh ci/*.sh ci/e2e/*.sh server/docker-entrypoint.sh client/docker-entrypoint.d/*.sh
```

Review `infrastructure/cloudformation.yml` resource by resource:

1. Two public and two private subnets span availability zones.
2. Only ALBs and Jenkins are public-facing.
3. RDS accepts PostgreSQL only from the Swarm security group.
4. Swarm cluster ports are open only between Swarm nodes.
5. S3 is private, encrypted, versioned, and accessed through the EC2 role.
6. ECR repositories scan on push and expire old images.
7. RDS generates its password, encrypts storage, and snapshots on deletion.
8. Jenkins can push images; Swarm nodes can pull images/read required secrets/media.
9. CloudWatch alarms publish to SNS.
10. ALB target groups check `/healthz/` and production exposes separate validation listeners for blue/green candidates.

## Phase 8: Provision And Configure AWS

Perform every step in sections 2 through 7 of `online.md`:

1. Create the CloudFormation stack.
2. Confirm SNS subscription.
3. Fill the Ansible inventory with real instance IDs.
4. Run Ansible twice and capture idempotence evidence.
5. Initialize Jenkins.
6. Register staging and production Swarm managers as Jenkins agents.
7. Create versioned runtime secrets/configs and overlay networks.

Do not continue until all three Jenkins agents are online and both managers report active Swarms.

## Phase 9: Understand The Jenkins Pipeline

The `Jenkinsfile` runs these gates in order:

1. Checkout the exact webhook revision and derive `git-<full SHA>` as the immutable image tag.
2. Stash deployment scripts/manifests for environment-specific agents.
3. Install frontend dependencies deterministically with `npm ci`.
4. Run Vitest and publish JUnit XML.
5. Build the Vue bundle.
6. Build frontend and backend images exactly once.
7. Run payment unit tests in the backend image.
8. Start PostgreSQL and run all backend integration tests.
9. Run npm audit, Django deployment checks, Trivy filesystem scan, and Trivy image scans.
10. Resolve the AWS account from STS and push immutable images to ECR.
11. On the staging manager, run migration, deploy the stack, wait for replicas, run smoke checks, and run Playwright.
12. If staging fails, invoke service rollback, send failure email, and never enter production.
13. On the production manager, identify the inactive blue/green slot, migrate, deploy that slot, and verify the exact commit through its validation listener.
14. Register healthy targets and switch the main ALB listener.
15. Verify the public production URL reports the exact expected build.
16. If production verification fails, restore the previous target and email the team.
17. Publish JUnit/security artifacts and send success/failure email.

The production defaults are `DEPLOY_PRODUCTION=true` and `AUTO_APPROVE_PRODUCTION=true`, satisfying automatic deployment after staging. Keep optional manual approval only as a documented governance mode.

## Phase 10: Configure The Pipeline Online

Follow sections 8 and 9 of `online.md`:

1. Add the GitHub webhook.
2. Configure multibranch discovery.
3. Fill Jenkins parameters from CloudFormation outputs.
4. Configure email recipients.
5. Keep AWS keys out of Jenkins if the instance profile is sufficient.
6. Trigger a feature-branch CI build first with deployment disabled.
7. Fix all test and scan findings rather than bypassing gates.
8. Trigger a `main` release only after staging and production runtime secrets are ready.

## Phase 11: First Staging Deployment Manually

Before relying on Jenkins, the Technical Lead should rehearse the scripts on staging.

1. Authenticate Docker to ECR:

```bash
AWS_ACCOUNT_ID=REPLACE_ACCOUNT_ID \
AWS_REGION=ap-southeast-2 \
scripts/ecr-login.sh
```

2. Export immutable image references and build identity:

```bash
export FRONTEND_IMAGE=REPLACE_ECR_FRONTEND_URI:git-REPLACE_SHA
export BACKEND_IMAGE=REPLACE_ECR_BACKEND_URI:git-REPLACE_SHA
export APP_VERSION=git-REPLACE_SHA
export GIT_COMMIT=REPLACE_FULL_SHA
```

3. Run migration once:

```bash
ENVIRONMENT=staging \
BACKEND_IMAGE="$BACKEND_IMAGE" \
APP_NETWORK_NAME=rmit-store-staging \
BACKEND_CONFIG_NAME=rmit-store-staging-backend-env-v1 \
DJANGO_SECRET_NAME=rmit-store-staging-django-secret-v1 \
DATABASE_URL_SECRET_NAME=rmit-store-staging-database-url-v1 \
scripts/run-migrations.sh
```

4. Deploy and wait:

```bash
ENVIRONMENT=staging \
FRONTEND_IMAGE="$FRONTEND_IMAGE" \
BACKEND_IMAGE="$BACKEND_IMAGE" \
APP_VERSION="$APP_VERSION" \
GIT_COMMIT="$GIT_COMMIT" \
scripts/deploy-stack.sh
```

5. Verify:

```bash
BASE_URL=http://REPLACE_STAGING_ALB \
EXPECTED_VERSION="$APP_VERSION" \
EXPECTED_COMMIT="$GIT_COMMIT" \
scripts/smoke-check.sh
```

6. Inspect `docker stack services rmit-store-staging` and `docker service ps`.
7. Capture evidence and then let Jenkins own future releases.

## Phase 12: Production Blue-Green Procedure

The pipeline performs this automatically, but every team member should understand it.

1. Read the main production listener and determine whether blue or green is active.
2. Choose the other slot as the candidate.
3. Apply only backward-compatible migrations.
4. Deploy candidate services on port 8080 for blue or 8081 for green.
5. Wait until every desired replica is running.
6. Request `/healthz/`, `/readyz/`, and `/api/version/` through the candidate validation listener.
7. Require the exact image `APP_VERSION` and `GIT_COMMIT`.
8. Register candidate nodes with the candidate target group and wait until healthy.
9. Switch the main port-80 listener to the candidate target group.
10. Request the public production URL and confirm the same exact build.
11. Keep the old slot alive until the observation window has passed.
12. Remove the old slot later, not during the risky cutover.

## Phase 13: Rollback Procedure

### Traffic Rollback

Use this when the new slot is unhealthy after ALB cutover:

```bash
export AWS_REGION=ap-southeast-2
export LISTENER_ARN=REPLACE_LISTENER_ARN
export BLUE_TARGET_GROUP_ARN=REPLACE_BLUE_ARN
export GREEN_TARGET_GROUP_ARN=REPLACE_GREEN_ARN
export TARGET_IDS=REPLACE_MANAGER_AND_WORKER_IDS
ROLLBACK_SLOT=blue MODE=traffic scripts/rollback.sh
```

Set `ROLLBACK_SLOT` to the previously stable slot.

### Swarm Service Rollback

Use this when an in-place staging update pauses or fails:

```bash
MODE=services STACK_NAME=rmit-store-staging scripts/rollback.sh
```

### Database Recovery

1. Do not run a reverse migration automatically as part of code rollback.
2. Prefer expand-and-contract migrations that support both releases.
3. For data corruption/disaster, stop writes and restore an RDS snapshot to a new instance.
4. Validate the restored database in staging before changing production connectivity.
5. Document recovery point objective, recovery time, and the rehearsal result in the report.

## Phase 14: Deploy Monitoring

1. Complete section 11 of `online.md`.
2. Verify Prometheus target status for backend, node-exporter, and cAdvisor.
3. Verify Grafana panels for application readiness, dependencies, catalogue/order counts, CPU, memory, filesystem, and containers.
4. Confirm Alertmanager can send email.
5. Confirm CloudWatch/SNS can send infrastructure alarms independently of the application stack.
6. Capture one normal dashboard and one firing/resolved alert.
7. Restrict monitoring ports; use SSM tunnelling for the demonstration if no authenticated reverse proxy is configured.

## Phase 15: Test Scalability And Failure Recovery

Use production-like staging where possible.

1. Scale backend replicas:

```bash
docker service scale rmit-store-staging_server=3
```

2. Scale frontend replicas:

```bash
docker service scale rmit-store-staging_client=3
```

3. Generate safe read traffic with an approved load tool against `/healthz/` and `/api/products/`.
4. Watch Grafana, service task distribution, ALB health, and response failures.
5. Stop one task or drain one worker and show Swarm reschedules it.
6. Upload one product image and repeatedly request it while traffic reaches different backend replicas; S3 should prevent intermittent 404s.
7. Temporarily make the staging database unavailable and prove `/readyz/` returns 503 while `/healthz/` remains 200.
8. Restore the database and prove readiness recovers.
9. Do not run destructive tests against production customer data.

## Phase 16: Demonstrate A Blocked Release

1. Create a clearly named temporary branch.
2. Add an intentional failing assertion to one unit test.
3. Push it to the assigned private repository.
4. Show the webhook-triggered Jenkins build failing in the test stage.
5. Show image publication and both deployment stages did not execute.
6. Show the team failure email.
7. Revert the intentional failure with a normal new commit.
8. Push and show the pipeline recovers.
9. Do not rewrite history to hide the demonstration; explain it in the video/report.

## Phase 17: Capture Report Evidence

Create an evidence register with columns: requirement, screenshot filename, timestamp, environment, commit SHA, what it proves, and report location.

Capture at least:

1. AWS/CloudFormation success and architecture resources.
2. Docker images and Swarm services/replicas.
3. Webhook and automatic Jenkins trigger.
4. Unit/integration/Web UI/JUnit results.
5. Staging pass before production stages.
6. Failure that blocks production and sends email.
7. Ansible successful/idempotent recap.
8. S3 shared media behavior.
9. Prometheus targets, Grafana dashboard, and alerts.
10. Blue-green candidate, cutover, exact version, and rollback.
11. Scaling/rescheduling behavior.

Redact secret values, tokens, emails not belonging in the report, and full AWS account identifiers where appropriate.

## Phase 18: Write `Document.pdf`

Use the exact structure required by the brief:

1. Title page with assignment/course/lecturer/team IDs/date.
2. Table of contents with page numbers.
3. Brief problem statement.
4. Proposed CI/CD solution, tools, technologies, and features.
5. One subsection for each core requirement with configuration, decision, and decisive screenshot.
6. Testing strategy and justification for unit, integration, Web UI, smoke, and failure tests.
7. One subsection for each advanced requirement with evidence.
8. Runtime architecture diagram and CI/CD sequence diagram.
9. Known bugs and unresolved limitations.
10. Self-evaluation covering automation, efficiency, reliability, scalability, repeatability, rollback, and failure recovery.
11. Reflection on the guest lecture and industry practice.
12. Project responsibilities table with agreed percentages.
13. Conclusion and learning reflection.
14. References.
15. Appendices with cross-referenced supporting evidence.

Keep the report body within 25 pages under the brief's exclusion rules. Never claim a feature worked without evidence from the team's live environment.

## Phase 19: Record The Video

Plan a maximum 20-minute recording:

1. Spend about 4-5 minutes on problem, architecture, decisions, and test strategy.
2. Spend about 13-15 minutes on the live demonstration.
3. Show staging and production URLs.
4. Show a commit triggering the pipeline.
5. Show tests, image tag, staging verification, and automatic production.
6. Show an intentional failure blocking production and notification.
7. Show blue-green/rollback and exact build versions.
8. Show monitoring/alerts and a short scaling/recovery scenario.
9. Ensure every member presents their own contribution.
10. Upload as Unlisted and verify the link in a signed-out browser.

## Phase 20: Prepare The Final Submission

1. Replace all remaining non-secret placeholders.
2. Confirm the private repository's final commit is the version being submitted.
3. Create `Github.txt` with the full assigned private URL.
4. Create `Youtube.txt` with the unlisted video URL.
5. Export the final report as `Document.pdf`.
6. Complete `COSC2767_Condition3_Declaration_[GroupName].pdf` truthfully.
7. Remove generated files:

```bash
rm -rf client/node_modules client/dist server/.venv server/staticfiles server/media ci/reports
```

8. Confirm no secret or build output is tracked:

```bash
git status --short
git ls-files | grep -E '(^|/)\.env($|\.)|node_modules|client/dist|server/\.venv|server/staticfiles|server/media'
```

9. Build the ZIP from the final clean source snapshot and required top-level submission files.
10. Name it exactly `COSC2767_A2_[GroupName].zip`.
11. Extract the ZIP into a new directory on a clean/lab computer.
12. Follow the README from the beginning, validate checks, and verify all links/PDFs open.
13. Submit early enough to download and inspect the Canvas copy.

## Phase 21: Cost And Credential Cleanup

After the permitted assessment retention period:

1. Follow section 15 of `online.md`.
2. Delete or stop all billable AWS resources that are no longer needed.
3. Review retained RDS snapshots, buckets, images, log groups, DNS zones, and Elastic IPs.
4. Revoke GitHub deploy credentials, webhook secret, Jenkins agent secrets, SMTP credentials, and temporary AWS credentials.
5. Keep only the evidence/source required by RMIT policy in approved storage.

## Common Problems

| Symptom | Likely cause | Fix |
|---|---|---|
| ALB target is unhealthy with HTTP 400 | ALB/private host is absent from `ALLOWED_HOSTS` | Add ALB DNS/private addresses to a new versioned backend config and redeploy |
| `/healthz/` works but `/readyz/` is 503 | Database or S3 connectivity/configuration failed | Inspect backend logs, security groups, RDS URL, S3 bucket/role, and DNS |
| Product image intermittently 404s | Local media is still in use | Set `USE_S3=True` and verify the instance role/bucket |
| Swarm cannot pull ECR image | ECR login expired or role lacks pull permissions | Run `scripts/ecr-login.sh` on the manager and check IAM |
| Pipeline deploy runs on wrong host | Jenkins agent label mismatch | Verify exact staging/production labels and node assignment |
| Candidate slot is healthy but public version is old | Main listener was not switched or target was not healthy | Inspect listener target ARN and target group health |
| Rollback cannot repair the database | Schema migration was destructive | Restore snapshot if necessary and adopt expand-and-contract migrations |
| Playwright cannot find products | Environment was not seeded or API config is wrong | Seed once and inspect `/api/products/` plus `/config.js` |
| Frontend API calls use wrong origin | Runtime `config.js` was not generated correctly | Inspect `API_BASE_URL` and the served `/config.js` |
| Monitoring has no backend target | Monitoring and app do not share the expected overlay network | Set `APP_NETWORK_NAME` correctly and redeploy monitoring |
| Email does not arrive | SMTP/Jenkins configuration or SNS subscription is incomplete | Send a test email and confirm SNS subscription/spam folder |

## Definition Of Done

The assignment is done only when all of these are true:

- Every core requirement works in the live environment.
- Advanced requirements claimed in the report work and have evidence.
- A real webhook-triggered valid commit reaches staging and automatic production.
- A real failing change stops before production and notifies the team.
- Blue-green cutover and rollback are demonstrated.
- Tests and security gates pass for the submitted commit.
- The report contains team-specific reasoning, evidence, reflection, references, and responsibilities.
- The video is under 20 minutes and every member presents.
- The final ZIP exactly matches the final private-repository source and required submission format.
- No secret, generated build output, or video file is included.
