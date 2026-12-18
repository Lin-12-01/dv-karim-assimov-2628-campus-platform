#!/usr/bin/env bash
# Build the image and push it to Artifact Registry tagged with the git SHA
# (and optionally a semver tag). Never "latest". Used by hand; CD does the same.
#   ./ops/build-push.sh [semver-tag]
set -euo pipefail
usage() { echo "usage: $0 [vX.Y.Z]" >&2; exit 2; }
[[ "${1:-}" == "-h" ]] && usage
PROJECT="dv-karim-assimov-2628"
REPO="europe-west1-docker.pkg.dev/$PROJECT/$PROJECT-images/helpdesk"
SHA="$(git rev-parse HEAD)"
gcloud auth configure-docker europe-west1-docker.pkg.dev --quiet >/dev/null
docker build -t "$REPO:$SHA" .
docker push "$REPO:$SHA"
if [[ -n "${1:-}" ]]; then
  docker tag "$REPO:$SHA" "$REPO:$1"
  docker push "$REPO:$1"
fi
docker image ls "$REPO:$SHA" --format 'size: {{.Size}}'
echo "pushed $REPO:$SHA ${1:+and $1}"
