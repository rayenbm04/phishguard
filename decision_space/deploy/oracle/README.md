# Deploy the decision model on Oracle Cloud (Always Free)

Runs the fine-tuned decision model 24/7 on a free Oracle Cloud Ampere (Arm) VM, behind Caddy
with automatic HTTPS, so the PhishGuard server on Render can use it without any PC turned on.

```text
Phone app ──HTTPS──> Render (FastAPI) ──HTTPS + bearer token──> Oracle VM
                                                                 ├─ Caddy (TLS, password for the dashboard)
                                                                 └─ decision model (Docker, CPU)
```

| What | Value |
| --- | --- |
| VM | `VM.Standard.A1.Flex`, 2 OCPU, 12 GB RAM, Ubuntu 24.04 (fits the Always Free allowance) |
| Model memory | about 2 GB; a short message takes around a second on 2 Arm cores (the server waits up to 4 s) |
| Address | `https://<public-ip-with-dashes>.sslip.io` (free DNS name, real certificate) |
| Public | `POST /predict` (bearer token), `GET /health` |
| Password-protected | `/` usage dashboard and `/stats` (they show masked message excerpts) |

## 1. Create the VM (Oracle Cloud console, once)

1. Sign up at [cloud.oracle.com](https://cloud.oracle.com) and pick a **home region** close to
   Render's (`Frankfurt`, or `Marseille` / `Paris`). The home region cannot be changed later.
2. **Compute → Instances → Create instance**:
   - Image: **Canonical Ubuntu 24.04**;
   - Shape: **Ampere → VM.Standard.A1.Flex**, **2 OCPU**, **12 GB** memory;
   - Networking: keep the new VCN with a public subnet and **Assign a public IPv4 address**;
   - SSH keys: upload your public key, or let Oracle generate one and download the private key.

   If Oracle answers *Out of host capacity*, try another availability domain or try again later.
3. **Networking → Virtual cloud networks → your VCN → Security lists → Default security list →
   Add ingress rules**: source `0.0.0.0/0`, TCP, destination ports **80** and **443**.

Keep the VM within 2 OCPU and 12 GB: above the Always Free allowance, Oracle disables Arm
instances when the free trial ends.

## 2. Install (on the VM)

```bash
ssh ubuntu@<public-ip>
git clone https://github.com/rayenbm04/phishguard
cd phishguard/decision_space/deploy/oracle
sudo ./install.sh
```

The script installs Docker, opens ports 80/443 in the VM's firewall, asks for the model id and
a dashboard password, generates the API token, builds and starts the service, and waits until
`https://<domain>/health` answers (about 10 minutes the first time: PyTorch build and model
download). It ends by printing the values for Render.

## 3. Connect PhishGuard

In Render → your service → **Environment** (and in `server/.env` to use it locally):

```text
DECISION_MODEL_URL=https://<public-ip-with-dashes>.sslip.io
DECISION_MODEL_TOKEN=<API_TOKEN printed by install.sh>
DECISION_LANGUAGES=en,fr
```

Render redeploys; its log line then shows `decision model: on (en,fr)`. Analyse a message from the
phone and watch it appear on the dashboard (`https://<domain>/`).

## Operate

| Task | Command (in this folder, on the VM) |
| --- | --- |
| Logs | `sudo docker compose logs -f model` |
| Status | `sudo docker compose ps` |
| Restart | `sudo docker compose restart model` |
| New model version | set `MODEL_ID` (or a pinned `MODEL_REVISION`) in `.env`, then `sudo docker compose up -d` |
| Update the code | `git pull && sudo docker compose up -d --build` |
| Stop | `sudo docker compose down` |

Both containers restart by themselves after a crash or a VM reboot. Caddy renews the certificate.
The API token and the dashboard password stay on the VM (`.env`, `Caddyfile`, not in Git).

If the service is down, PhishGuard keeps working: its fixed rules decide alone, and a missing
model never makes a verdict "safe".
