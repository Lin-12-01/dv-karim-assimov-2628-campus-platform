#!/usr/bin/env bash
# Restore the campus database from a backup in Cloud Storage into mysql-0.
#   ./ops/restore.sh            -> newest object in gs://$BUCKET/mysql/
#   ./ops/restore.sh gs://dv-karim-assimov-2628-backups/mysql/campus-20261218T045200Z.sql.gz
# The dump contains DROP TABLE IF EXISTS + CREATE + INSERT, so the table is replaced as a whole.
set -euo pipefail
usage() { echo "usage: $0 [gs://…/campus-<UTC>.sql.gz | latest]" >&2; exit 2; }
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage
BUCKET="${BUCKET:-dv-karim-assimov-2628-backups}"
OBJ="${1:-latest}"
if [[ "$OBJ" == "latest" ]]; then
  OBJ="$(gcloud storage ls "gs://$BUCKET/mysql/" | sort | tail -1)"
  [[ -n "$OBJ" ]] || { echo "ERROR: no backups in gs://$BUCKET/mysql/" >&2; exit 1; }
fi
echo "restoring $OBJ -> mysql-0/campus"
gcloud storage cat "$OBJ" | gunzip | kubectl -n helpdesk exec -i mysql-0 -c mysql -- bash -c \
  'mysql --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/mysql/root)") campus'
ROWS="$(kubectl -n helpdesk exec mysql-0 -c mysql -- bash -c \
  'mysql --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/mysql/root)") -N -e "SELECT COUNT(*) FROM campus.items"')"
echo "restore ok: campus.items has $ROWS rows"
