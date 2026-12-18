# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions: [SemVer](https://semver.org/).

## [Unreleased]

## [0.2.0] - 2026-12-19

### Added
- Monitoring: kube-prometheus-stack (Prometheus 7-day retention, Alertmanager, Grafana with admin
  password from Secret Manager, node-exporter, kube-state-metrics), mysqld-exporter sidecar (app_ro),
  ServiceMonitors for the app and MySQL, alert rules (5xx > 4 %, p95 > 300 ms, MySQL down, pod
  restarts, disk), Grafana dashboard `k8s/monitoring/dashboards/helpdesk.json` (RED, pods, nodes, DB,
  tickets by status via a MySQL datasource as app_ro).
- Backups: CronJob `mysql-backup` on `52 4 * * *` UTC (mysqldump as the read-only `backup` user ->
  gzip -> gs://dv-karim-assimov-2628-backups/mysql/, deleted after 7 days by the lifecycle rule).
  Ops scripts with `set -euo pipefail` and usage: `ops/backup.sh`, `ops/restore.sh`,
  `ops/healthcheck.sh`, `ops/db-roles-test.sh` (least privilege + password policy proof).

## [0.1.0] - 2026-12-18

### Added
- CD: on merge to `main` the image is built and pushed with the git-SHA tag (keyless WIF auth),
  then deployed to k3s through an IAP tunnel and smoke-tested. Release on tag `v*`: the same image
  gets the semver tag and is deployed to the `prod` GitHub Environment after manual approval.
  One-click rollback workflow (`ops/rollback.sh`), `ops/smoke-test.sh`.
- Kubernetes manifests (`k8s/`): External Secrets Operator (k3s HelmChart) + ClusterSecretStore
  for GCP Secret Manager; MySQL 8.4 StatefulSet with PVC on the private agent node, roles
  admin/app_rw/app_ro/backup and validate_password (14, no symbol); app Deployment (2 replicas,
  probes, limits, non-root, read-only FS), Service, Traefik Ingress, HPA at 70 % CPU, PDB,
  NetworkPolicy for MySQL. `ops/deploy.sh` (auto rollback), `ops/build-push.sh`.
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
