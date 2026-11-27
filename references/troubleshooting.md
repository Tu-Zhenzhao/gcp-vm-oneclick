# Troubleshooting Guide

## 1. `gcloud billing projects list` fails with `argument --billing-account: Must be specified`
Always run `gcloud billing accounts list` first to get `ACCOUNT_ID`, then pass `--billing-account=<ACCOUNT_ID>`.

## 2. `gcloud compute instances list` hangs on `(y/N)` prompt
When `compute.googleapis.com` is disabled on a project, `gcloud` interactively asks to enable it. Always pass `--quiet` during preflight checks (`scripts/01_preflight_check.sh` already does this).

## 3. `Connection closed by <IP> port 22` or passphrase prompt hangs SSH
- Direct port 22 may be blocked by local/ISP firewalls, and `~/.ssh/google_compute_engine` may have a passphrase.
- Always generate a temporary passwordless ed25519 keypair, attach it to instance metadata `ssh-keys`, pass `--tunnel-through-iap --ssh-key-file=... --quiet`, and remove `ssh-keys` metadata immediately afterward.

## 4. `vnstat` shows `0` bytes right after installation
Wait 1–2 minutes or generate a few KB of traffic; `vnstatd` flushes interface counters periodically. `check_quota.sh` safely defaults empty/null month entries to `0`.

## 5. VM shuts down immediately when manually started in GCP Console
`traffic-guard-boot.service` detected `/etc/traffic-guard/TRIPPED.lock` for the current `YYYY-MM` calendar month. This is intentional to prevent overrun bills. Wait until the 1st of the next calendar month (auto-unlocks on boot).
