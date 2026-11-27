#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "Usage: $0 <PROJECT_ID> <BILLING_ACCOUNT_ID>"
  exit 1
fi

PROJECT_ID="$1"
BILLING_ACCOUNT_ID="$2"
INSTANCE_NAME="gemini-free-relay"
ZONE="us-west1-b"

echo "=== [1/5] Creating isolated project: $PROJECT_ID ==="
gcloud projects create "$PROJECT_ID" --name="BeaconZero Free Relay"

echo "=== [2/5] Linking billing account: $BILLING_ACCOUNT_ID ==="
gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT_ID"

echo "=== [3/5] Enabling compute.googleapis.com ==="
gcloud services enable compute.googleapis.com --project="$PROJECT_ID"

echo "=== [4/5] Creating Always Free VM: $INSTANCE_NAME ==="
gcloud compute instances create "$INSTANCE_NAME" \
  --project="$PROJECT_ID" \
  --zone="$ZONE" \
  --machine-type=e2-micro \
  --boot-disk-size=30GB \
  --boot-disk-type=pd-standard \
  --network-tier=STANDARD \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --maintenance-policy=MIGRATE \
  --provisioning-model=STANDARD \
  --tags=free-relay

echo "=== [5/5] Creating firewall rules ==="
gcloud compute firewall-rules create allow-free-relay-vless \
  --project="$PROJECT_ID" \
  --allow=tcp:443 \
  --target-tags=free-relay \
  --source-ranges=0.0.0.0/0 \
  --description="Allow VLESS Reality on port 443"

gcloud compute firewall-rules create allow-free-relay-ss \
  --project="$PROJECT_ID" \
  --allow=tcp:8443,udp:8443 \
  --target-tags=free-relay \
  --source-ranges=0.0.0.0/0 \
  --description="Allow Shadowsocks-2022 relay on port 8443"

echo ""
echo "=== POST-CREATE COMPLIANCE AUDIT ==="
echo "--- DISK ---"
gcloud compute disks describe "$INSTANCE_NAME" --project="$PROJECT_ID" --zone="$ZONE" --format="json(type,sizeGb)"
echo "--- INSTANCE ---"
gcloud compute instances describe "$INSTANCE_NAME" --project="$PROJECT_ID" --zone="$ZONE" --format="json(machineType,networkInterfaces[0].accessConfigs[0].networkTier,networkInterfaces[0].accessConfigs[0].natIP)"
echo "--- STATIC ADDRESSES ---"
gcloud compute addresses list --project="$PROJECT_ID"
echo "--- PROJECT INFO ---"
gcloud projects describe "$PROJECT_ID" --format="table(projectId,name,projectNumber)"
