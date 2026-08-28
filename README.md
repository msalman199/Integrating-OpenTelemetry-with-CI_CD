<div align="center">

# 🔭 Integrating OpenTelemetry with a Jenkins CI/CD Pipeline

![Jenkins](https://img.shields.io/badge/Jenkins-D24939?style=for-the-badge&logo=jenkins&logoColor=white)
![OpenTelemetry](https://img.shields.io/badge/OpenTelemetry-000000?style=for-the-badge&logo=opentelemetry&logoColor=white)
![Jaeger](https://img.shields.io/badge/Jaeger-66CFE3?style=for-the-badge&logo=jaeger&logoColor=black)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?style=for-the-badge&logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?style=for-the-badge&logo=grafana&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)

*Wire real trace and metric telemetry from a Jenkins pipeline into an OpenTelemetry-backed observability stack*

</div>

---

## 📖 Table of Contents

- [🎯 Objectives](#-objectives)
- [✅ Prerequisites](#-prerequisites)
- [🖥️ Lab Environment Setup](#️-lab-environment-setup)
- [📦 Task 1: Deploy and Verify the Observability Stack](#-task-1-deploy-and-verify-the-observability-stack)
- [⚙️ Task 2: Install Jenkins and Send Pipeline Telemetry](#️-task-2-install-jenkins-and-send-pipeline-telemetry)
- [🔍 Task 3: Verify Telemetry in Jaeger, Prometheus, and Grafana](#-task-3-verify-telemetry-in-jaeger-prometheus-and-grafana)
- [📋 Expected Outcomes](#-expected-outcomes)
- [🧠 Key Concepts](#-key-concepts)
- [🛠️ Troubleshooting](#️-troubleshooting)
- [🎓 Conclusion](#-conclusion)

---

## 🎯 Objectives

By the end of this lab, you will be able to:

| # | Objective |
|---|-----------|
| 1 | Deploy an observability stack (OpenTelemetry Collector, Jaeger, Prometheus, Grafana) using Docker Compose |
| 2 | Verify that each observability component is running and reachable |
| 3 | Install Jenkins and configure a pipeline job that sends custom trace and metric data to the OpenTelemetry Collector via OTLP/HTTP |
| 4 | View the resulting traces in Jaeger and confirm metrics are scraped by Prometheus |
| 5 | Import a Grafana dashboard to visualize Jenkins pipeline execution metrics |

## ✅ Prerequisites

| Requirement | Details |
|---|---|
| 🔁 CI/CD concepts | Basic understanding of CI/CD concepts and Jenkins pipelines (Jenkinsfile syntax) |
| ⌨️ Linux CLI | Familiarity with Linux command line operations |
| 🐳 Docker | Basic understanding of Docker and Docker Compose |
| 📊 Observability | Basic understanding of observability concepts (traces, metrics) |

> ℹ️ **Note:** This lab uses a self-owned or provided isolated Linux lab machine. All services are bound to localhost/loopback ports only, and no external network exposure is required. This is a defensive, hands-on educational exercise in building observability into a CI/CD pipeline, not an attack simulation.

---

## 🖥️ Lab Environment Setup

Required tools are installed during the lab:

```bash
sudo apt update
sudo apt install -y curl wget git openjdk-17-jdk

# 🐳 Install Docker Engine and Docker Compose plugin (Ubuntu)
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
newgrp docker

# ✅ Verify installations
docker --version
docker compose version
java -version
```

---

## 📦 Task 1: Deploy and Verify the Observability Stack

### ⚙️ Step 1.1: Create the OpenTelemetry Collector configuration

This configuration receives traces and metrics over OTLP (gRPC on 4317, HTTP on 4318), forwards traces to Jaeger over OTLP, and exposes metrics on port 8889 for Prometheus to scrape.

```bash
mkdir -p ~/otel-lab/collector
cd ~/otel-lab/collector

cat > otel-collector-config.yaml << 'EOF'
receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 0.0.0.0:4317
      http:
        endpoint: 0.0.0.0:4318

processors:
  batch:
    timeout: 1s
    send_batch_size: 1024
  memory_limiter:
    check_interval: 1s
    limit_mib: 512

exporters:
  debug:
    verbosity: detailed
  prometheus:
    endpoint: "0.0.0.0:8889"
  otlp/jaeger:
    endpoint: jaeger:4317
    tls:
      insecure: true

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [debug, otlp/jaeger]
    metrics:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [debug, prometheus]
EOF
```

### 🐳 Step 1.2: Create the Docker Compose stack

```bash
cat > docker-compose.yml << 'EOF'
services:
  jaeger:
    image: jaegertracing/all-in-one:1.57
    ports:
      - "16686:16686"
      - "4317"
    environment:
      - COLLECTOR_OTLP_ENABLED=true

  prometheus:
    image: prom/prometheus:v2.53.0
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'

  grafana:
    image: grafana/grafana:11.1.0
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin
    volumes:
      - grafana-storage:/var/lib/grafana

  otel-collector:
    image: otel/opentelemetry-collector-contrib:0.104.0
    command: ["--config=/etc/otel-collector-config.yaml"]
    volumes:
      - ./otel-collector-config.yaml:/etc/otel-collector-config.yaml
    ports:
      - "4317:4317"
      - "4318:4318"
      - "8889:8889"
    depends_on:
      - jaeger
      - prometheus

volumes:
  grafana-storage:
EOF

cat > prometheus.yml << 'EOF'
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'otel-collector'
    static_configs:
      - targets: ['otel-collector:8889']
EOF
```

### 🚀 Step 1.3: Start the stack and verify each service

```bash
docker compose up -d
docker compose ps
```

> 🔎 **Expected result:** four containers (`jaeger`, `prometheus`, `grafana`, `otel-collector`) show state `running` or `Up`.

Now verify each service responds on its port:

```bash
# 🔎 Jaeger UI
curl -s -o /dev/null -w "Jaeger UI HTTP status: %{http_code}\n" http://localhost:16686

# 🔎 Prometheus
curl -s -o /dev/null -w "Prometheus HTTP status: %{http_code}\n" http://localhost:9090/-/healthy

# 🔎 Grafana
curl -s -o /dev/null -w "Grafana HTTP status: %{http_code}\n" http://localhost:3000/api/health

# 🔎 OpenTelemetry Collector metrics endpoint (only populated after data arrives)
curl -s -o /dev/null -w "Collector metrics endpoint status: %{http_code}\n" http://localhost:8889/metrics
```

> ✅ **Deliverable 1:** All four curl checks return HTTP status `200`. If the collector metrics endpoint returns `200` with an empty body, that is expected until Task 2 sends data.

### 📈 Step 1.4: Confirm Prometheus is scraping the collector

Open `http://localhost:9090/targets` in a browser (or `curl -s http://localhost:9090/api/v1/targets | grep '"health"'`). The `otel-collector` target should show `"health":"up"`.

> ✅ **Deliverable 2:** Prometheus target `otel-collector` reports state `up`.

---

## ⚙️ Task 2: Install Jenkins and Send Pipeline Telemetry

### ☕ Step 2.1: Install Jenkins and start it

```bash
mkdir -p ~/otel-lab/jenkins
cd ~/otel-lab/jenkins

wget -O jenkins.war https://get.jenkins.io/war-stable/latest/jenkins.war

cat > start-jenkins.sh << 'EOF'
#!/bin/bash
set -e
export JENKINS_HOME="$HOME/otel-lab/jenkins/jenkins_home"
mkdir -p "$JENKINS_HOME"
nohup java -jar jenkins.war --httpPort=8080 > jenkins.log 2>&1 &
echo $! > jenkins.pid
echo "Jenkins starting with PID $(cat jenkins.pid). Log: jenkins.log"
EOF

chmod +x start-jenkins.sh
./start-jenkins.sh

echo "Waiting for Jenkins to become ready..."
until curl -s -o /dev/null http://localhost:8080/login; do
  sleep 5
  echo "Still waiting..."
done

echo "Jenkins is up. Initial admin password:"
cat ~/otel-lab/jenkins/jenkins_home/secrets/initialAdminPassword
```

Log in at `http://localhost:8080` with the printed password, accept the default plugin set (or skip plugin install for speed), and create an admin user when prompted. This is a one-time manual browser step.

> ✅ **Deliverable 3:** You can load the Jenkins dashboard at `http://localhost:8080` after logging in.

### 📡 Step 2.2: Create a sample pipeline job that emits OTLP telemetry

Rather than instrumenting the Jenkins JVM itself, this pipeline sends real OTLP trace and metric data to the Collector's HTTP receiver directly from shell steps, using the OTLP/HTTP JSON schema. This keeps the lab focused and avoids dependency on any specific Jenkins OpenTelemetry plugin version.

```bash
mkdir -p ~/otel-lab/sample-app
cd ~/otel-lab/sample-app

cat > send_span.sh << 'EOF'
#!/bin/bash
# Sends a single OTLP trace span describing a pipeline stage to the collector.
# Usage: ./send_span.sh <stage_name> <duration_ms> <status: success|failure>

STAGE_NAME="$1"
DURATION_MS="${2:-1000}"
STATUS="${3:-success}"

TRACE_ID=$(openssl rand -hex 16)
SPAN_ID=$(openssl rand -hex 8)
END_NS=$(date +%s%N)
START_NS=$((END_NS - DURATION_MS * 1000000))

curl -s -X POST http://localhost:4318/v1/traces \
  -H "Content-Type: application/json" \
  -d '{
    "resourceSpans": [{
      "resource": {
        "attributes": [
          {"key": "service.name", "value": {"stringValue": "jenkins-pipeline"}}
        ]
      },
      "scopeSpans": [{
        "scope": {"name": "jenkins-pipeline-instrumentation"},
        "spans": [{
          "traceId": "'"$TRACE_ID"'",
          "spanId": "'"$SPAN_ID"'",
          "name": "'"$STAGE_NAME"'",
          "kind": 1,
          "startTimeUnixNano": "'"$START_NS"'",
          "endTimeUnixNano": "'"$END_NS"'",
          "attributes": [
            {"key": "ci.stage.name", "value": {"stringValue": "'"$STAGE_NAME"'"}},
            {"key": "ci.stage.status", "value": {"stringValue": "'"$STATUS"'"}}
          ]
        }]
      }]
    }]
  }' > /dev/null

echo "Span sent: stage=$STAGE_NAME duration=${DURATION_MS}ms status=$STATUS"
EOF
chmod +x send_span.sh

cat > send_metric.sh << 'EOF'
#!/bin/bash
# Sends a single OTLP counter metric to the collector.
# Usage: ./send_metric.sh <metric_name> <value> <stage_name>

METRIC_NAME="$1"
VALUE="${2:-1}"
STAGE_NAME="${3:-unknown}"
NOW_NS=$(date +%s%N)

curl -s -X POST http://localhost:4318/v1/metrics \
  -H "Content-Type: application/json" \
  -d '{
    "resourceMetrics": [{
      "resource": {
        "attributes": [
          {"key": "service.name", "value": {"stringValue": "jenkins-pipeline"}}
        ]
      },
      "scopeMetrics": [{
        "scope": {"name": "jenkins-pipeline-instrumentation"},
        "metrics": [{
          "name": "'"$METRIC_NAME"'",
          "unit": "1",
          "sum": {
            "aggregationTemporality": 2,
            "isMonotonic": true,
            "dataPoints": [{
              "startTimeUnixNano": "'"$NOW_NS"'",
              "timeUnixNano": "'"$NOW_NS"'",
              "asDouble": '"$VALUE"',
              "attributes": [
                {"key": "ci.stage.name", "value": {"stringValue": "'"$STAGE_NAME"'"}}
              ]
            }]
          }
        }]
      }]
    }]
  }' > /dev/null

echo "Metric sent: name=$METRIC_NAME value=$VALUE stage=$STAGE_NAME"
EOF
chmod +x send_metric.sh

git init -q
git add .
git commit -q -m "Add OTLP span and metric emitter scripts"
```

### 📝 Step 2.3: Create the Jenkinsfile

```bash
cd ~/otel-lab/sample-app

cat > Jenkinsfile << 'EOF'
pipeline {
    agent any

    stages {
        stage('Checkout') {
            steps {
                sh './send_span.sh checkout 500 success'
                sh './send_metric.sh pipeline_stage_runs_total 1 checkout'
            }
        }
        stage('Build') {
            steps {
                sh 'sleep 2'
                sh './send_span.sh build 2000 success'
                sh './send_metric.sh pipeline_stage_runs_total 1 build'
            }
        }
        stage('Test') {
            steps {
                sh 'sleep 1'
                sh './send_span.sh test 1000 success'
                sh './send_metric.sh pipeline_stage_runs_total 1 test'
                sh './send_metric.sh pipeline_tests_passed_total 5 test'
            }
        }
    }

    post {
        success {
            sh './send_metric.sh pipeline_executions_total 1 pipeline'
            echo 'Pipeline completed successfully. Telemetry sent to OpenTelemetry Collector.'
        }
        failure {
            sh './send_metric.sh pipeline_failures_total 1 pipeline'
            echo 'Pipeline failed. Failure telemetry sent to OpenTelemetry Collector.'
        }
    }
}
EOF

git add Jenkinsfile
git commit -q -m "Add Jenkinsfile emitting OTLP telemetry per stage"
```

### 🏗️ Step 2.4: Create the Jenkins job from the repository

Use the Jenkins classic UI (simpler and more reliable across Jenkins versions than the CLI for a single job):

1. Open `http://localhost:8080`, log in.
2. Click **New Item**, enter the name `otel-sample-pipeline`, select **Pipeline**, click **OK**.
3. Under **Pipeline**, set **Definition** to **Pipeline script from SCM**.
4. Set **SCM** to **Git**, and set **Repository URL** to the absolute path of your repo, for example `file:///home/<your-user>/otel-lab/sample-app`.
5. Set **Branches to build** to `*/master` (or `*/main` — check with `git branch` inside `~/otel-lab/sample-app` to confirm your local default branch).
6. Set **Script Path** to `Jenkinsfile`.
7. Click **Save**, then click **Build Now**.

> ✅ **Deliverable 4:** The build completes with a blue/green (success) status in the Jenkins build history, and the console output shows the three `Span sent` and metric confirmation lines from each stage.

---

## 🔍 Task 3: Verify Telemetry in Jaeger, Prometheus, and Grafana

### 🕵️ Step 3.1: View traces in Jaeger

Open `http://localhost:16686`. In the **Service** dropdown, select `jenkins-pipeline`, then click **Find Traces**.

> ✅ **Deliverable 5:** At least one trace appears containing spans named `checkout`, `build`, and `test`. Clicking a trace shows the span timeline with the durations you configured in the pipeline script calls.

If no traces appear, confirm the collector received data:

```bash
docker compose -f ~/otel-lab/collector/docker-compose.yml logs otel-collector | grep -A 5 "Span #"
```

### 📊 Step 3.2: Confirm metrics are scraped by Prometheus

Open `http://localhost:9090/graph`, enter the query `pipeline_executions_total`, and click **Execute**.

> ✅ **Deliverable 6:** The query returns at least one time series with value `1` and label `job="otel-collector"`. Also try `pipeline_stage_runs_total` to see per-stage counts.

### 📉 Step 3.3: Import a Grafana dashboard for pipeline metrics

Log in to Grafana at `http://localhost:3000` (user `admin`, password `admin` — you will be prompted to change it or can skip).

First, add Prometheus as a data source:

1. Go to **Connections > Data sources > Add data source**.
2. Select **Prometheus**.
3. Set URL to `http://prometheus:9090`.
4. Click **Save & test**. Expected result: *"Successfully queried the Prometheus API."*

Now create a dashboard using the JSON model below:

1. Go to **Dashboards > New > Import**.
2. Paste the following JSON into the **Import via panel json** box and click **Load**.

```json
{
  "title": "Jenkins Pipeline Telemetry",
  "schemaVersion": 39,
  "panels": [
    {
      "type": "stat",
      "title": "Total Pipeline Executions",
      "gridPos": { "h": 8, "w": 8, "x": 0, "y": 0 },
      "targets": [
        {
          "expr": "sum(pipeline_executions_total)",
          "refId": "A"
        }
      ]
    },
    {
      "type": "bargauge",
      "title": "Stage Runs by Stage",
      "gridPos": { "h": 8, "w": 8, "x": 8, "y": 0 },
      "targets": [
        {
          "expr": "sum by (ci_stage_name) (pipeline_stage_runs_total)",
          "refId": "A"
        }
      ]
    },
    {
      "type": "stat",
      "title": "Tests Passed",
      "gridPos": { "h": 8, "w": 8, "x": 16, "y": 0 },
      "targets": [
        {
          "expr": "sum(pipeline_tests_passed_total)",
          "refId": "A"
        }
      ]
    }
  ]
}
```

3. On the next screen, select the Prometheus data source you created, then click **Import**.

> ✅ **Deliverable 7:** The dashboard renders three panels: total pipeline executions, stage runs broken down by stage name, and total tests passed. Trigger another Jenkins build (**Build Now**) and refresh the dashboard to confirm the numbers increase.

---

## 📋 Expected Outcomes

- A running Docker Compose observability stack (Collector, Jaeger, Prometheus, Grafana) with every service verified reachable via curl
- A Jenkins pipeline that emits real OTLP trace spans and metrics for each of its stages
- Visible traces in the Jaeger UI and queryable metrics in Prometheus, both sourced from actual pipeline runs
- A working Grafana dashboard displaying live Jenkins pipeline metrics

---

## 🧠 Key Concepts

| Concept | Description |
|---|---|
| **OTLP (OpenTelemetry Protocol)** | Wire protocol for sending traces and metrics to the Collector, over gRPC or HTTP |
| **OTLP Receiver** | Collector component accepting OTLP data on `4317` (gRPC) and `4318` (HTTP) |
| **Trace Span** | A single named, timed unit of work (e.g. a pipeline stage) within a trace |
| **Counter Metric** | A monotonically increasing OTLP `sum` data point, used here for pipeline/stage counts |
| **`memory_limiter` Processor** | Guards the Collector against unbounded memory growth |
| **`batch` Processor** | Groups telemetry before export for efficiency |
| **Prometheus Exporter (Collector)** | Exposes collected metrics on an HTTP endpoint for Prometheus to scrape |
| **`otlp/jaeger` Exporter** | Forwards trace data from the Collector to Jaeger over OTLP gRPC |
| **Grafana Data Source** | Connection Grafana uses to query Prometheus for dashboard panels |

---

## 🛠️ Troubleshooting

<details>
<summary>🔧 Click to expand common issues and fixes</summary>

**Issue 1: Jaeger shows no services in the dropdown at `http://localhost:16686`**
- Diagnostic hint: Check that the collector container can reach Jaeger's OTLP port with `docker compose logs otel-collector | grep -i jaeger` and confirm the `otlp/jaeger` exporter endpoint matches the Jaeger container's internal OTLP gRPC port (`4317`).

**Issue 2: Jenkins pipeline stage fails on `send_span.sh` with "command not found" or permission denied**
- Diagnostic hint: Confirm the scripts are executable (`ls -l send_span.sh send_metric.sh`) and that `openssl` and `curl` are installed on the Jenkins agent (the same machine running Jenkins in this lab), since the pipeline shells out to them directly.

</details>

---

## 🎓 Conclusion

In this lab, you built a complete, verifiable observability pipeline around a Jenkins CI/CD job by deploying an OpenTelemetry Collector alongside Jaeger, Prometheus, and Grafana with Docker Compose, and confirmed each component was live before sending any data. You then created a Jenkins pipeline that emits real OTLP trace spans and counter metrics for its checkout, build, and test stages, and traced that telemetry all the way through to visible traces in Jaeger, scraped metrics in Prometheus, and a live Grafana dashboard. Along the way you practiced the core skill of validating an observability integration end to end — checking service health, confirming data arrival at the collector, and building a dashboard against real emitted metrics — rather than assuming configuration alone guarantees a working pipeline. From here, natural next steps include instrumenting the sample application itself with an OpenTelemetry SDK for automatic tracing, adding alerting rules in Prometheus for pipeline failure rates, and extending the Grafana dashboard with build duration trends over time.

---

<div align="center">

![Al Nafi](https://img.shields.io/badge/Al%20Nafi-Cybersecurity%20Training-0A66C2?style=for-the-badge)

</div>
