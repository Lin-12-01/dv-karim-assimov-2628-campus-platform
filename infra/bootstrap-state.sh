#!/usr/bin/env bash
# One-time: create the remote-state bucket (Terraform can't create its own backend).
# Versioned, private, uniform access. Safe to re-run.
set -euo pipefail
usage() { echo "usage: $0 <project-id> [region]   e.g. $0 dv-karim-assimov-2628 europe-west1" >&2; exit 2; }
[[ $# -ge 1 ]] || usage
PROJECT="$1"; REGION="${2:-europe-west1}"
BUCKET="gs://${PROJECT}-tfstate"
if gcloud storage buckets describe "$BUCKET" --project "$PROJECT" >/dev/null 2>&1; then
  echo "state bucket $BUCKET already exists"
else
  gcloud storage buckets create "$BUCKET" --project "$PROJECT" --location "$REGION" \
    --uniform-bucket-level-access --public-access-prevention
fi
gcloud storage buckets update "$BUCKET" --versioning
echo "OK: Terraform state lives in $BUCKET (versioned, private). Never in git."
