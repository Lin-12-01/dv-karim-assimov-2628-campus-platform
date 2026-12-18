# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- Terraform (remote state in GCS): `infra/foundation` (Artifact Registry with immutable tags,
  backups bucket with 7-day lifecycle, files bucket, Secret Manager placeholders, node and CI
  service accounts, Workload Identity Federation for GitHub) and `infra/platform` (VPC
  10.181.0.0/16 with public/private subnets, Cloud NAT, least-privilege firewall, k3s server +
  agent VMs bootstrapped by startup scripts). `ops/set-secrets.sh`, `ops/kube.sh` (kubectl via IAP).
- CI security gates on every PR, all required to merge: gitleaks (full history),
  pip-audit, Trivy image scan (fails on fixable HIGH/CRITICAL), Trivy IaC scan,
  password-policy job (`ops/check-password-policy.sh`) using the variant's examples.
- Personal variant `dv-karim-assimov-2628` applied: theme "IT helpdesk tickets",
  tickets have `priority` and `status`, `/api/tickets` alias of `/api/items`.
- `variant.env` as the single source of truth and `tests/test_variant.py` guard.
- Password policy switch `PASSWORD_REQUIRE_SYMBOL` (variant: min length 14, symbol not required).
