#!/usr/bin/env bash
# Proves least privilege + password policy inside MySQL (run with kubectl access).
# Connects FROM the mysql pod TO its own pod IP, so the source address is a pod IP (10.42.x)
# and the 'app_rw'@'10.42.%' / 'app_ro'@'10.42.%' accounts apply exactly like for the app.
set -euo pipefail
usage() { echo "usage: $0   (no arguments; needs kubectl to the cluster)" >&2; exit 2; }
[[ $# -eq 0 ]] || usage
NS=helpdesk
IP="$(kubectl -n "$NS" get pod mysql-0 -o jsonpath='{.status.podIP}')"

sql() { # sql <user> <secret-file|socket-root> <statement>  -> prints output, returns mysql exit code
  local user="$1" pw="$2" stmt="$3"
  if [[ "$pw" == "root" ]]; then
    kubectl -n "$NS" exec mysql-0 -c mysql -- bash -c \
      "mysql --defaults-extra-file=<(printf '[client]\nuser=root\npassword=%s\n' \"\$(cat /run/secrets/mysql/root)\") -e \"$stmt\"" 2>&1
  else
    kubectl -n "$NS" exec mysql-0 -c mysql -- bash -c \
      "mysql --defaults-extra-file=<(printf '[client]\nuser=$user\npassword=%s\n' \"\$(cat /run/secrets/mysql/$pw)\") -h $IP campus -e \"$stmt\"" 2>&1
  fi
}

fail=0
expect_ok()   { local out; if out="$(sql "$@")"; then echo "ok   [allowed] $1: $3"; else echo "FAIL [should work] $1: $3 -> $out"; fail=1; fi; }
expect_deny() { local code="$4" out; if out="$(sql "$1" "$2" "$3")"; then echo "FAIL [should be denied] $1: $3"; fail=1;
                elif [[ "$out" == *"$code"* ]]; then echo "ok   [denied $code] $1: $3"; else echo "FAIL $1: $3 -> $out"; fail=1; fi; }

echo "== grants"
sql root root "SHOW GRANTS FOR 'app_rw'@'10.42.%'; SHOW GRANTS FOR 'app_ro'@'10.42.%'; SHOW GRANTS FOR 'admin'@'localhost';" | grep -v Warning || true
echo "== least privilege"
expect_ok   app_ro app-ro "SELECT COUNT(*) FROM items"
expect_deny app_ro app-ro "INSERT INTO items (title, description, created_at) VALUES ('x', '', NOW())" "ERROR 1142"
expect_ok   app_rw app-rw "INSERT INTO items (title, description, priority, status, created_at) VALUES ('roles-test', '', 'low', 'open', NOW()); DELETE FROM items WHERE title = 'roles-test'"
expect_deny app_rw app-rw "DROP TABLE items" "ERROR 1142"
expect_deny app_rw app-rw "CREATE TABLE t_hack (id INT)" "ERROR 1142"
echo "== password policy (validate_password: length 14, no symbol required)"
sql root root "SHOW VARIABLES LIKE 'validate_password%';" | grep -v Warning || true
expect_deny root root "CREATE USER 'weak_demo'@'localhost' IDENTIFIED BY 'Short1Aa'" "ERROR 1819"
expect_deny root root "CREATE USER 'weak_demo'@'localhost' IDENTIFIED BY 'alllowercaseticket1'" "ERROR 1819"
expect_ok   root root "CREATE USER 'strong_demo'@'localhost' IDENTIFIED BY 'HelpdeskTicket2026'; DROP USER 'strong_demo'@'localhost'"

[[ $fail -eq 0 ]] && echo "ALL CHECKS PASSED" || { echo "SOME CHECKS FAILED"; exit 1; }
