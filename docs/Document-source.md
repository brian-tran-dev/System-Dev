<!--
RMIT University Vietnam
Course: COSC2767|COSC2805 Systems Deployment and Operations
Semester: 2026B
Assessment: Assignment 2
Author: YOUR TEAM
ID: YOUR STUDENT IDS
Created date: 21/08/2026
Last modified: 21/08/2026
Acknowledgement: RMIT assignment brief, supplied RMIT Store repository, and references listed in this document; AI-assisted drafting with OpenAI Codex.
-->

# Assignment 2: RMIT Store CI/CD Pipeline

> This is a report source/template, not evidence of a live deployment. Replace every bracketed instruction with team-specific analysis and proof, insert page breaks/page numbers, update the table of contents, and export the final reviewed document as `Document.pdf`.

## Title Page

**Course:** COSC2767|COSC2805 Systems Deployment and Operations  
**Lecturer:** [LECTURER NAME]  
**Team:** [GROUP NAME]  
**Members:** [NAME - STUDENT ID]  
**Submission date:** [DATE]

## Table Of Contents

[Generate an automatic table of contents with page numbers after final layout.]

## 1. CI/CD Pipeline Solution Description

### 1.1 Problem Statement

Tom's Django/Vue/PostgreSQL store originally depended on a manual release sequence, had no automated tests, stored media on local disk, and provided no dependable visibility or rollback. These conditions made releases slow, inconsistent, difficult to scale, and risky after database changes. The objective was to automate build, test, deployment, observability, scaling, and recovery while preserving one immutable artifact from staging to production.

### 1.2 Proposed Solution

The proposed platform uses Jenkins for CI/CD, Docker for packaging, Docker Swarm for orchestration, Ansible for EC2 configuration, and CloudFormation for AWS infrastructure. Vue is built in CI and served by nginx. Django runs under Gunicorn. PostgreSQL is moved to RDS, and uploaded media is moved to S3. ECR stores commit-tagged images. Staging is always deployed and tested before an automatic production blue-green release. Prometheus, Grafana, Alertmanager, CloudWatch, and SNS provide operational visibility and notification.

[Insert one concise architecture overview screenshot/diagram and identify the tested commit.]

### 1.3 Tools And Technologies

| Tool/service | Purpose | Reason for selection |
|---|---|---|
| Jenkins | Pipeline and evidence | Visible staged automation, JUnit publishing, email notification, webhook integration |
| Docker | Immutable runtime packaging | Consistency across development, staging, and production |
| Docker Swarm | Orchestration | Required capabilities with lower four-week overhead than Kubernetes |
| Ansible | Host configuration | Idempotent Docker, Jenkins, and Swarm configuration |
| CloudFormation | Infrastructure as Code | Native, reviewable AWS resource lifecycle |
| RDS PostgreSQL | Databases | Separate private staging/production data, managed backup, encryption, patching, optional production Multi-AZ |
| S3 | Product media | Shared durable storage across backend replicas |
| ECR | Image registry | IAM-integrated private image storage and scanning |
| ALB | Health-based traffic routing | Environment entry points and blue-green target switching |
| Vitest/Django/Playwright | Testing | Isolated, database/API, and browser-level confidence |
| Prometheus/Grafana/Alertmanager | Observability | Metrics, dashboard, rules, and email alerts |
| CloudWatch/SNS | AWS observability | Independent infrastructure alarms and email routing |

### 1.4 Pipeline Features

- Webhook-triggered branch builds.
- Deterministic dependencies and JUnit publishing.
- Unit, PostgreSQL integration, Web UI, smoke, and failure gates.
- Trivy, npm audit, and Django deployment checks.
- Build-once commit-tagged images.
- Staging-first automatic production release.
- Exact build verification through `/api/version/`.
- Explicit one-shot migrations.
- Blue-green traffic switching and rollback.
- Jenkins, Alertmanager, and CloudWatch/SNS notifications.

## 2. Core Requirements

### 2.1 Cloud Integration

Describe the VPC, availability zones, subnet split, ALBs, EC2 roles, ECR, RDS, S3, Secrets Manager, CloudWatch, and SNS. Explain security boundaries and cost-conscious defaults.

**Decisive evidence:** [CloudFormation `CREATE_COMPLETE` and resource overview screenshot.]

### 2.2 Containerized Services

Describe the frontend multi-stage build, nginx runtime configuration, backend non-root Gunicorn image, explicit migration task, RDS decision, and why S3 is mandatory with replicas.

**Decisive evidence:** [Running Swarm replicas plus immutable ECR images.]

### 2.3 Continuous Integration

Describe webhook checkout, commit identity, frontend/backend gates, JUnit publication, security scans, and branch behavior.

**Decisive evidence:** [Webhook-triggered Jenkins pipeline and test report.]

### 2.4 Continuous Deployment

Describe immutable image publication, staging deployment, exact-version smoke test, Playwright gate, and automatic production blue-green deployment. Explain that failure terminates later stages.

**Decisive evidence:** [Successful stage view and production `/api/version/`.]

### 2.5 Testing Framework

#### Unit Tests

Justify payment and cart state as isolated, fast business-rule tests. Report final counts and outcomes.

#### Integration Tests

Explain the PostgreSQL catalogue query, transactional checkout, decline atomicity, totals/tax, and authorization coverage.

#### Web UI Tests

Explain desktop/mobile storefront journeys and why products prove browser-to-database connectivity.

#### Smoke And Failure Tests

Explain liveness, readiness, build identity, frontend root, unavailable dependencies, wrong version, and failed release behavior.

**Decisive evidence:** [Jenkins JUnit view distinguishing test layers.]

### 2.6 Automation Tool

Walk through `Jenkinsfile`, credentials strategy, and why compilation occurs on the builder.

**Decisive evidence:** [Pipeline stages and immutable image tag.]

### 2.7 Configuration Management

Describe Ansible through Session Manager, roles, Swarm initialization, worker join, and idempotence.

**Decisive evidence:** [Second Ansible run with minimal changes.]

### 2.8 Automated Alerting

Describe Jenkins failure email, Alertmanager alerts, and CloudWatch/SNS alarms. Explain independent channels.

**Decisive evidence:** [Failed build email and one firing/resolved operational alert.]

### 2.9 Orchestration

Describe overlay networking, discovery, replicas, constraints, health checks, rolling updates, restart, and rollback.

**Decisive evidence:** [Swarm nodes/services and task replacement after controlled failure.]

## 3. Advanced Requirements

### 3.1 Infrastructure As Code

Explain parameters, dependencies, generated secrets, retention policies, IAM, repeatability, and outputs.

**Decisive evidence:** [CloudFormation change set and outputs.]

### 3.2 Monitoring And Alerting

Explain `/metrics`, service discovery, app/dependency gauges, exporters, Grafana, alert rules, and CloudWatch.

**Decisive evidence:** [Grafana dashboard and Alertmanager result.]

### 3.3 Blue-Green Deployment And Rollback

Explain target groups, slot ports, validation listeners, exact-version checks, target health, listener switch, final public check, and rollback trap. State that code rollback does not reverse schema.

**Decisive evidence:** [Listener/version before cutover, after cutover, and after rollback.]

### 3.4 Additional Enhancements

Discuss S3 media, instance profiles, versioned secrets/configs, ECR lifecycle/scanning, immutable tags, deployment checks, expand-and-contract migration policy, RDS snapshots, and console logs.

**Decisive evidence:** [Strongest enhancement screenshot, with the rest cross-referenced.]

## 4. Application Flow Diagrams

### 4.1 Runtime Architecture

[Export the runtime diagram from `summary.md`, expanded with network/security boundaries.]

### 4.2 CI/CD Sequence

[Export the sequence diagram from `summary.md`, identifying stop and rollback paths.]

## 5. Known Bugs And Problems

Replace this starter list with actual observed limitations:

- Baseline infrastructure uses HTTP until optional ACM/DNS hardening is completed.
- Single staging manager is not highly available.
- Low-cost RDS is single-AZ unless `DatabaseMultiAz=true`.
- Monitoring local volumes are manager-bound; remote persistence is stronger for production.
- Schema rollback needs compatibility planning or snapshot restore.
- [Add every unresolved warning or environment limitation truthfully.]

## 6. Self-Evaluation And Reflection

### 6.1 Automation And Efficiency

[Use measured pipeline duration, removed manual steps, and deployment evidence.]

### 6.2 Reliability And Recovery

[Evaluate tests, probes, restart, blue-green release, rollback time, and database restore rehearsal.]

### 6.3 Scalability

[Evaluate replicas, ALB, RDS/S3 shared state, load results, and remaining constraints.]

### 6.4 Repeatability

[Evaluate clean-account CloudFormation, idempotent Ansible, immutable tags, and clean-machine reproduction.]

### 6.5 Guest Lecture And Industry Practice

[Write an authentic reflection tied to the actual guest lecture. Do not invent lecture content.]

### 6.6 Why This Solution Is Appropriate

[Balance scope, learning value, cost, complexity, team capacity, risk, and alternatives.]

## 7. Project Responsibilities

| Member and ID | Role | Actual tasks | Evidence/commits | Workload |
|---|---|---|---|---:|
| [MEMBER] | Project Manager | [TASKS] | [ISSUES/COMMITS] | [%] |
| [MEMBER] | Technical Lead | [TASKS] | [ISSUES/COMMITS] | [%] |
| [MEMBER] | [ROLE] | [TASKS] | [ISSUES/COMMITS] | [%] |
| **Total** |  |  |  | **100%** |

## 8. Conclusion

[Summarize demonstrated outcomes and specific technical/team learning.]

## References

- Amazon Web Services. *AWS Documentation*. https://docs.aws.amazon.com/
- Ansible. *Ansible Documentation*. https://docs.ansible.com/
- Docker. *Docker Documentation*. https://docs.docker.com/
- Jenkins. *Jenkins Documentation*. https://www.jenkins.io/doc/
- Django Software Foundation. *Django Documentation*. https://docs.djangoproject.com/
- Microsoft. *Playwright Documentation*. https://playwright.dev/docs/intro
- Prometheus Authors. *Prometheus Documentation*. https://prometheus.io/docs/
- Grafana Labs. *Grafana Documentation*. https://grafana.com/docs/grafana/
- RMIT University. *COSC2767|COSC2805 Assignment 2 Brief*, Semester 2026B.
- [Add every source actually used.]

## Appendices

### Appendix A: Evidence Register

| ID | Requirement | File | Commit/environment | What it proves | Referenced from |
|---|---|---|---|---|---|
| E01 | [REQ] | [IMAGE] | [SHA/ENV] | [CLAIM] | [SECTION] |

### Appendix B: Test And Scan Results

[Add cross-referenced supporting JUnit, browser, scan, and failure evidence.]

### Appendix C: Deployment And Rollback Logs

[Add readable redacted logs with timestamps, versions, cutover, and recovery.]
