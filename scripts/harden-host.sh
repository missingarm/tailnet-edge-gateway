#!/usr/bin/env bash
# Baseline hardening for a fresh Debian 12/13 VPS. Run as root.
# Make sure your SSH key is in ~/.ssh/authorized_keys BEFORE running. This disables passwords.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root" >&2; exit 1; }

if ! find /root/.ssh /home/*/.ssh -name authorized_keys -size +0 2>/dev/null | grep -q .; then
  echo "No authorized_keys found. Add your SSH key first or you will lock yourself out." >&2
  exit 1
fi

apt-get update
apt-get install -y --no-install-recommends fail2ban ufw unattended-upgrades gettext-base

# --- SSH: keys only ---
cat > /etc/ssh/sshd_config.d/10-hardening.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
PubkeyAuthentication yes
MaxAuthTries 3
LoginGraceTime 20
X11Forwarding no
EOF
sshd -t && systemctl reload ssh

# --- fail2ban: sshd jail ---
cat > /etc/fail2ban/jail.d/sshd.local <<'EOF'
[sshd]
enabled  = true
backend  = systemd
maxretry = 4
findtime = 10m
bantime  = 1h
bantime.increment = true
EOF
systemctl enable --now fail2ban
systemctl restart fail2ban

# --- Firewall ---
# Note: Docker-published ports bypass ufw. This stack binds everything to 127.0.0.1
# except 3478/udp, so ufw + your cloud provider's firewall stay authoritative.
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 3478/udp
ufw allow in on tailscale0
ufw --force enable

# --- Keep the small disk from filling up with logs ---
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/size.conf <<'EOF'
[Journal]
SystemMaxUse=500M
MaxRetentionSec=1month
EOF
systemctl restart systemd-journald

# --- Automatic security updates ---
dpkg-reconfigure -f noninteractive unattended-upgrades

echo "Done. Test a NEW ssh session before closing this one."
