#!/usr/bin/env bash
set -euo pipefail

# Builds (and optionally pushes) the `cloud` target of the paperclip image,
# tagged with the current commit's short SHA and `latest`. Used both for
# local builds and by azure-pipelines.yml, so the tag a developer gets
# locally always matches what the pipeline publishes.
#
# `cloud` (not `production`) so the `kubernetes` sandbox-provider plugin's
# dist/manifest.js is actually present in the image: SELF_HOSTED_AUTO_INSTALL_KEYS
# in server/src/services/bundled-plugins.ts has this instance auto-install
# "kubernetes" at boot, but bundled-plugins.ts's bundleManifestExists() check
# needs that dist/ to exist, and the `production` target ships every bundled
# sandbox-provider plugin as source only (see the "Cloud image variant"
# comment in Dockerfile). Without this, auto-install silently no-ops
# ("bundle not present; skipping") and no sandbox-driver environment can
# ever boot a real sandbox.
#
# Usage:
#   ./scripts/docker-build-acr.sh          # build only
#   ./scripts/docker-build-acr.sh --push   # build and push (requires prior
#                                           # `docker login`/`az acr login`)

cd "$(dirname "${BASH_SOURCE[0]}")/.."

IMAGE="${PAPERCLIP_ACR_IMAGE:-transit9os.azurecr.io/paperclip}"
CLOUD_BUNDLED_PLUGINS="${PAPERCLIP_CLOUD_BUNDLED_PLUGINS:-kubernetes}"
SHORT_SHA="$(git rev-parse --short HEAD)"
# PAPERCLIP_BUILD_COMMIT (server/src/build-commit.ts) requires a full 40-char
# SHA -- the short one above is only for the image tag.
FULL_SHA="$(git rev-parse HEAD)"

if [ "${1:-}" = "--push" ]; then
  # The docker-container driver runs BuildKit in its own container, which
  # supports --push (stream layers straight to the registry, skipping the
  # local "exporting to image" load a plain `docker build` always does --
  # that step was exhausting CI agents' 10 GB disk on this multi-stage
  # build) together with registry-backed layer caching, which the default
  # "docker" driver does not reliably support in the same build. A builder
  # name scoped to this script avoids colliding with any other builder on
  # the same machine; reuse it if a prior run on this same agent left it.
  docker buildx create --name paperclip-ci-builder --driver docker-container --bootstrap --use \
    2>/dev/null || docker buildx use paperclip-ci-builder

  # mode=min (the default) exports cache for layers reachable from this
  # single `--target cloud` build, which already covers the expensive
  # Runner build stages it depends on -- no need for mode=max's larger,
  # slower-to-push cache blob when there's only one build target.
  docker buildx build --target cloud \
    --build-arg PAPERCLIP_BUILD_COMMIT="${FULL_SHA}" \
    --build-arg CLOUD_BUNDLED_PLUGINS="${CLOUD_BUNDLED_PLUGINS}" \
    -t "${IMAGE}:${SHORT_SHA}" \
    -t "${IMAGE}:latest" \
    --cache-to "type=registry,ref=${IMAGE}:buildcache" \
    --cache-from "type=registry,ref=${IMAGE}:buildcache" \
    --push \
    .

  echo "Built and pushed ${IMAGE}:${SHORT_SHA} (also tagged latest)"
else
  docker build --target cloud \
    --build-arg PAPERCLIP_BUILD_COMMIT="${FULL_SHA}" \
    --build-arg CLOUD_BUNDLED_PLUGINS="${CLOUD_BUNDLED_PLUGINS}" \
    -t "${IMAGE}:${SHORT_SHA}" \
    -t "${IMAGE}:latest" \
    .

  echo "Built ${IMAGE}:${SHORT_SHA} (also tagged latest, not pushed)"
fi
