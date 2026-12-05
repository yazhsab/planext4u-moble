#!/usr/bin/env bash
set -euo pipefail
p4u_source=$(cd -- "$(dirname -- "$0")/.." && pwd)
p4u_output=${1:?Provide an absolute output directory for review}
p4u_mode=${2:---update-goldens}
if [[ "$p4u_mode" != "--update-goldens" && "$p4u_mode" != "--check" ]]; then
  printf 'Use --update-goldens or --check\n' >&2
  exit 2
fi
mkdir -p "$p4u_output"
docker --context "${DOCKER_CONTEXT:-colima-p4u-validation}" run --rm --platform linux/amd64 \
  --mount "type=bind,src=$p4u_source,dst=/source,readonly" \
  --mount "type=bind,src=$p4u_output,dst=/results" \
  --env CI=true --env FLUTTER_SUPPRESS_ANALYTICS=true --env "P4U_GOLDEN_MODE=$p4u_mode" \
  ghcr.io/cirruslabs/flutter@sha256:483b84dde87b1798adbc5e2582b353c9b0e620e9a89464380133d8e30ad9f7c4 \
  bash -c '
    set -euo pipefail
    mkdir -p /tmp/p4u-visuals
    tar -C /source --exclude=".git" --exclude=".dart_tool" --exclude="build" --exclude="Pods" --exclude=".gradle" --exclude="failures" -cf - . | tar -C /tmp/p4u-visuals -xf -
    flutter --version > /results/linux-toolchain.txt
    cd /tmp/p4u-visuals
    flutter pub get --enforce-lockfile > /results/linux-pub.log 2>&1
    cd packages/design_system
    if [ "$P4U_GOLDEN_MODE" = "--check" ]; then
      flutter test > /results/linux-visual-tests.log 2>&1
    else
      flutter test --update-goldens > /results/linux-visual-tests.log 2>&1
    fi
    cp test/goldens/catalogue_linux_*.png test/goldens/marketplace_linux_*.png /results/
  '
printf 'Linux visual validation (%s) completed in %s\n' "$p4u_mode" "$p4u_output"
