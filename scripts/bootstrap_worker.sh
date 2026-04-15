#!/usr/bin/env bash
set -euo pipefail

WORKER_REPO="${WORKER_REPO:-https://github.com/raphaelbaldini/onii-video-analytics-worker.git}"
WORKER_REF="${WORKER_VERSION:-main}"
WORKER_DIR="/opt/video-worker"
VENV_DIR="${WORKER_DIR}/.venv"
LOG_DIR="/var/log/video-worker"
ENV_FILE="/etc/video-worker/env"

# Worker runtime env: load from SSM (set one of these from Packer/CodeBuild).
# - WORKER_ENV_SSM_PARAMETER: one String or SecureString parameter whose value is a full dotenv body (KEY=value lines).
# - WORKER_ENV_SSM_PATH: prefix for get-parameters-by-path; each parameter's last path segment becomes the env var name.
WORKER_ENV_SSM_PARAMETER="${WORKER_ENV_SSM_PARAMETER:-}"
WORKER_ENV_SSM_PATH="${WORKER_ENV_SSM_PATH:-}"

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

write_worker_env_from_ssm() {
  local region="${AWS_DEFAULT_REGION:-${AWS_REGION:-}}"
  if [[ -z "${region}" ]]; then
    echo "[bootstrap] ERROR: Set AWS_DEFAULT_REGION or AWS_REGION so the AWS CLI can reach SSM"
    exit 1
  fi
  export AWS_DEFAULT_REGION="${region}"

  if [[ -n "${WORKER_ENV_SSM_PARAMETER}" ]]; then
    echo "[bootstrap] Loading worker env from SSM parameter: ${WORKER_ENV_SSM_PARAMETER}"
    aws ssm get-parameter --name "${WORKER_ENV_SSM_PARAMETER}" --with-decryption --output json \
      | jq -r '.Parameter.Value' | sed $'s/\r$//' | sudo tee "${ENV_FILE}" >/dev/null
  elif [[ -n "${WORKER_ENV_SSM_PATH}" ]]; then
    echo "[bootstrap] Loading worker env from SSM path: ${WORKER_ENV_SSM_PATH}"
    local tmp_json
    tmp_json="$(mktemp)"
    aws ssm get-parameters-by-path --path "${WORKER_ENV_SSM_PATH}" --recursive --with-decryption --output json > "${tmp_json}"
    local count
    count="$(jq '.Parameters | length' "${tmp_json}")"
    if [[ "${count}" -eq 0 ]]; then
      echo "[bootstrap] ERROR: No SSM parameters found under ${WORKER_ENV_SSM_PATH}"
      rm -f "${tmp_json}"
      exit 1
    fi
    jq -r '.Parameters[] | "\(.Name | split("/") | last)=\(.Value)"' "${tmp_json}" | sed $'s/\r$//' | sudo tee "${ENV_FILE}" >/dev/null
    rm -f "${tmp_json}"
  else
    echo "[bootstrap] ERROR: Set WORKER_ENV_SSM_PARAMETER (single dotenv body) or WORKER_ENV_SSM_PATH (prefix for multiple keys)"
    exit 1
  fi
  sudo chown ubuntu:ubuntu "${ENV_FILE}"
}

echo "[bootstrap] Resolving worker env from Parameter Store"
write_worker_env_from_ssm

echo "[bootstrap] Cloning worker source (${WORKER_REF})"
# Branches: shallow clone. Commit SHAs: full clone then checkout (git cannot --branch a raw SHA).
if [[ "${WORKER_REF}" =~ ^[0-9a-fA-F]{7,40}$ ]]; then
  git clone "${WORKER_REPO}" "${WORKER_DIR}/repo"
  git -C "${WORKER_DIR}/repo" checkout -q "${WORKER_REF}"
else
  git clone --depth 1 --branch "${WORKER_REF}" "${WORKER_REPO}" "${WORKER_DIR}/repo"
fi

echo "[bootstrap] Copying worker code"
cp -r "${WORKER_DIR}/repo/src/worker" "${WORKER_DIR}/worker"
cp    "${WORKER_DIR}/repo/requirements.txt" "${WORKER_DIR}/requirements.txt"
rm -rf "${WORKER_DIR}/repo"

echo "[bootstrap] Creating virtualenv and installing dependencies"
python3 -m venv "${VENV_DIR}"
"${VENV_DIR}/bin/pip" install --upgrade pip
"${VENV_DIR}/bin/pip" install -r "${WORKER_DIR}/requirements.txt"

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
