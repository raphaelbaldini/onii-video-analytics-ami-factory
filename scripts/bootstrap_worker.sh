#!/usr/bin/env bash
set -euo pipefail

echo "[bootstrap] Updating packages"
sudo yum update -y

echo "[bootstrap] Installing base runtime dependencies"
sudo yum install -y \
  python3 \
  python3-pip \
  jq \
  git \
  awscli \
  docker

echo "[bootstrap] Enabling docker"
sudo systemctl enable docker
sudo systemctl start docker

echo "[bootstrap] Creating worker directories"
sudo mkdir -p /opt/video-worker /var/log/video-worker
sudo chown -R ec2-user:ec2-user /opt/video-worker /var/log/video-worker

cat <<'EOF' | sudo tee /etc/systemd/system/video-worker.service
[Unit]
Description=Video Worker Placeholder
After=network.target docker.service

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/video-worker
ExecStart=/usr/bin/bash -lc 'echo "replace with worker startup command" && sleep infinity'
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

echo "[bootstrap] Enabling placeholder service"
sudo systemctl daemon-reload
sudo systemctl enable video-worker.service

echo "[bootstrap] Complete"
