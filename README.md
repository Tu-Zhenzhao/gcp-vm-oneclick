# BeaconZero (零度港)

[English](README.md) | [简体中文](README.zh-CN.md)

**A zero-cost, zero-overrun personal cloud beacon for global travelers and remote workers — deployed end-to-end by your AI coding agent.**

When you travel across cities, hotels, airports, and cafes, frequent IP changes can interrupt AI assistants, developer tools, and everyday cloud workflows. **BeaconZero** provisions a dedicated, personal-scale Google Cloud Always Free (`$0/month`) instance in `us-west1` with a **4-layer hard cost-protection architecture**, giving you one steady, private origin for your own AI and work tools—without risking surprise cloud bills.

> **Designed for AI Agents**: Humans only need to read this README and meet the prerequisites. Hand this repository URL to your AI agent (Antigravity, Claude Code, Cursor, Codex, etc.), and it will follow [`SKILL.md`](SKILL.md) to audit your account, provision the VM, harden it, and walk you through setup.

---

## Key Features

- **100% Within GCP Always Free Limits**: Strictly locks `us-west1-b`, `e2-micro`, `30 GB pd-standard`, `STANDARD` network tier (200 GiB/month free egress), and an ephemeral IPv4 address.
- **4-Layer Anti-Overrun Protection**:
  1. **Isolated Project**: Creates a dedicated GCP Project so your personal beacon never mixes with production workloads.
  2. **175 GiB Local Hard Circuit Breaker**: Polls kernel interface counters via `vnstat` every 5 minutes; automatically stops services and executes `shutdown -h now` at `175 GiB` (leaving a `25 GiB` safety buffer before the `200 GiB` limit).
  3. **Cross-Reboot Monthly Lock (`TRIPPED.lock`)**: A `systemd` boot guard blocks accidental manual restarts within the same calendar month and auto-resets on the 1st of the next month.
  4. **Ephemeral IP + Cloud `$1.00` Budget Alert**: Avoids the `$0.01/hr` idle static IP trap when powered off, backed by official GCP Billing Alerts at `50%`, `90%`, and `100%`.
- **Resilient Memory & Networking**: Automatically configures `1 GB` swap (preventing OOM on `e2-micro`) and enables kernel `BBR` + `fq` congestion control.
- **Zero-Touch AI Execution**: `SKILL.md` handles real-world edge cases out of the box—non-interactive `gcloud` checks, IAP-tunneled provisioning, and ephemeral SSH key cleanup.

---

## How GCP Always Free Billing Works

Before deploying, understand how Google Cloud calculates Always Free quotas:

- **Counted per Billing Account** (not per Google Account and not per Project):
  - **1 × `e2-micro`** full-month runtime (hours pooled per Billing Account, in `us-west1`, `us-central1`, or `us-east1`).
  - **30 GB-months** of `pd-standard` persistent disk.
  - **200 GiB/month** of `STANDARD` tier outbound data transfer.
- **No Static IP**: Reserving a static IP incurs `$0.01/hr` whenever the VM is stopped. BeaconZero intentionally uses an ephemeral IPv4 address. (If the VM is powered off and restarted next month, simply update the new IP in your client.)

---

## Prerequisites

1. **Google Cloud Account** with at least one active **Billing Account** (ideally with no other Compute Engine VMs or static IPs under that Billing Account).
2. **`gcloud` CLI** installed locally and signed in:
   ```bash
   gcloud auth login
   ```
3. **An AI Coding Agent** (e.g., Antigravity, Claude Code, Cursor) with terminal access.

---

## Quick Start

Simply send this repository link to your AI agent with a prompt like:

> *"Read `SKILL.md` in `https://github.com/Tu-Zhenzhao/gcp-vm-oneclick` and set up BeaconZero on my Google Cloud account."*

The agent will:
1. Audit your local `gcloud` config, Billing Accounts, and existing VMs/IPs (and ask you to confirm which Billing Account to use).
2. Create an isolated GCP Project, launch the Always Free VM, and run a strict JSON compliance audit.
3. Connect via IAP tunnel to configure Swap, BBR, `vnstat` + `traffic-guard`, and the lightweight endpoint service.
4. Set up (or guide you to set up) the `$1.00` monthly budget alert in GCP Billing and hand over your client connection details.

---

## Acceptable Use & Disclaimer

- **Personal Travel & Continuity Only**: BeaconZero is built exclusively for individuals (travelers, remote workers, developers) who need a low-volume, consistent personal cloud origin to keep their own AI tools and work environments functioning smoothly across locations. It does not target any specific country or region.
- **No Sharing or Redistribution**: The 200 GiB/month Always Free allowance is strictly sized for single-user everyday workflows. Do not share, resell, or use this setup for high-bandwidth streaming, scraping, or automated abuse.
- **Compliance**: Users are solely responsible for complying with the [Google Cloud Terms of Service](https://cloud.google.com/terms) and all applicable local laws and regulations. Provided "as is" under the MIT License without warranty of any kind.
