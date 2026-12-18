#!/bin/bash
set -euo pipefail
export HOME=/root
export DEBIAN_FRONTEND=noninteractive
curl -fsSL --retry 3 https://code-server.dev/install.sh | sh
install -d -o ubuntu -g ubuntu /home/ubuntu/.config/code-server
cat >/home/ubuntu/.config/code-server/config.yaml <<'CONFIG'
bind-addr: 127.0.0.1:8080
auth: none
cert: false
CONFIG
chown ubuntu:ubuntu /home/ubuntu/.config/code-server/config.yaml
systemctl enable --now code-server@ubuntu
