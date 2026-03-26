#!/usr/bin/env bash
set -euo pipefail

echo "[validate] Checking required binaries"
command -v python3 >/dev/null
command -v docker >/dev/null
command -v aws >/dev/null
command -v jq >/dev/null

echo "[validate] Checking services"
sudo systemctl is-enabled docker >/dev/null
sudo systemctl is-enabled video-worker.service >/dev/null

echo "[validate] Smoke test complete"
