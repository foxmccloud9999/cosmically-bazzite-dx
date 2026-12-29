#!/usr/bin/env bash
set -euo pipefail

if (( $# < 2 || $# > 3 )); then
    echo "Usage: $0 <raw-image> <out-image> [max-layers]" >&2
    exit 1
fi

RAW_IMAGE="$1"
OUT_IMAGE="$2"
MAX_LAYERS="${3:-256}"
CHUNKAH_IMAGE="${CHUNKAH_IMAGE:-quay.io/coreos/chunkah:latest@sha256:8b56578258d1d10d3e1c7b0f71a4d05317c5fde331c4f483576a1b60e65f0cea}"

echo "=== Rechunking ${RAW_IMAGE} -> ${OUT_IMAGE} (max_layers=${MAX_LAYERS}) ==="

echo "--- [rechunk 1/6] Scrubbing /run and /tmp inside raw image ---"
buildah unshare bash -euo pipefail -c '
    container="$(buildah from --pull=never "$1")"
    trap "buildah rm \"${container}\" >/dev/null 2>&1 || true" EXIT
    mnt="$(buildah mount "${container}")"
    rm -rf "${mnt}"/run/.* "${mnt}"/run/* "${mnt}"/tmp/.* "${mnt}"/tmp/* 2>/dev/null || true
    buildah umount "${container}"
    buildah commit --identity-label=false --rm "${container}" "$1"
    trap - EXIT
' bash "${RAW_IMAGE}"

echo "--- [rechunk 2/6] Reading kernel and image versions from raw image ---"
KVER="$(podman run --rm "${RAW_IMAGE}" rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core)"
IMG_VER="$(podman run --rm "${RAW_IMAGE}" sh -c "sed -n 's/^OSTREE_VERSION=//p' /usr/lib/os-release | tr -d \"'\\\"\" | head -n 1")"
echo "kernel-core=${KVER}"
echo "image-version=${IMG_VER}"

echo "--- [rechunk 3/6] Pulling and verifying chunkah image ---"
podman pull "${CHUNKAH_IMAGE}"
CHUNKAH_REF="$(podman image inspect --format '{{index .RepoDigests 0}}' "${CHUNKAH_IMAGE}")"
if command -v cosign >/dev/null 2>&1; then
    verify_args=(
        --certificate-oidc-issuer https://token.actions.githubusercontent.com
        --certificate-identity-regexp '^https://github\.com/coreos/chunkah/'
    )
    if cosign verify --help 2>&1 | grep -q -- '--new-bundle-format'; then
        verify_args+=(--new-bundle-format)
    fi
    echo "Verifying ${CHUNKAH_REF}..."
    cosign verify "${verify_args[@]}" "${CHUNKAH_REF}"
else
    echo "cosign not installed locally; skipping chunkah image signature verification."
fi

# Use RUNNER_TEMP on GitHub Actions because /tmp sits on a smaller partition.
SCRATCH_BASE="${RUNNER_TEMP:-/var/tmp}"
WORK_DIR="$(mktemp -d "${SCRATCH_BASE}/rechunk-XXXXXX")"
cleanup() {
    rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

echo "--- [rechunk 4/6] Running chunkah build ---"
podman image inspect "${RAW_IMAGE}" > "${WORK_DIR}/chunkah-config.json"

version_label_args=()
if [[ -n "${IMG_VER}" ]]; then
    version_label_args=(--label "org.opencontainers.image.version=${IMG_VER}")
fi

podman run --rm --pull=never \
    --mount="type=image,src=${RAW_IMAGE},target=/chunkah" \
    --volume "${WORK_DIR}/chunkah-config.json:/chunkah-config.json:ro" \
    --volume "${WORK_DIR}:/run/out" \
    "${CHUNKAH_IMAGE}" \
    build \
    --verbose \
    --max-layers "${MAX_LAYERS}" \
    --prune /sysroot/ \
    --prune /run/ \
    --label "ostree.linux=${KVER}" \
    "${version_label_args[@]}" \
    --label ostree.commit- \
    --label ostree.final-diffid- \
    --config /chunkah-config.json \
    --output oci:/run/out/chunked

echo "--- [rechunk 5/6] Replacing raw image with chunked OCI image ---"
podman rmi -f "${RAW_IMAGE}" || true

CHUNKED_ID="$(podman pull "oci:${WORK_DIR}/chunked" | tail -n 1)"
if [[ -z "${CHUNKED_ID}" ]]; then
    echo "ERROR: Failed to determine image ID after pulling chunked OCI output." >&2
    exit 1
fi
podman tag "${CHUNKED_ID}" "${OUT_IMAGE}"

echo "--- [rechunk 6/6] Verifying rechunked image ---"
LAYER_COUNT="$(podman image inspect --format '{{len .RootFS.Layers}}' "${OUT_IMAGE}")"
IMAGE_SIZE="$(podman images --format '{{.Size}}' "${OUT_IMAGE}" | head -n 1)"
echo "Rechunked ${OUT_IMAGE}: ${LAYER_COUNT} layers, ${IMAGE_SIZE}"

podman run --rm "${OUT_IMAGE}" bootc container lint --no-truncate
echo "=== Rechunk complete ==="
