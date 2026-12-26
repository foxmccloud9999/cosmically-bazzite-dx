#!/usr/bin/env bash
set -euo pipefail

echo "=== cosmically-bazzite-dx build starting ==="
echo "IMAGE_NAME=${IMAGE_NAME:-cosmically-bazzite-dx}"
echo "IMAGE_VARIANT=${IMAGE_VARIANT:-desktop}"

/ctx/build_files/01-strip-kde.sh
/ctx/build_files/02-install-cosmic.sh
/ctx/build_files/03-branding.sh
/ctx/build_files/04-verify-and-cleanup.sh

echo "=== cosmically-bazzite-dx build complete ==="
