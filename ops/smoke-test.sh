#!/usr/bin/env bash
# Smoke test through the public ingress: /readyz is 200 and /info reports the expected git SHA.
#   ./ops/smoke-test.sh [expected-git-sha]
set -euo pipefail
usage() { echo "usage: $0 [expected-git-sha]" >&2; exit 2; }
[[ "${1:-}" == "-h" ]] && usage
IP="$(gcloud compute addresses describe dv-karim-assimov-2628-ingress-ip --region europe-west1 --project dv-karim-assimov-2628 --format='value(address)')"
URL="http://tickets.$IP.sslip.io"
for i in $(seq 1 20); do
  if curl -fsS "$URL/readyz" >/dev/null; then break; fi
  [[ $i -eq 20 ]] && { echo "FAIL: $URL/readyz not ready" >&2; exit 1; }
  sleep 3
done
INFO="$(curl -fsS "$URL/info")"
echo "$INFO"
if [[ -n "${1:-}" ]]; then
  GOT="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["git_sha"])' <<<"$INFO")"
  [[ "$GOT" == "$1" ]] || { echo "FAIL: running git_sha=$GOT, expected $1" >&2; exit 1; }
fi
echo "smoke test OK: $URL"
