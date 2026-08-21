// RMIT University Vietnam
// Course: COSC2767|COSC2805 Systems Deployment and Operations
// Semester: 2026B
// Assessment: Assignment 2
// Author: YOUR TEAM
// ID: YOUR STUDENT IDS
// Created date: 21/08/2026
// Last modified: 21/08/2026
// Acknowledgement: Official Jenkins (https://www.jenkins.io/doc/book/pipeline/syntax/), Playwright (https://playwright.dev/docs/ci), Docker (https://docs.docker.com/), and AWS (https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html) documentation; AI-assisted drafting with OpenAI Codex.

pipeline {
    agent { label "${params.AGENT_LABEL}" }

    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 90, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '30'))
    }

    parameters {
        string(name: 'AGENT_LABEL', defaultValue: 'built-in', description: 'Jenkins build agent with Git, Node 18+, Docker/Compose, AWS CLI, and jq.')
        string(name: 'STAGING_AGENT_LABEL', defaultValue: 'staging-swarm-manager', description: 'Jenkins agent running on the staging Swarm manager.')
        string(name: 'PRODUCTION_AGENT_LABEL', defaultValue: 'production-swarm-manager', description: 'Jenkins agent running on the production Swarm manager.')
        string(name: 'DEPLOY_BRANCH', defaultValue: 'main', description: 'Only this multibranch webhook branch may deploy.')
        booleanParam(name: 'DEPLOY_ENVIRONMENTS', defaultValue: true, description: 'Deploy and verify staging after all CI and image publication gates pass.')
        booleanParam(name: 'DEPLOY_PRODUCTION', defaultValue: true, description: 'Automatically perform production blue-green cutover after staging passes.')
        booleanParam(name: 'AUTO_APPROVE_PRODUCTION', defaultValue: true, description: 'Keep enabled for continuous deployment; disable only for a deliberate manual release policy.')
        string(name: 'PRODUCTION_APPROVERS', defaultValue: 'rmit-store-release-managers', description: 'Jenkins users/group allowed to approve production.')

        string(name: 'AWS_REGION', defaultValue: 'ap-southeast-2', description: 'AWS region for ECR and ALB operations.')
        string(name: 'AWS_ACCOUNT_ID', defaultValue: '', description: 'AWS account ID; blank resolves it with STS.')
        string(name: 'AWS_CREDENTIALS_ID', defaultValue: '', description: 'Jenkins AWS Credentials plugin ID. Blank uses the agent instance/task role; never place keys in this pipeline.')
        string(name: 'ECR_FRONTEND_REPOSITORY', defaultValue: 'rmit-store-frontend', description: 'Existing ECR frontend repository name.')
        string(name: 'ECR_BACKEND_REPOSITORY', defaultValue: 'rmit-store-backend', description: 'Existing ECR backend repository name.')

        string(name: 'STAGING_URL', defaultValue: 'https://staging.example.edu', description: 'Externally reachable staging base URL, including scheme.')
        string(name: 'PRODUCTION_URL', defaultValue: 'https://store.example.edu', description: 'Production listener base URL, including scheme.')
        string(name: 'PRODUCTION_BLUE_URL', defaultValue: 'https://blue.store.example.edu', description: 'Direct blue-slot URL used before traffic cutover.')
        string(name: 'PRODUCTION_GREEN_URL', defaultValue: 'https://green.store.example.edu', description: 'Direct green-slot URL used before traffic cutover.')
        string(name: 'PRODUCTION_TARGET_IDS', defaultValue: '', description: 'Comma-separated ALB target instance IDs or IP addresses.')
        string(name: 'PRODUCTION_LISTENER_ARN', defaultValue: '', description: 'Production ALB listener ARN.')
        string(name: 'PRODUCTION_BLUE_TARGET_GROUP_ARN', defaultValue: '', description: 'Blue target-group ARN.')
        string(name: 'PRODUCTION_GREEN_TARGET_GROUP_ARN', defaultValue: '', description: 'Green target-group ARN.')

        string(name: 'PLAYWRIGHT_IMAGE', defaultValue: 'mcr.microsoft.com/playwright:v1.55.0-noble', description: 'Pre-approved Playwright image; package version is pinned by ci/e2e/run.sh.')
        string(name: 'TRIVY_SEVERITY', defaultValue: 'HIGH,CRITICAL', description: 'Vulnerability severities that fail the release.')
        string(name: 'EMAIL_RECIPIENTS', defaultValue: 'rmit-store-ops@example.edu', description: 'Comma-separated recipients used by the Email Extension plugin.')
    }

    environment {
        AWS_DEFAULT_REGION = "${params.AWS_REGION}"
        AWS_REGION = "${params.AWS_REGION}"
        COMPOSE_FILE = 'ci/docker-compose.test.yml'
    }

    stages {
        stage('Checkout') {
            steps {
                // checkout scm preserves the exact webhook-selected revision in multibranch jobs.
                checkout scm
                script {
                    env.GIT_SHA = sh(script: 'git rev-parse --verify HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = "git-${env.GIT_SHA}"
                    env.APP_VERSION = env.IMAGE_TAG
                    env.CI_PROJECT = sh(
                        script: "printf '%s' 'rmit-store-${env.JOB_NAME}-${env.BUILD_NUMBER}' | tr '[:upper:]/_' '[:lower:]---' | tr -cd 'a-z0-9-' | cut -c1-55",
                        returnStdout: true
                    ).trim()
                    currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.GIT_SHA.take(12)}"
                }
                sh 'mkdir -p ci/reports'
                stash name: 'deployment-assets', includes: 'ci/**,deploy/**,scripts/**', useDefaultExcludes: false
            }
        }

        stage('Frontend CI') {
            steps {
                dir('client') {
                    sh '''
                        set -eu
                        npm ci
                        npm test -- --reporter=junit --outputFile=../ci/reports/frontend-unit.xml
                        npm run build
                    '''
                }
            }
        }

        stage('Build Images Once') {
            steps {
                sh '''
                    set -eu
                    docker build --label "org.opencontainers.image.revision=$GIT_SHA" --tag "rmit-store-frontend:$IMAGE_TAG" client
                    docker build --label "org.opencontainers.image.revision=$GIT_SHA" --tag "rmit-store-backend:$IMAGE_TAG" server
                '''
            }
        }

        stage('Backend Tests') {
            steps {
                sh '''
                    set -Eeuo pipefail
                    docker run --rm --user "$(id -u):$(id -g)" --entrypoint python \
                      -e DJANGO_SETTINGS_MODULE=config.settings.test \
                      -e TEST_DATABASE_URL=postgres://unused:unused@127.0.0.1:5432/unused \
                      -v "$WORKSPACE/ci:/ci" \
                      "rmit-store-backend:$IMAGE_TAG" \
                      /ci/run-django-tests.py --suite backend-unit --output /ci/reports/backend-unit.xml -- \
                      manage.py test apps.orders.tests.PaymentLogicTests --verbosity 2

                    docker compose --project-name "$CI_PROJECT" up --detach --wait postgres
                    docker run --rm --user "$(id -u):$(id -g)" --entrypoint python \
                      --network "${CI_PROJECT}_default" \
                      -e DJANGO_SETTINGS_MODULE=config.settings.test \
                      -e TEST_DATABASE_URL=postgres://rmit_ci:rmit_ci@postgres:5432/rmit_store_ci \
                      -v "$WORKSPACE/ci:/ci" \
                      "rmit-store-backend:$IMAGE_TAG" \
                      /ci/run-django-tests.py --suite backend-postgresql --output /ci/reports/backend-postgresql.xml -- \
                      manage.py test --verbosity 2
                '''
            }
            post {
                always {
                    sh 'docker compose --project-name "$CI_PROJECT" down --volumes --remove-orphans || true'
                }
            }
        }

        stage('Static and Security Gates') {
            steps {
                dir('client') {
                    sh 'npm audit --omit=dev --audit-level=high --json > ../ci/reports/npm-audit.json'
                }
                sh '''
                    set -eu
                    docker run --rm --entrypoint python \
                      -e DJANGO_SETTINGS_MODULE=config.settings.prod \
                      -e SECRET_KEY=ci-check-only-not-a-deployment-secret \
                      -e DATABASE_URL=postgres://unused:unused@127.0.0.1:5432/unused \
                      "rmit-store-backend:$IMAGE_TAG" manage.py check --deploy
                    docker run --rm -v "$WORKSPACE:/workspace" aquasec/trivy:0.66.0 \
                      filesystem --exit-code 1 --severity "$TRIVY_SEVERITY" \
                      --format sarif --output /workspace/ci/reports/trivy-filesystem.sarif /workspace
                    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
                      -v "$WORKSPACE/ci/reports:/reports" aquasec/trivy:0.66.0 \
                      image --exit-code 1 --severity "$TRIVY_SEVERITY" \
                      --format sarif --output /reports/trivy-frontend.sarif "rmit-store-frontend:$IMAGE_TAG"
                    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
                      -v "$WORKSPACE/ci/reports:/reports" aquasec/trivy:0.66.0 \
                      image --exit-code 1 --severity "$TRIVY_SEVERITY" \
                      --format sarif --output /reports/trivy-backend.sarif "rmit-store-backend:$IMAGE_TAG"
                '''
            }
        }

        stage('Publish Immutable Images') {
            steps {
                script {
                    def publishImages = {
                        env.AWS_ACCOUNT_ID_RESOLVED = params.AWS_ACCOUNT_ID.trim() ?: sh(
                            script: "aws sts get-caller-identity --query Account --output text",
                            returnStdout: true
                        ).trim()
                        env.ECR_REGISTRY = "${env.AWS_ACCOUNT_ID_RESOLVED}.dkr.ecr.${params.AWS_REGION}.amazonaws.com"
                        env.FRONTEND_IMAGE = "${env.ECR_REGISTRY}/${params.ECR_FRONTEND_REPOSITORY}:${env.IMAGE_TAG}"
                        env.BACKEND_IMAGE = "${env.ECR_REGISTRY}/${params.ECR_BACKEND_REPOSITORY}:${env.IMAGE_TAG}"
                        sh '''
                            set -eu
                            AWS_ACCOUNT_ID="$AWS_ACCOUNT_ID_RESOLVED" scripts/ecr-login.sh
                            docker tag "rmit-store-frontend:$IMAGE_TAG" "$FRONTEND_IMAGE"
                            docker tag "rmit-store-backend:$IMAGE_TAG" "$BACKEND_IMAGE"
                            docker push "$FRONTEND_IMAGE"
                            docker push "$BACKEND_IMAGE"
                        '''
                    }
                    if (params.AWS_CREDENTIALS_ID.trim()) {
                        withCredentials([[$class: 'AmazonWebServicesCredentialsBinding', credentialsId: params.AWS_CREDENTIALS_ID]]) {
                            publishImages()
                        }
                    } else {
                        publishImages()
                    }
                }
            }
        }

        stage('Staging Deploy, Smoke and Web UI') {
            agent { label "${params.STAGING_AGENT_LABEL}" }
            when {
                expression { params.DEPLOY_ENVIRONMENTS && env.BRANCH_NAME == params.DEPLOY_BRANCH }
            }
            steps {
                deleteDir()
                unstash 'deployment-assets'
                sh '''
                    set -Eeuo pipefail
                    AWS_ACCOUNT_ID="$AWS_ACCOUNT_ID_RESOLVED" scripts/ecr-login.sh
                    deployment_started=false
                    rollback_staging() {
                      status=$?
                      trap - ERR
                      if [[ $deployment_started == true ]]; then
                        MODE=services STACK_NAME=rmit-store-staging scripts/rollback.sh || true
                      fi
                      exit "$status"
                    }
                    trap rollback_staging ERR
                    ENVIRONMENT=staging BACKEND_IMAGE="$BACKEND_IMAGE" \
                      APP_NETWORK_NAME=rmit-store-staging \
                      BACKEND_CONFIG_NAME=rmit-store-staging-backend-env-v1 \
                      DJANGO_SECRET_NAME=rmit-store-staging-django-secret-v1 \
                      DATABASE_URL_SECRET_NAME=rmit-store-staging-database-url-v1 \
                      scripts/run-migrations.sh
                    deployment_started=true
                    ENVIRONMENT=staging FRONTEND_IMAGE="$FRONTEND_IMAGE" BACKEND_IMAGE="$BACKEND_IMAGE" \
                      APP_VERSION="$APP_VERSION" GIT_COMMIT="$GIT_SHA" scripts/deploy-stack.sh
                    BASE_URL="$STAGING_URL" EXPECTED_VERSION="$APP_VERSION" EXPECTED_COMMIT="$GIT_SHA" \
                      scripts/smoke-check.sh
                    BASE_URL="$STAGING_URL" EXPECTED_VERSION="$APP_VERSION" EXPECTED_COMMIT="$GIT_SHA" \
                      PLAYWRIGHT_IMAGE="$PLAYWRIGHT_IMAGE" ci/e2e/run.sh
                    trap - ERR
                '''
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'ci/reports/playwright.xml'
                    archiveArtifacts allowEmptyArchive: true, artifacts: 'ci/reports/playwright-results/**/*'
                }
            }
        }

        stage('Production Approval') {
            when {
                expression {
                    params.DEPLOY_ENVIRONMENTS && params.DEPLOY_PRODUCTION &&
                        env.BRANCH_NAME == params.DEPLOY_BRANCH
                }
            }
            steps {
                script {
                    if (!params.AUTO_APPROVE_PRODUCTION) {
                        timeout(time: 15, unit: 'MINUTES') {
                            input message: "Deploy ${env.IMAGE_TAG} to production?", ok: 'Approve blue-green release', submitter: params.PRODUCTION_APPROVERS
                        }
                    }
                }
            }
        }

        stage('Production Blue-Green Deploy and Switch') {
            agent { label "${params.PRODUCTION_AGENT_LABEL}" }
            when {
                expression {
                    params.DEPLOY_ENVIRONMENTS && params.DEPLOY_PRODUCTION &&
                        env.BRANCH_NAME == params.DEPLOY_BRANCH
                }
            }
            steps {
                deleteDir()
                unstash 'deployment-assets'
                script {
                    def deployProduction = {
                        withEnv([
                            "LISTENER_ARN=${params.PRODUCTION_LISTENER_ARN}",
                            "BLUE_TARGET_GROUP_ARN=${params.PRODUCTION_BLUE_TARGET_GROUP_ARN}",
                            "GREEN_TARGET_GROUP_ARN=${params.PRODUCTION_GREEN_TARGET_GROUP_ARN}",
                            "TARGET_IDS=${params.PRODUCTION_TARGET_IDS}",
                            "BLUE_URL=${params.PRODUCTION_BLUE_URL}",
                            "GREEN_URL=${params.PRODUCTION_GREEN_URL}",
                            "PRODUCTION_URL=${params.PRODUCTION_URL}"
                        ]) {
                            sh '''
                                AWS_ACCOUNT_ID="$AWS_ACCOUNT_ID_RESOLVED" scripts/ecr-login.sh
                                ci/deploy-production.sh
                            '''
                        }
                    }
                    if (params.AWS_CREDENTIALS_ID.trim()) {
                        withCredentials([[$class: 'AmazonWebServicesCredentialsBinding', credentialsId: params.AWS_CREDENTIALS_ID]]) {
                            deployProduction()
                        }
                    } else {
                        deployProduction()
                    }
                }
            }
        }
    }

    post {
        always {
            junit allowEmptyResults: true, testResults: 'ci/reports/*.xml'
            archiveArtifacts allowEmptyArchive: true, artifacts: 'ci/reports/**/*', fingerprint: true
            sh 'docker compose --project-name "${CI_PROJECT:-rmit-store-cleanup}" down --volumes --remove-orphans || true'
        }
        success {
            emailext to: params.EMAIL_RECIPIENTS,
                subject: "SUCCESS: ${env.JOB_NAME} #${env.BUILD_NUMBER} ${env.IMAGE_TAG}",
                body: "Build and requested deployment gates passed.\n${env.BUILD_URL}"
        }
        unstable {
            emailext to: params.EMAIL_RECIPIENTS,
                subject: "UNSTABLE: ${env.JOB_NAME} #${env.BUILD_NUMBER}",
                body: "One or more published test results are unstable.\n${env.BUILD_URL}"
        }
        failure {
            emailext to: params.EMAIL_RECIPIENTS,
                subject: "FAILURE: ${env.JOB_NAME} #${env.BUILD_NUMBER}",
                body: "Pipeline failed; deployment traps attempted rollback where applicable.\n${env.BUILD_URL}"
        }
    }
}
