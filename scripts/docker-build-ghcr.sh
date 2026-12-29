#!/usr/bin/env bash
set -euo pipefail

# Builds (and optionally pushes) the self-hosted `production` target of the
# paperclip image, tagged with the current commit's short SHA and `latest`.
# Used both for local builds and by .github/workflows/docker-transit9.yml, so
# the tag a developer gets locally always matches what the workflow publishes.
#
# Usage:
#   ./scripts/docker-build-ghcr.sh          # build only
#   ./scripts/docker-build-ghcr.sh --push   # build and push (requires prior
#                                            # `docker login ghcr.io`)

cd "$(dirname "${BASH_SOURCE[0]}")/.."

IMAGE="${PAPERCLIP_GHCR_IMAGE:-ghcr.io/rolandtritsch/paperclip}"
SHORT_SHA="$(git rev-parse --short HEAD)"
# PAPERCLIP_BUILD_COMMIT (server/src/build-commit.ts) requires a full 40-char
# SHA -- the short one above is only for the image tag.
FULL_SHA="$(git rev-parse HEAD)"

if [ "${1:-}" = "--push" ]; then
  # The docker-container driver runs BuildKit in its own container, which
  # supports --push (stream layers straight to the registry, skipping the
  # local "exporting to image" load a plain `docker build` always does) and
  # registry-backed layer caching, which the default "docker" driver does
  # not reliably support in the same build. A builder name scoped to this
  # script avoids colliding with any other builder on the same machine;
  # reuse it if a prior run on this same runner left it.
  docker buildx create --name paperclip-ci-builder --driver docker-container --bootstrap --use \
    2>/dev/null || docker buildx use paperclip-ci-builder

  # mode=min (the default) exports cache for layers reachable from this
  # single `--target production` build, which already covers the
  # expensive Runner build stages it depends on -- no need for mode=max's
  # larger, slower-to-push cache blob when there's only one build target.
  docker buildx build --target production \
    --build-arg PAPERCLIP_BUILD_COMMIT="${FULL_SHA}" \
    -t "${IMAGE}:${SHORT_SHA}" \
    -t "${IMAGE}:latest" \
    --cache-to "type=registry,ref=${IMAGE}:buildcache" \
    --cache-from "type=registry,ref=${IMAGE}:buildcache" \
    --push \
    .

  echo "Built and pushed ${IMAGE}:${SHORT_SHA} (also tagged latest)"
else
  docker build --target production \
    --build-arg PAPERCLIP_BUILD_COMMIT="${FULL_SHA}" \
    -t "${IMAGE}:${SHORT_SHA}" \
    -t "${IMAGE}:latest" \
    .

  echo "Built ${IMAGE}:${SHORT_SHA} (also tagged latest, not pushed)"
fi
