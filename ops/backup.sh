#!/usr/bin/env bash
# MySQL backup -> Cloud Storage.
# Variant: backup_cron_utc = "52 4 * * *" (k8s/app/30-backup.yaml), backup_retention_days = 7
# (lifecycle rule on the bucket, infra/foundation). Objects: gs://$BUCKET/mysql/campus-<UTC>.sql.gz
set -euo pipefail

usage() {
  cat >&2 <<'TXT'
usage:
  backup.sh dump <out.sql.gz>   inside the CronJob (mysql image): mysqldump | gzip
  backup.sh upload <file>       inside the CronJob (app image): upload to gs://$BUCKET/mysql/
  backup.sh run                 laptop/CI (kubectl + gcloud): dump mysql-0 now and upload
env: MYSQL_HOST MYSQL_USER MYSQL_PASSWORD_FILE (dump), BUCKET (default dv-karim-assimov-2628-backups)
TXT
  exit 2
}

CMD="${1:-}"
BUCKET="${BUCKET:-dv-karim-assimov-2628-backups}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"

case "$CMD" in
  dump)
    [[ $# -eq 2 ]] || usage
    OUT="$2"
    : "${MYSQL_HOST:?}" "${MYSQL_USER:?}" "${MYSQL_PASSWORD_FILE:?}"
    CNF="$(mktemp)"
    trap 'rm -f "$CNF"' EXIT
    printf '[client]\nhost=%s\nuser=%s\npassword=%s\n' "$MYSQL_HOST" "$MYSQL_USER" "$(cat "$MYSQL_PASSWORD_FILE")" > "$CNF"
    # A brand-new pod may be refused for a few seconds until the NetworkPolicy controller has
    # programmed its IP (kube-router answers "connection refused"), so wait for MySQL first.
    for i in $(seq 1 24); do
      if mysqladmin --defaults-extra-file="$CNF" --connect-timeout=5 ping >/dev/null 2>&1; then break; fi
      [[ $i -eq 24 ]] && { echo "ERROR: MySQL at $MYSQL_HOST not reachable after 2 minutes" >&2; exit 1; }
      echo "waiting for MySQL ($i/24)..."
      sleep 5
    done
    mysqldump --defaults-extra-file="$CNF" --single-transaction --no-tablespaces --set-gtid-purged=OFF \
      campus | gzip -9 > "$OUT"
    gzip -t "$OUT"
    echo "dump ok: $OUT ($(wc -c < "$OUT") bytes)"
    ;;
  upload)
    [[ $# -eq 2 ]] || usage
    FILE="$2"
    [[ -s "$FILE" ]] || { echo "ERROR: $FILE missing or empty" >&2; exit 1; }
    python3 - "$BUCKET" "mysql/$(basename "$FILE")" "$FILE" <<'PY'
import sys
from google.cloud import storage  # credentials: the node's service account (metadata server)
bucket, name, path = sys.argv[1:4]
storage.Client().bucket(bucket).blob(name).upload_from_filename(path)
print(f"uploaded gs://{bucket}/{name}")
PY
    ;;
  run)
    [[ $# -eq 1 ]] || usage
    OUT="/tmp/campus-$STAMP.sql.gz"
    kubectl -n helpdesk exec mysql-0 -c mysql -- bash -c \
      'mysqldump --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/mysql/root)") --single-transaction --no-tablespaces --set-gtid-purged=OFF campus' |
      gzip -9 > "$OUT"
    gzip -t "$OUT"
    gcloud storage cp "$OUT" "gs://$BUCKET/mysql/$(basename "$OUT")"
    rm -f "$OUT"
    echo "backup ok: gs://$BUCKET/mysql/$(basename "$OUT")"
    ;;
  *) usage ;;
esac
