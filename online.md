<!--
RMIT University Vietnam
Course: COSC2767|COSC2805 Systems Deployment and Operations
Semester: 2026B
Assessment: Assignment 2
Author: YOUR TEAM
ID: YOUR STUDENT IDS
Created date: 21/08/2026
Last modified: 21/08/2026
Acknowledgement: RMIT assignment brief and official GitHub, AWS, Jenkins, Docker, Grafana, and YouTube documentation; AI-assisted drafting with OpenAI Codex.
-->

# Online And Remote Actions

No action in this file has been performed automatically. These steps change GitHub, AWS, remote EC2 hosts, email services, DNS, or YouTube and must be performed deliberately by the team. Never paste a real secret into a committed file, screenshot, report, terminal recording, or chat.

## 1. Assigned Private GitHub Repository

1. Accept the invitation to the repository created for the team under `rmit-vietnam-computing-technologies` within seven days.
2. Confirm every registered team member has access.
3. Do not create a public mirror or use a personal public repository.
4. Import this completed local source into the assigned repository.
5. Replace `YOUR TEAM`, `YOUR STUDENT IDS`, and other author placeholders before the relevant files are committed.
6. Use meaningful branches such as `feature/testing`, `feature/aws-iac`, `feature/swarm-deployment`, and `feature/monitoring`.
7. Commit genuine increments with clear messages. Do not manufacture dates, empty commits, or artificial history.
8. Protect `main` if team permissions allow it. Require the Jenkins status and at least one review before merge.
9. Create a GitHub personal access token or deploy key for Jenkins with read-only repository access. Store it only in Jenkins Credentials as `github-readonly`.
10. Populate the final `Github.txt` with the complete assigned private URL.

## 2. AWS Account Preparation

1. Select one region for everything. The files default to `ap-southeast-2`.
2. Set an AWS Budget and billing alarm before provisioning resources.
3. Create or select one EC2 key pair for emergency access. Store the private key outside the repository with mode `0600`.
4. Install and authenticate the AWS CLI only on the operator computer that will run CloudFormation/Ansible.
5. Install the Session Manager plugin so Ansible can reach private instances without public SSH.
6. Use a role or short-lived credentials with permission to deploy CloudFormation and pass IAM roles. Do not create a long-lived root access key.
7. Decide the trusted CIDRs for application and Jenkins access. Do not leave Jenkins open to `0.0.0.0/0`.

## 3. Provision CloudFormation

Validate before creation:

```bash
aws cloudformation validate-template \
  --region ap-southeast-2 \
  --template-body file://infrastructure/cloudformation.yml
```

Create the stack after replacing the example parameter values:

```bash
aws cloudformation deploy \
  --region ap-southeast-2 \
  --stack-name rmit-store \
  --template-file infrastructure/cloudformation.yml \
  --capabilities CAPABILITY_IAM \
  --parameter-overrides \
    ProjectName=rmit-store \
    KeyPairName=REPLACE_KEY_PAIR \
    JenkinsIngressCidr=REPLACE_TRUSTED_IP/32 \
    ApplicationIngressCidr=0.0.0.0/0 \
    AlarmEmail=REPLACE_TEAM_EMAIL \
    DatabaseMultiAz=false \
    ProductionWorkerCount=1
```

After `CREATE_COMPLETE`:

1. Save all stack outputs in the team's private operational notes.
2. Confirm the SNS email subscription from the team inbox. An unconfirmed subscription receives no alarms.
3. Confirm the RDS instance is private and not publicly accessible.
4. Confirm the S3 bucket blocks all public access and has versioning enabled.
5. Confirm ECR image scanning is enabled.
6. Confirm Jenkins port 8080 is reachable only from the trusted CIDR.
7. Capture screenshots for the report without exposing account IDs, secret values, or private data.

The stack creates billable NAT Gateway, EC2, ALB, RDS, EBS, and other resources. Delete them after marking or when no longer required, subject to course instructions. Retained S3/ECR data and RDS snapshots can continue to cost money after stack deletion.

## 4. Configure Ansible Inventory And Hosts

1. Read `JenkinsInstanceId`, `StagingManagerInstanceId`, and `ProductionManagerInstanceId` from CloudFormation outputs.
2. Read the production worker instance ID from the Auto Scaling Group.
3. Replace the instance placeholders in `ansible/inventory/hosts.yml` locally.
4. Point `ansible_ssh_private_key_file` to the key pair outside the repository.
5. Test connectivity:

```bash
ansible -i ansible/inventory/hosts.yml all -m ping
```

6. Apply the idempotent configuration:

```bash
ansible-playbook -i ansible/inventory/hosts.yml ansible/playbooks/site.yml
```

7. Run the same playbook a second time and capture the low/zero `changed` recap as idempotence evidence.
8. Verify Swarm membership on each manager with `docker node ls`.
9. Add the production manager label required by the monitoring stack:

```bash
docker node update --label-add monitoring=true REPLACE_PRODUCTION_MANAGER_NODE
```

These are remote host changes. Run them only after reviewing the playbooks and confirming the inventory points to the team's instances.

## 5. Initialize Jenkins

1. Reach Jenkins through the restricted URL or an SSM port-forwarding session.
2. Read the initial administrator password from `/var/lib/jenkins/secrets/initialAdminPassword` through Session Manager.
3. Create named administrator accounts and disable routine use of the generated admin account.
4. Confirm these plugins are installed: Pipeline, Git, GitHub, Credentials Binding, AWS Credentials, Email Extension, JUnit, SSH Build Agents, and Pipeline Stage View.
5. Configure the Jenkins URL under **Manage Jenkins > System**.
6. Configure SMTP under **Extended E-mail Notification** and send a test message.
7. Add `github-readonly` as a username/token or SSH-key credential with read-only private-repository access.
8. If the Jenkins EC2 instance role is used, leave `AWS_CREDENTIALS_ID` empty. If the institution requires explicit short-lived credentials, store them under a Jenkins credential ID and set that parameter; never put keys in `Jenkinsfile`.
9. Create a multibranch Pipeline job pointing to the assigned private repository and discover the `main` branch.
10. Set the script path to `Jenkinsfile`.

## 6. Register Swarm Managers As Jenkins Agents

The pipeline builds on the Jenkins host but executes each deployment on the correct Swarm manager.

1. In Jenkins, create a permanent agent named `staging-swarm-manager` with that exact label.
2. Create another permanent agent named `production-swarm-manager` with that exact label.
3. Use outbound WebSocket agents so private managers initiate connections to Jenkins and no inbound agent port is opened.
4. Create a dedicated `jenkins-agent` system user on each manager, add only that user to the `docker` group, and give its workspace a controlled directory such as `/opt/jenkins-agent`.
5. Download the agent JAR from the team's Jenkins URL and install each connection as a systemd service. Treat the per-agent secret as a credential and never commit it.
6. Confirm both agents are online and that each has Java, Docker, AWS CLI, Git, and jq.
7. Run `docker info` in an agent job and verify `Swarm: active` and `Is Manager: true` for the correct environment.

If the team chooses SSH agents instead, store the private key in Jenkins Credentials and restrict host keys. Do not open SSH publicly.

## 7. Create Runtime Secrets And Configs

Do this independently on staging and production Swarm managers. The example environment files are placeholders only.

1. Retrieve the Django secret from the CloudFormation `ApplicationSecretArn` using the manager's instance role or an authorized operator.
2. Retrieve staging RDS details from `StagingDatabaseSecretArn` and production details from `DatabaseSecretArn`; never point staging at the production endpoint.
3. URL-encode the database username/password when constructing `DATABASE_URL`.
4. Include the ALB DNS name and health-check private address behavior in `ALLOWED_HOSTS`. At minimum include the environment ALB DNS, manager private IP, localhost, and the production worker private addresses where relevant.
5. Set `USE_S3=True`, the CloudFormation media bucket output, and the selected region.
6. Set HTTPS cookie/HSTS options only after HTTPS and DNS are working; the supplied CloudFormation listener is HTTP for a reproducible classroom baseline.
7. Create a real ignored file from the appropriate template:

```bash
cp deploy/.env.staging.example deploy/.env.staging
chmod 600 deploy/.env.staging
```

8. Fill it without displaying values in a recording.
9. Create versioned Swarm secrets/config/network:

```bash
set -a
. deploy/.env.staging
set +a
scripts/prepare-swarm.sh
unset SECRET_KEY DATABASE_URL
```

10. Repeat with `deploy/.env.production` on the production manager.
11. Remove temporary plaintext files from remote hosts after Swarm secrets/configs are created, or protect them with the team's approved secret-management process.

Rotate secrets by creating `-v2`, changing the Jenkins parameters/manifests to use `-v2`, deploying, and deleting `-v1` only after no service references it.

## 8. Configure The GitHub Webhook

1. Make Jenkins reachable by GitHub using the institution-approved TLS endpoint, reverse proxy, or secure tunnel.
2. In the assigned repository, add a webhook to `https://REPLACE_JENKINS_URL/github-webhook/`.
3. Select `application/json` and push events.
4. Set a random webhook secret and configure the matching Jenkins/GitHub integration credential.
5. Confirm the GitHub delivery returns a successful status.
6. Push a harmless documentation commit on a feature branch and show that Jenkins automatically discovers/builds it.
7. Merge an approved change to `main` and show the full deployment pipeline starts without clicking **Build Now**.

## 9. Configure Jenkins Job Parameters

Use CloudFormation outputs and real environment URLs:

| Parameter | Required value |
|---|---|
| `AGENT_LABEL` | `built-in` or the team's dedicated builder label |
| `STAGING_AGENT_LABEL` | `staging-swarm-manager` |
| `PRODUCTION_AGENT_LABEL` | `production-swarm-manager` |
| `DEPLOY_BRANCH` | `main` |
| `DEPLOY_ENVIRONMENTS` | `true` |
| `DEPLOY_PRODUCTION` | `true` |
| `AUTO_APPROVE_PRODUCTION` | `true` for the required automatic deployment |
| `AWS_REGION` | Stack region |
| `ECR_FRONTEND_REPOSITORY` | CloudFormation frontend repository name |
| `ECR_BACKEND_REPOSITORY` | CloudFormation backend repository name |
| `STAGING_URL` | `StagingLoadBalancerUrl` |
| `PRODUCTION_URL` | `ProductionLoadBalancerUrl` |
| `PRODUCTION_BLUE_URL` | `ProductionBlueValidationUrl` |
| `PRODUCTION_GREEN_URL` | `ProductionGreenValidationUrl` |
| `PRODUCTION_LISTENER_ARN` | `ProductionListenerArn` |
| target group parameters | Matching blue/green output ARNs |
| `PRODUCTION_TARGET_IDS` | Production manager and worker EC2 IDs, comma-separated |
| `EMAIL_RECIPIENTS` | Team distribution list |

The default behavior is automatic production deployment after staging. A manual approval can be demonstrated as an optional governance mode by disabling `AUTO_APPROVE_PRODUCTION`, but that must not be presented as satisfying the automatic core requirement.

## 10. Seed Data

After the first successful migration, run the supplied seed command once in each environment using a temporary backend container. Consult the upstream application section in `README.md` for the exact supported command and optional demo accounts. Do not repeatedly seed production if it creates duplicates.

Verify that the catalogue contains products before the Playwright storefront test. The test expects the home page and shop catalogue to render meaningful seeded content.

## 11. Deploy Monitoring

On the production Swarm manager:

1. Create an ignored `monitoring/.env` from `monitoring/.env.example`.
2. Replace the Grafana admin password, SMTP settings, and alert recipient.
3. Ensure `APP_NETWORK_NAME=rmit-store-production` and the monitoring node label exists.
4. Restrict Grafana, Prometheus, and Alertmanager ports with a security group, VPN, SSM tunnel, or reverse proxy before exposing them. The application CloudFormation security group does not intentionally expose these public ports.
5. Deploy:

```bash
set -a
. monitoring/.env
set +a
docker stack deploy -c monitoring/docker-stack.yml rmit-store-monitoring
```

6. Open Grafana through a secure tunnel and confirm the provisioned RMIT Store dashboard has data.
7. Trigger a safe alert, such as temporarily scaling the candidate backend to zero, and capture both firing and resolved notifications.
8. Restore the desired replica count immediately.

## 12. Optional HTTPS And DNS Hardening

The baseline template uses HTTP so it can be reproduced without owning a domain. For stronger advanced evidence:

1. Create Route 53 records for staging, production, and Jenkins.
2. Request/validate an ACM certificate in the ALB region.
3. Add HTTPS listeners and redirect HTTP to HTTPS.
4. Restrict validation listeners to Jenkins/operator CIDRs.
5. Change runtime `CLIENT_URL`, CORS, and CSRF origins to HTTPS.
6. Enable `SECURE_SSL_REDIRECT`, secure cookies, and a nonzero HSTS duration after testing.
7. Never enable long HSTS while experimenting on a domain that is not fully HTTPS-ready.

## 13. Live Acceptance And Failure Demonstrations

Perform and record these scenarios:

1. Push a valid change and show webhook, CI, staging, tests, automatic production, and exact `/api/version/` commit.
2. Push a change that intentionally fails a unit test. Show skipped image/deployment stages and failure email, then revert with a new commit.
3. Use an invalid staging database configuration in a controlled demonstration. Show `/readyz/` returning 503, production staying unchanged, and alerting; restore immediately.
4. Scale production frontend/backend replicas and show `docker service ps` distributing tasks.
5. Stop one task and show Swarm recreates it while the ALB remains healthy.
6. Deploy the inactive production slot, verify it through the slot listener, switch ALB traffic, and prove the new version.
7. Trigger or execute rollback and prove production reports the previous stable version.
8. Show S3 media remains available while requests reach different backend replicas.
9. Show Grafana and at least one Alertmanager/CloudWatch notification.

Do not intentionally damage the production database. Use staging for destructive failure tests.

## 14. Report, Video, And Submission Sites

1. Replace all report placeholders with real team decisions and evidence.
2. Export the final report to `Document.pdf`; keep the body within 25 pages excluding the allowed sections.
3. Include one decisive screenshot beside every requirement and cross-reference appendix evidence.
4. Record one presentation of no more than 20 minutes. Every team member must present their own work.
5. Upload the video to YouTube as **Unlisted**, not Public or Private.
6. Put only the URL in `Youtube.txt`; do not include the video file in the ZIP.
7. Complete `COSC2767_Condition3_Declaration_[GroupName].pdf`, including truthful AI-use disclosure.
8. Create `COSC2767_A2_[GroupName].zip` and submit it to Canvas.
9. Download the submitted ZIP, extract it on a clean lab computer, and compare it to the final assigned-repository commit.

## 15. Teardown After Assessment

After the team is allowed to remove the environment:

1. Preserve required screenshots, logs, report, and final source first.
2. Scale monitoring and application stacks down or remove them.
3. Empty/delete retained ECR images and S3 objects only if no longer required.
4. Delete the CloudFormation stack.
5. Review retained RDS snapshots, EBS snapshots, S3 buckets, ECR repositories, Route 53 zones, ACM resources, CloudWatch logs, and Elastic IPs.
6. Confirm the AWS Billing console no longer shows unexpected daily charges.
7. Revoke temporary tokens, webhook secrets, Jenkins agent secrets, SMTP credentials, and repository deploy keys that are no longer needed.
