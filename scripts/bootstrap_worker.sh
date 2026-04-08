#!/usr/bin/env bash
set -euo pipefail

WORKER_REPO="https://github.com/raphaelbaldini/onii-video-analytics-worker.git"
WORKER_TAG="${WORKER_VERSION:-main}"
WORKER_DIR="/opt/video-worker"
VENV_DIR="${WORKER_DIR}/.venv"
LOG_DIR="/var/log/video-worker"
ENV_FILE="/etc/video-worker/env"

echo "[bootstrap] Updating packages"
export DEBIAN_FRONTEND=noninteractive
sudo apt-get update -y
sudo apt-get upgrade -y

echo "[bootstrap] Installing base runtime dependencies"
sudo apt-get install -y \
  python3 \
  python3-pip \
  python3-venv \
  jq \
  git \
  unzip \
  curl

echo "[bootstrap] Installing AWS CLI v2"
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
unzip -qo /tmp/awscliv2.zip -d /tmp
sudo /tmp/aws/install
rm -rf /tmp/awscliv2.zip /tmp/aws

echo "[bootstrap] Creating worker directories"
sudo mkdir -p "${WORKER_DIR}" "${LOG_DIR}" "$(dirname "${ENV_FILE}")"
sudo chown -R ubuntu:ubuntu "${WORKER_DIR}" "${LOG_DIR}" "$(dirname "${ENV_FILE}")"

echo "[bootstrap] Cloning worker source (${WORKER_TAG})"
git clone --depth 1 --branch "${WORKER_TAG}" "${WORKER_REPO}" "${WORKER_DIR}/repo"

echo "[bootstrap] Copying worker code"
cp -r "${WORKER_DIR}/repo/src/worker" "${WORKER_DIR}/worker"
cp    "${WORKER_DIR}/repo/requirements.txt" "${WORKER_DIR}/requirements.txt"
rm -rf "${WORKER_DIR}/repo"

echo "[bootstrap] Creating virtualenv and installing dependencies"
python3 -m venv "${VENV_DIR}"
"${VENV_DIR}/bin/pip" install --upgrade pip
"${VENV_DIR}/bin/pip" install -r "${WORKER_DIR}/requirements.txt"

echo "[bootstrap] Writing default environment file"
cat <<'ENVEOF' | sudo tee "${ENV_FILE}"
AWS_REGION=us-east-1
INGEST_QUEUE_URL=https://sqs.us-east-1.amazonaws.com/302933091663/onii-video-ingest-queue
STAGE2_QUEUE_URL=https://sqs.us-east-1.amazonaws.com/302933091663/onii-video-stage2-queue
RESULTS_TABLE_NAME=onii-video-detection-results
CONFIDENCE_THRESHOLD=0.60
MODEL_STAGE1=yolov8n.pt
MODEL_STAGE2=yolov8m.pt
WORK_DIR=/tmp/onii-worker
ENVEOF
sudo chown ubuntu:ubuntu "${ENV_FILE}"

echo "[bootstrap] Installing systemd service"
cat <<EOF | sudo tee /etc/systemd/system/video-worker.service
[Unit]
Description=Onii Video Analytics Worker
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=${WORKER_DIR}
EnvironmentFile=${ENV_FILE}
ExecStart=${VENV_DIR}/bin/python -m worker.main
Restart=always
RestartSec=5
StandardOutput=append:${LOG_DIR}/worker.log
StandardError=append:${LOG_DIR}/worker-error.log

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable video-worker.service

echo "[bootstrap] Complete"
