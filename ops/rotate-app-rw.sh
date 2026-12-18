#!/usr/bin/env bash
# Rotate the app_rw MySQL password with zero downtime:
# 1) new random password  2) MySQL: ALTER USER … RETAIN CURRENT PASSWORD (old + new both valid)
# 3) new version in GCP Secret Manager  4) force External Secrets sync -> Kubernetes Secret updated
# 5) rolling restart of the app (reads DB_PASSWORD_FILE at start)  6) DISCARD OLD PASSWORD.
# The password is never printed. Output -> docs/evidence/rotation.txt
set -euo pipefail
usage() { echo "usage: $0   (no arguments)" >&2; exit 2; }
[[ $# -eq 0 ]] || usage
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec > >(tee "$ROOT/docs/evidence/rotation.txt") 2>&1
PROJECT=dv-karim-assimov-2628
SECRET=$PROJECT-mysql-app-rw
NS=helpdesk
root_sql() {
  kubectl -n $NS exec -i mysql-0 -c mysql -- bash -c \
    'mysql --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/mysql/root)")'
}
NEW="$(python3 -c 'import secrets,string
a=string.ascii_letters+string.digits
while True:
    p="".join(secrets.choice(a) for _ in range(24))
    if any(c.isupper() for c in p) and any(c.islower() for c in p) and sum(c.isdigit() for c in p)>=2: print(p,end=""); break')"

echo "== $(date -u +%FT%TZ) secret versions before"
gcloud secrets versions list $SECRET --project $PROJECT --limit 3
OLD_HASH="$(kubectl -n $NS get secret helpdesk-app -o jsonpath='{.data.db-password}' | sha256sum | cut -c1-12)"
echo "k8s secret hash before: $OLD_HASH"

echo "== 1. MySQL: new password, old one still valid (dual password)"
printf "ALTER USER 'app_rw'@'10.42.%%' IDENTIFIED BY '%s' RETAIN CURRENT PASSWORD;\n" "$NEW" | root_sql

echo "== 2. Secret Manager: add version"
printf '%s' "$NEW" | gcloud secrets versions add $SECRET --project $PROJECT --data-file=-

echo "== 3. External Secrets: force sync"
kubectl -n $NS annotate externalsecret helpdesk-app force-sync="$(date +%s)" --overwrite
for _ in $(seq 1 30); do
  NEW_HASH="$(kubectl -n $NS get secret helpdesk-app -o jsonpath='{.data.db-password}' | sha256sum | cut -c1-12)"
  [[ "$NEW_HASH" != "$OLD_HASH" ]] && break
  sleep 2
done
echo "k8s secret hash after:  $NEW_HASH"
[[ "$NEW_HASH" != "$OLD_HASH" ]] || { echo "ERROR: Kubernetes Secret not updated" >&2; exit 1; }

echo "== 4. rolling restart of the app"
kubectl -n $NS rollout restart deploy/helpdesk
kubectl -n $NS rollout status deploy/helpdesk --timeout=300s

echo "== 5. app works with the NEW password"
"$ROOT/ops/healthcheck.sh"

echo "== 6. drop the old password"
echo "ALTER USER 'app_rw'@'10.42.%' DISCARD OLD PASSWORD;" | root_sql
sleep 5
"$ROOT/ops/healthcheck.sh"
echo "== secret versions after"
gcloud secrets versions list $SECRET --project $PROJECT --limit 3
echo "RESULT: app_rw rotated, app still healthy"
