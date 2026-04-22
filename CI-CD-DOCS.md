# EduKendra — CI/CD Pipeline Documentation

## Overview

EduKendra uses a **Jenkins-based CI/CD pipeline** with Docker containerisation, SonarQube quality gates, and automated deployment to production. This guide walks you through setting everything up from scratch.

---

## Architecture

```
Developer → GitHub Push → Jenkins Webhook Trigger
                               │
                    ┌──────────▼──────────┐
                    │   Jenkins Pipeline   │
                    │                     │
                    │ 1. Checkout          │
                    │ 2. Install Deps      │
                    │ 3. Lint & Format     │
                    │ 4. Unit Tests        │
                    │ 5. SonarQube Scan    │
                    │ 6. Quality Gate      │
                    │ 7. Docker Build      │
                    │ 8. Container Scan    │
                    │ 9. Push to Registry  │
                    │ 10. Deploy           │
                    │ 11. Smoke Test       │
                    └──────────┬──────────┘
                               │
                    ┌──────────▼──────────┐
                    │  Production Server  │
                    │  (Docker Compose)   │
                    │  nginx + app        │
                    └─────────────────────┘
```

---

## Prerequisites

| Tool       | Version   | Purpose                    |
|------------|-----------|----------------------------|
| Jenkins    | LTS 2.4xx | CI/CD orchestration        |
| Docker     | 24+       | Containerisation           |
| Node.js    | 20 LTS    | Application runtime        |
| SonarQube  | 10+       | Code quality & security    |
| Trivy      | Latest    | Container vulnerability scan |

---

## Step 1: Jenkins Setup

### 1.1 Start Jenkins with Docker Compose

```bash
docker-compose up -d jenkins
```

### 1.2 Install Required Jenkins Plugins

Navigate to **Manage Jenkins → Plugin Manager** and install:

- Pipeline (already included)
- Git Plugin
- Docker Pipeline
- SonarQube Scanner
- Slack Notification
- Email Extension
- Blue Ocean (recommended UI)
- Credentials Binding
- SSH Agent
- JUnit
- Coverage

### 1.3 Configure Credentials

Go to **Manage Jenkins → Credentials → System → Global**

Add the following:

| ID                      | Type               | Description                    |
|-------------------------|--------------------|--------------------------------|
| `dockerhub-credentials` | Username/Password  | Docker Hub login               |
| `deploy-server-ssh`     | SSH Username/Key   | Production server SSH key      |
| `sonarqube-token`       | Secret Text        | SonarQube authentication token |
| `slack-webhook`         | Secret Text        | Slack webhook URL              |

---

## Step 2: GitHub Webhook Configuration

### 2.1 In GitHub Repository Settings

1. Go to **Settings → Webhooks → Add webhook**
2. Set Payload URL: `http://<jenkins-url>:8080/github-webhook/`
3. Content type: `application/json`
4. Select: **Just the push event**
5. Check: **Active**

### 2.2 In Jenkins Job

In your pipeline job configuration:
- Check **GitHub hook trigger for GITScm polling**

---

## Step 3: SonarQube Integration

### 3.1 Start SonarQube (optional local)

```bash
docker run -d --name sonarqube \
  -p 9000:9000 \
  sonarqube:community
```

Default credentials: `admin / admin`

### 3.2 Configure in Jenkins

Go to **Manage Jenkins → Configure System → SonarQube Servers**:
- Name: `SonarQube`
- Server URL: `http://sonarqube:9000`
- Authentication Token: (add as secret text credential)

---

## Step 4: Running the Pipeline

### 4.1 Create a New Pipeline Job

1. **New Item → Pipeline**
2. Name: `edukendra-pipeline`
3. Under Pipeline: select **Pipeline script from SCM**
4. SCM: **Git**
5. Repository URL: your GitHub URL
6. Script Path: `Jenkinsfile`

### 4.2 Trigger a Build

Either:
- **Build Now** in Jenkins
- Push a commit to GitHub (webhook triggers automatically)

---

## Step 5: Production Deployment

### 5.1 Server Setup

```bash
# On your production server
mkdir -p /opt/edukendra
cd /opt/edukendra

# Copy docker-compose.yml to server
scp docker-compose.yml user@server:/opt/edukendra/

# Start the stack
docker-compose up -d
```

### 5.2 Environment Variables on Server

Create `/opt/edukendra/.env`:

```env
NODE_ENV=production
PORT=3000
APP_NAME=edukendra
DOCKER_IMAGE=edukendra/app
```

---

## Step 6: Pipeline Stage Details

### Stage: Unit Tests
- Uses **Jest** for JavaScript unit testing
- Generates JUnit XML reports (published in Jenkins)
- Generates LCOV coverage report (forwarded to SonarQube)
- Build fails if coverage drops below **70%**

### Stage: SonarQube Scan
- Scans for bugs, vulnerabilities, code smells
- Quality Gate enforced: build fails on gate failure
- Reports available at `http://sonarqube:9000`

### Stage: Docker Build
- Multi-stage build (builder → production)
- Build args inject version and VCS reference
- Tagged with both `BUILD_NUMBER` and `latest`

### Stage: Container Security Scan (Trivy)
- Scans for CVEs in OS packages and dependencies
- HIGH and CRITICAL severity reported
- HTML report published to Jenkins

### Stage: Deploy
- Only runs on `main` branch
- SSH into production server
- Pulls new image and restarts with docker-compose
- Zero-downtime rolling update

---

## Troubleshooting

| Problem                          | Solution                                           |
|----------------------------------|----------------------------------------------------|
| Webhook not triggering           | Check Jenkins URL is publicly accessible           |
| Docker build fails               | Ensure Docker daemon is running on Jenkins agent   |
| SonarQube Quality Gate timeout   | Increase timeout in `waitForQualityGate` step      |
| SSH deploy fails                 | Verify SSH key is added as Jenkins credential      |
| Container scan fails             | Install Trivy on Jenkins agent: `apt install trivy`|

---

## Monitoring

After deployment, monitor:

- **Jenkins Dashboard**: `http://jenkins:8080`
- **SonarQube**: `http://sonarqube:9000/dashboard?id=edukendra`
- **Application Health**: `http://edukendra.example.com/health`
- **Slack**: `#edukendra-deployments` channel

---

## Project Structure

```
edukendra/
├── index.html              # Main website
├── Jenkinsfile             # CI/CD pipeline definition
├── Dockerfile              # Multi-stage container build
├── docker-compose.yml      # Full stack services
├── CI-CD-DOCS.md           # This file
├── src/                    # Application source
├── public/                 # Static assets
├── nginx/
│   └── nginx.conf          # Reverse proxy config
└── jenkins/
    └── casc.yaml           # Jenkins config-as-code
```

---

*EduKendra DevOps — Built for production-grade exam prep delivery.*
