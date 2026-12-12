#!/usr/bin/env bash
set -euo pipefail

# Builds (and optionally pushes) the self-hosted `production` target of the
# paperclip image, tagged with the current commit's short SHA and `latest`.
# Used both for local builds and by azure-pipelines.yml, so the tag a
# developer gets locally always matches what the pipeline publishes.
#
# Usage:
#   ./scripts/docker-build-acr.sh          # build only
#   ./scripts/docker-build-acr.sh --push   # build and push (requires prior
#                                           # `docker login`/`az acr login`)

cd "$(dirname "${BASH_SOURCE[0]}")/.."

IMAGE="${PAPERCLIP_ACR_IMAGE:-transit9os.azurecr.io/paperclip}"
SHORT_SHA="$(git rev-parse --short HEAD)"
# PAPERCLIP_BUILD_COMMIT (server/src/build-commit.ts) requires a full 40-char
# SHA -- the short one above is only for the image tag.
FULL_SHA="$(git rev-parse HEAD)"

docker build --target production \
  --build-arg PAPERCLIP_BUILD_COMMIT="${FULL_SHA}" \
  -t "${IMAGE}:${SHORT_SHA}" \
  -t "${IMAGE}:latest" \
  .

echo "Built ${IMAGE}:${SHORT_SHA} (also tagged latest)"

if [ "${1:-}" = "--push" ]; then
  docker push "${IMAGE}:${SHORT_SHA}"
  docker push "${IMAGE}:latest"
fi
