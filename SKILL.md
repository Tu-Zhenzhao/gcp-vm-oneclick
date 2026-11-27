---
name: beaconzero
description: Deploy and configure BeaconZero (零度港) — a 100% GCP Always Free e2-micro cloud beacon in us-west1-b with 4-layer cost protection (175 GiB hard circuit breaker, cross-reboot monthly lock, ephemeral IP, and $1.00 budget alert) and dual-mode sing-box endpoints.
---

# BeaconZero (零度港) — AI Agent Execution Playbook

Follow this 5-phase state machine strictly in order. Always respond to the user in the user's own language, while executing every command and check below verbatim.

> **Critical Rules for the Agent**
> 1. **Never** run `gcloud compute ...` on a project without `--quiet` during discovery — if `compute.googleapis.com` is disabled, `gcloud` will hang waiting for `(y/N)`.
> 2. **Never** run `gcloud billing projects list` without `--billing-account=<ACCOUNT_ID>`.
> 3. **Never** change VM specs (`us-west1-b`, `e2-micro`, `30GB`, `pd-standard`, `STANDARD` network tier, ephemeral IPv4).
> 4. **Always** connect to the VM via `--tunnel-through-iap` using a temporary passwordless ed25519 key pushed to instance-level `ssh-keys` metadata, and remove `ssh-keys` metadata immediately when done. This avoids local key passphrase hangs and direct port-22 blocks.

---

## Phase 1: Non-Interactive Preflight & Account Audit (Gate 1)

Run `scripts/01_preflight_check.sh` (or run its commands directly):
1. Check `gcloud config list` and `gcloud billing accounts list`.
2. For each open Billing Account, list its linked projects (`gcloud billing projects list --billing-account=<ID>`).
3. For each linked project, run `gcloud compute instances list --project=<PID> --quiet` and `gcloud compute addresses list --project=<PID> --quiet`.
   - `SERVICE_DISABLED` (`compute.googleapis.com` not enabled) means **0 VMs and 0 static IPs** — that is normal and safe.

### Gate 1 — Ask User Before Creating Anything
Report to the user:
- Active `gcloud` account and project.
- Available open Billing Accounts and their linked projects.
- Whether any existing Compute Engine VMs or reserved static IPs were found.

**Stop if any existing VM or static IP exists under the target Billing Account**, and ask the user to confirm before proceeding (since Always Free 200 GiB egress and `e2-micro` hours are pooled per Billing Account).

Ask the user to confirm:
1. **Which Billing Account ID** to link (always recommend creating a **new isolated GCP Project**).

---

## Phase 2: Isolated Project & Always Free VM Creation

Once the user confirms the Billing Account ID (`BILLING_ACCOUNT_ID`), choose a unique project ID (e.g. `beaconzero-YYMMDD` or `gemini-free-relay-YYMMDD`) and run:

```bash
bash scripts/02_create_and_audit_vm.sh <PROJECT_ID> <BILLING_ACCOUNT_ID>
```

This script:
1. Creates `<PROJECT_ID>`, links `<BILLING_ACCOUNT_ID>`, and enables `compute.googleapis.com`.
2. Creates instance `gemini-free-relay` with exact Always Free parameters:
   - `--zone=us-west1-b`
   - `--machine-type=e2-micro`
   - `--boot-disk-size=30GB`
   - `--boot-disk-type=pd-standard`
   - `--network-tier=STANDARD`
   - `--image-family=debian-12 --image-project=debian-cloud`
   - `--maintenance-policy=MIGRATE --provisioning-model=STANDARD`
   - `--tags=free-relay`
3. Creates firewall rules for `--target-tags=free-relay`:
   - `allow-free-relay-vless` (`tcp:443`)
   - `allow-free-relay-ss` (`tcp:8443,udp:8443`)

---

## Phase 3: Mandatory Post-Create Compliance Audit

Verify the output from Phase 2 (or re-run the 3 audit commands):
1. `gcloud compute disks describe gemini-free-relay --project=<PROJECT_ID> --zone=us-west1-b --format="json(type,sizeGb)"`
   - **Must** have `"sizeGb": "30"` and `type` ending in `/pd-standard`.
2. `gcloud compute instances describe gemini-free-relay --project=<PROJECT_ID> --zone=us-west1-b --format="json(machineType,networkInterfaces[0].accessConfigs[0].networkTier)"`
   - **Must** have `machineType` ending in `/e2-micro` and `"networkTier": "STANDARD"`.
3. `gcloud compute addresses list --project=<PROJECT_ID>`
   - **Must** return `0` items (no static IP).

If any check fails, stop and fix/recreate before proceeding.

---

## Phase 4: Remote Hardening & Dual-Mode Provisioning

1. Generate a temporary passwordless ed25519 keypair in `/tmp/bz_key` (or scratch dir), format `tuzhenzhao:<pubkey>` (matching local `whoami` or `beaconadmin`), and push it to instance metadata:
   ```bash
   gcloud compute instances add-metadata gemini-free-relay \
     --project=<PROJECT_ID> --zone=us-west1-b \
     --metadata-from-file=ssh-keys=/tmp/bz_ssh_keys.txt
   ```
2. Wait 3–5 seconds, upload `scripts/03_remote_setup.sh` via `gcloud compute scp --quiet --tunnel-through-iap --ssh-key-file=/tmp/bz_key`, and execute `sudo bash /tmp/03_remote_setup.sh && rm -f /tmp/03_remote_setup.sh`.
3. Immediately remove instance `ssh-keys` metadata and local temp keys:
   ```bash
   gcloud compute instances remove-metadata gemini-free-relay \
     --project=<PROJECT_ID> --zone=us-west1-b --keys=ssh-keys
   rm -f /tmp/bz_key /tmp/bz_key.pub /tmp/bz_ssh_keys.txt
   ```

### What `scripts/03_remote_setup.sh` Deploys
- **1 GB Swap** persisted in `/etc/fstab`.
- **Kernel BBR** (`net.core.default_qdisc=fq`, `net.ipv4.tcp_congestion_control=bbr`).
- **`vnstat` + `jq` + `cron`** monitoring primary interface (`ens4`).
- **`/etc/traffic-guard/`**:
  - `config.env` (`LIMIT_GIB=175`, `WARN_GIB=150`)
  - `check_quota.sh` (runs every 5 min via `/etc/cron.d/traffic-guard`; logs to `/var/log/traffic-guard.log`; at `>= 175 GiB` writes `TRIPPED.lock`, stops `sing-box`, runs `shutdown -h now`)
  - `boot_guard.sh` + `traffic-guard-boot.service` (`Before=sing-box.service`; if `TRIPPED.lock` matches current `YYYY-MM`, shuts down immediately; if new month, removes lock and starts `sing-box`)
- **`sing-box` dual-inbound** (`/etc/sing-box/config.json`):
  - `vless-in` on `443`: VLESS + XTLS-Reality (`xtls-rprx-vision`, SNI `www.apple.com`) — for direct connections.
  - `ss-in` on `8443`: Shadowsocks-2022 (`2022-blake3-aes-128-gcm`) — for clients like Shadowrocket where `Proxy Through` is only exposed on Shadowsocks/SOCKS5/Trojan nodes.

---

## Phase 5: Cloud Budget Alert (Gate 2) & Client Handover

### Gate 2 — Cloud `$1.00` Monthly Budget Alert
- **If you have a browser subagent**: Open `https://console.cloud.google.com/billing/<BILLING_ACCOUNT_ID>/budgets`, check if a `$1.00` budget exists, and if not create one:
  - Name: `Free Tier $1 Guard`
  - Period: `Monthly`, Scope: All projects & services in this Billing Account
  - Amount: `$1.00` (Specified amount)
  - Thresholds (Actual spend): `50%`, `90%`, `100%` with email alerts enabled.
- **If you do not have browser access**: Give the user the direct URL `https://console.cloud.google.com/billing/<BILLING_ACCOUNT_ID>/budgets` and ask them to create the `$1.00` monthly budget (`50%`, `90%`, `100%`).

### Final Handover to User
Follow [`references/client-setup.md`](references/client-setup.md) to present:
1. Verified audit summary (Project ID, Project Number, Zone `us-west1-b`, Ephemeral IP).
2. Both client import URIs (`vless://` for direct, `ss://` for relay) and manual parameters.
3. Step-by-step Shadowrocket setup (dual-node + duplicating `default.conf` + pasting [`templates/shadowrocket-rules.conf`](templates/shadowrocket-rules.conf)).
4. Maintenance commands (`vnstat -m`, `tail -n 20 /var/log/traffic-guard.log`, `ls -l /etc/traffic-guard/TRIPPED.lock`) and reminder that Ephemeral IP changes if the VM is stopped and restarted next month.
