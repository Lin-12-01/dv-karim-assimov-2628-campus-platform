#!/usr/bin/env bash
# Fill the Secret Manager placeholders created by Terraform (foundation layer).
# Values are generated here and piped straight into Secret Manager: they are never
# printed, never written to disk, never in git or Terraform state.
# Idempotent: a secret that already has a version is left alone.
set -euo pipefail

usage() {
  echo "usage: $0 [project-id]          (default: dv-karim-assimov-2628)" >&2
  echo "       sets k3s-token, mysql-{root,admin,app-rw,app-ro,backup}, app-secret-key, grafana-admin" >&2
  exit 2
}
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage
PROJECT="${1:-dv-karim-assimov-2628}"
PREFIX="dv-karim-assimov-2628"

# 24-char password: upper + lower + digit, no symbols (variant: min 14, symbol not required;
# also safe inside URLs/YAML). Meets MySQL validate_password with special_char_count=0.
gen_password() {
  python3 - <<'PY'
import secrets, string
alphabet = string.ascii_letters + string.digits
while True:
    p = "".join(secrets.choice(alphabet) for _ in range(24))
    if any(c.isupper() for c in p) and any(c.islower() for c in p) and sum(c.isdigit() for c in p) >= 2:
        print(p, end="")
        break
PY
}
gen_token() { python3 -c 'import secrets; print(secrets.token_urlsafe(48), end="")'; }

has_version() {
  [[ -n "$(gcloud secrets versions list "$1" --project "$PROJECT" --filter='state=ENABLED' --limit 1 --format='value(name)' 2>/dev/null)" ]]
}

set_secret() { # set_secret <short-name> <generator>
  local name="$PREFIX-$1"
  if has_version "$name"; then
    echo "skip  $name (already has a version)"
  else
    "$2" | gcloud secrets versions add "$name" --project "$PROJECT" --data-file=- >/dev/null
    echo "set   $name"
  fi
}

set_secret k3s-token gen_token
set_secret mysql-root gen_password
set_secret mysql-admin gen_password
set_secret mysql-app-rw gen_password
set_secret mysql-app-ro gen_password
set_secret mysql-backup gen_password
set_secret app-secret-key gen_token
set_secret grafana-admin gen_password
echo "OK. kubeconfig is published by the k3s server itself on first boot."
