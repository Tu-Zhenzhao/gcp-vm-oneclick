#!/usr/bin/env bash
set -euo pipefail

echo "=== [1/3] Active gcloud config ==="
gcloud config list

echo ""
echo "=== [2/3] Open Billing Accounts ==="
BILLING_IDS=$(gcloud billing accounts list --filter="open=true" --format="value(name)")
gcloud billing accounts list

if [ -z "$BILLING_IDS" ]; then
  echo "ERROR: No open billing accounts found."
  exit 1
fi

echo ""
echo "=== [3/3] Checking Linked Projects, Existing VMs, and Static IPs ==="
for BA in $BILLING_IDS; do
  echo ""
  echo "--- Billing Account: $BA ---"
  PROJECTS=$(gcloud billing projects list --billing-account="$BA" --format="value(projectId)" || true)
  if [ -z "$PROJECTS" ]; then
    echo "  (No projects linked)"
    continue
  fi
  for P in $PROJECTS; do
    echo "  Project: $P"
    INSTANCES=$(gcloud compute instances list --project="$P" --quiet 2>&1 || true)
    if echo "$INSTANCES" | grep -q "SERVICE_DISABLED"; then
      echo "    Compute Engine API: disabled (0 VMs, 0 static IPs)"
    else
      echo "    Instances:"
      echo "$INSTANCES" | sed 's/^/      /'
      ADDRS=$(gcloud compute addresses list --project="$P" --quiet 2>&1 || true)
      echo "    Static IPs:"
      echo "$ADDRS" | sed 's/^/      /'
    fi
  done
done
