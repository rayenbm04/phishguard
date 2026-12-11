#!/usr/bin/env bash
# Deploys the PhishGuard decision model on an Ubuntu VM (Oracle Cloud Ampere A1 or any
# other), with automatic HTTPS. Safe to run again: it keeps the API token and the model cache.
#
#   git clone https://github.com/rayenbm04/phishguard
#   cd phishguard/decision_space/deploy/oracle
#   sudo ./install.sh
#
# Asks for the model id and a dashboard password. Can also run unattended with
# MODEL_ID, DASHBOARD_USER, DASHBOARD_PASSWORD and optionally DOMAIN, HF_TOKEN set.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(id -u)" -ne 0 ]; then
	echo "Run it with sudo: sudo ./install.sh" >&2
	exit 1
fi

step() { printf '\n==> %s\n' "$1"; }

step "Docker"
if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
	apt-get update -y
	apt-get install -y docker.io docker-compose-v2 curl openssl
fi
systemctl enable --now docker

step "Firewall: open ports 80 and 443"
# Oracle's Ubuntu images only let SSH in (iptables). The VCN security list must allow
# them too (see README.md).
for port in 80 443; do
	if ! iptables -C INPUT -p tcp --dport "$port" -m state --state NEW -j ACCEPT 2>/dev/null; then
		iptables -I INPUT 1 -p tcp --dport "$port" -m state --state NEW -j ACCEPT
	fi
done
if command -v netfilter-persistent >/dev/null 2>&1; then
	netfilter-persistent save >/dev/null
fi

step "Configuration"
if [ -f .env ]; then
	# shellcheck disable=SC1091
	set -a && . ./.env && set +a
fi
if [ -z "${MODEL_ID:-}" ]; then
	read -rp "Hugging Face model id (e.g. rayenbm04/phishguard-decision): " MODEL_ID
fi
DASHBOARD_USER="${DASHBOARD_USER:-}"
if [ -z "$DASHBOARD_USER" ]; then
	read -rp "Dashboard user name [admin]: " DASHBOARD_USER
	DASHBOARD_USER="${DASHBOARD_USER:-admin}"
fi
if [ -z "${DASHBOARD_PASSWORD:-}" ]; then
	read -rsp "Dashboard password (for the usage page): " DASHBOARD_PASSWORD
	echo
fi
if [ -z "$MODEL_ID" ] || [ -z "$DASHBOARD_PASSWORD" ]; then
	echo "The model id and the dashboard password are required." >&2
	exit 1
fi
if [ -z "${DOMAIN:-}" ]; then
	PUBLIC_IP="$(curl -fsS https://api.ipify.org || curl -fsS https://ifconfig.me)"
	# Free DNS name that points to this IP, so Caddy can get a real certificate.
	DOMAIN="${PUBLIC_IP//./-}.sslip.io"
fi
API_TOKEN="${API_TOKEN:-$(openssl rand -hex 32)}"

umask 077
{
	echo "MODEL_ID=$MODEL_ID"
	echo "API_TOKEN=$API_TOKEN"
	echo "DOMAIN=$DOMAIN"
	# Only for a private model repository.
	if [ -n "${HF_TOKEN:-}" ]; then echo "HF_TOKEN=$HF_TOKEN"; fi
} > .env
umask 022

HASH="$(docker run --rm caddy:2 caddy hash-password --plaintext "$DASHBOARD_PASSWORD")"
sed -e "s|^DOMAIN {|$DOMAIN {|" \
	-e "s|DASHBOARD_USER DASHBOARD_HASH|$DASHBOARD_USER $HASH|" \
	Caddyfile.template > Caddyfile

step "Build and start (the first time: about 10 minutes)"
docker compose up -d --build

step "Waiting for https://$DOMAIN/health"
for _ in $(seq 1 120); do
	if curl -fsS "https://$DOMAIN/health" >/dev/null 2>&1; then
		curl -fsS "https://$DOMAIN/health"
		echo
		cat <<DONE

PhishGuard decision model is online.

Set these in Render (Environment) and in server/.env:
  DECISION_MODEL_URL=https://$DOMAIN
  DECISION_MODEL_TOKEN=$API_TOKEN
  DECISION_LANGUAGES=en

Usage dashboard: https://$DOMAIN/  (user: $DASHBOARD_USER)
Logs:            sudo docker compose logs -f model
DONE
		exit 0
	fi
	sleep 10
done
echo "Not answering after 20 minutes. Check: sudo docker compose logs model caddy" >&2
exit 1
