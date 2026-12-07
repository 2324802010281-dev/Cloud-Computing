#!/usr/bin/env bash
# Cau hinh tuong lua Lop 2 (UFW) cho may ao ung dung app-2324802010281
# Nguyen tac: Mac dinh chan ket noi vao, chi cho phep quan tri qua Tailscale VPN (100.64.0.0/10)
set -euo pipefail

sudo ufw --force reset
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw default deny routed

# Chi cho phep SSH va HTTPS quan tri di qua giao dien VPN tailscale0
sudo ufw allow in on tailscale0 from 100.64.0.0/10 to any port 22 proto tcp comment "SSH chi qua Tailscale VPN"
sudo ufw allow in on tailscale0 from 100.64.0.0/10 to any port 443 proto tcp comment "HTTPS quan tri qua VPN"

sudo ufw --force enable
sudo ufw status verbose
