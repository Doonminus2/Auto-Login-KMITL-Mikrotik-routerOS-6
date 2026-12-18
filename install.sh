#!/usr/bin/env bash
# Interactive installer for KMITL Auto-Login on Linux (systemd)

set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Please run as root: sudo bash install.sh" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for cmd in curl ip systemctl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: required command '$cmd' not found." >&2
    exit 1
  fi
done

echo "=== KMITL Auto-Login Installer (Linux / systemd) ==="
echo "Do not enter @kmitl.ac.th in username."
echo

read -r -p "Username: " INPUT_USER
read -r -s -p "Password: " INPUT_PASS
echo

DEFAULT_IFACE="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
read -r -p "Network Interface [Enter for auto-detect (${DEFAULT_IFACE:-none})]: " INPUT_IFACE
read -r -p "Static IP [Enter for auto-detect from interface]: " INPUT_IP

# Install script
install -m 755 "$SCRIPT_DIR/kmitl-autologin.sh" /usr/local/bin/kmitl-autologin.sh

# Write config with restricted permissions (root-only read/write)
umask 077
cat > /etc/kmitl-autologin.env <<EOF
KMITL_USERNAME=$(printf '%q' "$INPUT_USER")
KMITL_PASSWORD=$(printf '%q' "$INPUT_PASS")
KMITL_INTERFACE=$(printf '%q' "$INPUT_IFACE")
KMITL_IP=$(printf '%q' "$INPUT_IP")
KMITL_MAC=""
KMITL_ACIP="10.252.13.10"
KMITL_HEARTBEAT_INTERVAL=60
KMITL_RELOGIN_INTERVAL=32400
KMITL_INSECURE=0
KMITL_DEBUG=0
EOF
chmod 600 /etc/kmitl-autologin.env

# Install and start systemd service
install -m 644 "$SCRIPT_DIR/kmitl-autologin.service" /etc/systemd/system/kmitl-autologin.service
systemctl daemon-reload
systemctl enable --now kmitl-autologin.service

echo
echo "Installation complete!"
echo "Check status : sudo systemctl status kmitl-autologin"
echo "View logs    : sudo journalctl -u kmitl-autologin -f"
echo "Manual login : sudo /usr/local/bin/kmitl-autologin.sh login"
