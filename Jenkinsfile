pipeline {
    agent any

    environment {
        APP_NAME        = "edukendra"
        DOCKER_IMAGE    = "edukendra/app"
        DOCKER_TAG      = "${BUILD_NUMBER}"
        DOCKER_REGISTRY = "docker.io"
        SONAR_PROJECT   = "edukendra"
        DEPLOY_SERVER   = credentials('deploy-server-ssh')
        DOCKER_CREDS    = credentials('dockerhub-credentials')
    }

    options {
        buildDiscarder(logRotator(numToKeepStr: '10'))
        timeout(time: 30, unit: 'MINUTES')
        timestamps()
        disableConcurrentBuilds()
    }

    triggers {
        githubPush()
    }

    stages {

        // ── STAGE 1: CHECKOUT ─────────────────────────────────────
        stage('Checkout') {
            steps {
                echo '📥 Checking out source code from GitHub...'
                checkout scm
                sh 'git log -1 --pretty=format:"%h - %an: %s"'
            }
        }

        // ── STAGE 2: INSTALL DEPENDENCIES ─────────────────────────
        stage('Install Dependencies') {
            steps {
                echo '📦 Installing Node.js dependencies...'
                sh '''
                    node --version
                    npm --version
                    npm ci --prefer-offline
                '''
            }
        }

        // ── STAGE 3: LINT & CODE QUALITY ──────────────────────────
        stage('Lint & Code Quality') {
            parallel {
                stage('ESLint') {
                    steps {
                        echo '🔍 Running ESLint...'
                        sh 'npm run lint -- --format checkstyle > lint-report.xml || true'
                    }
                }
                stage('Prettier Check') {
                    steps {
                        echo '✨ Checking code formatting...'
                        sh 'npm run format:check || true'
                    }
                }
            }
        }

        // ── STAGE 4: UNIT TESTS ────────────────────────────────────
        stage('Unit Tests') {
            steps {
                echo '🧪 Running unit tests with Jest...'
                sh '''
                    npm test -- \
                        --coverage \
                        --coverageReporters=cobertura \
                        --coverageReporters=lcov \
                        --reporters=default \
                        --reporters=jest-junit
                '''
            }
            post {
                always {
                    junit 'junit.xml'
                    publishCoverage adapters: [coberturaAdapter('coverage/cobertura-coverage.xml')]
                }
            }
        }

        // ── STAGE 5: SONARQUBE SECURITY SCAN ──────────────────────
        stage('Security & Quality Scan') {
            steps {
                echo '🔒 Running SonarQube analysis...'
                withSonarQubeEnv('SonarQube') {
                    sh '''
                        sonar-scanner \
                          -Dsonar.projectKey=${SONAR_PROJECT} \
                          -Dsonar.projectName="EduKendra" \
                          -Dsonar.sources=src \
                          -Dsonar.javascript.lcov.reportPaths=coverage/lcov.info \
                          -Dsonar.coverage.exclusions=**/*.test.js
                    '''
                }
            }
        }

        // ── STAGE 5b: QUALITY GATE ─────────────────────────────────
        stage('Quality Gate') {
            steps {
                echo '🚦 Waiting for SonarQube Quality Gate...'
                timeout(time: 5, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        // ── STAGE 6: BUILD DOCKER IMAGE ────────────────────────────
        stage('Build Docker Image') {
            steps {
                echo '🐳 Building Docker image...'
                sh '''
                    docker build \
                        --no-cache \
                        --build-arg BUILD_DATE=$(date -u +"%Y-%m-%dT%H:%M:%SZ") \
                        --build-arg VCS_REF=$(git rev-parse --short HEAD) \
                        --build-arg VERSION=${DOCKER_TAG} \
                        -t ${DOCKER_IMAGE}:${DOCKER_TAG} \
                        -t ${DOCKER_IMAGE}:latest \
                        .
                    docker images | grep ${APP_NAME}
                '''
            }
        }

        // ── STAGE 7: CONTAINER SECURITY SCAN ──────────────────────
        stage('Container Security Scan') {
            steps {
                echo '🛡️ Scanning image with Trivy...'
                sh '''
                    trivy image \
                        --exit-code 0 \
                        --severity HIGH,CRITICAL \
                        --format template \
                        --template "@/etc/trivy/html.tpl" \
                        -o trivy-report.html \
                        ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
            post {
                always {
                    publishHTML(target: [
                        reportName : 'Trivy Security Report',
                        reportDir  : '.',
                        reportFiles: 'trivy-report.html'
                    ])
                }
            }
        }

        // ── STAGE 8: PUSH TO DOCKER HUB ───────────────────────────
        stage('Push to Registry') {
            steps {
                echo '🚀 Pushing image to Docker Hub...'
                sh '''
                    echo ${DOCKER_CREDS_PSW} | docker login -u ${DOCKER_CREDS_USR} --password-stdin
                    docker push ${DOCKER_IMAGE}:${DOCKER_TAG}
                    docker push ${DOCKER_IMAGE}:latest
                    docker logout
                '''
            }
        }

        // ── STAGE 9: DEPLOY TO PRODUCTION ─────────────────────────
        stage('Deploy to Production') {
            when {
                branch 'main'
            }
            steps {
                echo '🌐 Deploying EduKendra to production server...'
                sshagent(['deploy-server-ssh']) {
                    sh '''
                        ssh -o StrictHostKeyChecking=no ${DEPLOY_SERVER} << 'EOF'
                            cd /opt/edukendra
                            docker-compose pull
                            docker-compose up -d --no-build
                            docker system prune -f
                            echo "✅ EduKendra deployed successfully!"
EOF
                    '''
                }
            }
        }

        // ── STAGE 10: SMOKE TEST ───────────────────────────────────
        stage('Post-Deploy Smoke Test') {
            when {
                branch 'main'
            }
            steps {
                echo '💨 Running smoke tests against production...'
                sh '''
                    sleep 15
                    curl -f http://edukendra.example.com/health || exit 1
                    echo "✅ Smoke test passed — app is live!"
                '''
            }
        }
    }

    post {
        success {
            echo '🎉 Pipeline completed successfully!'
            slackSend(
                channel: '#edukendra-deployments',
                color: 'good',
                message: "✅ *EduKendra Build #${BUILD_NUMBER}* deployed successfully!\nBranch: `${GIT_BRANCH}` | Duration: ${currentBuild.durationString}"
            )
        }
        failure {
            echo '❌ Pipeline failed!'
            slackSend(
                channel: '#edukendra-deployments',
                color: 'danger',
                message: "❌ *EduKendra Build #${BUILD_NUMBER}* FAILED!\nBranch: `${GIT_BRANCH}` | Stage: ${currentBuild.description}\nCheck: ${BUILD_URL}"
            )
            emailext(
                subject: "BUILD FAILED: EduKendra #${BUILD_NUMBER}",
                body: "Check Jenkins: ${BUILD_URL}",
                to: 'devops@edukendra.com'
            )
        }
        always {
            cleanWs()
            sh 'docker rmi ${DOCKER_IMAGE}:${DOCKER_TAG} || true'
        }
    }
}
