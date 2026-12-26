#!/usr/bin/env bash
set -euo pipefail

echo "--- [03] Applying light OS branding ---"

OS_RELEASE="/usr/lib/os-release"
IMAGE_NAME="${IMAGE_NAME:-cosmically-bazzite-dx}"
IMAGE_VARIANT="${IMAGE_VARIANT:-desktop}"

if [[ ! -f "${OS_RELEASE}" ]]; then
    echo "ERROR: ${OS_RELEASE} not found." >&2
    exit 1
fi

if [[ "${IMAGE_VARIANT}" == "nvidia" ]]; then
    PRETTY_NAME="Cosmically Bazzite DX (NVIDIA)"
    VARIANT="COSMIC DX NVIDIA"
    VARIANT_ID="cosmic-dx-nvidia"
else
    PRETTY_NAME="Cosmically Bazzite DX"
    VARIANT="COSMIC DX"
    VARIANT_ID="cosmic-dx"
fi

set_os_release_key() {
    local key="$1"
    local val="$2"
    if grep -qE "^${key}=" "${OS_RELEASE}"; then
        sed -i "s|^${key}=.*|${key}=${val}|" "${OS_RELEASE}"
    else
        printf '%s=%s\n' "${key}" "${val}" >> "${OS_RELEASE}"
    fi
}

# Keep ID=bazzite and ID_LIKE=fedora intact for upstream Bazzite script compatibility.
set_os_release_key "PRETTY_NAME" "\"${PRETTY_NAME}\""
set_os_release_key "VARIANT" "\"${VARIANT}\""
set_os_release_key "VARIANT_ID" "\"${VARIANT_ID}\""
set_os_release_key "IMAGE_ID" "\"${IMAGE_NAME}\""

echo "Updated ${OS_RELEASE}:"
grep -E '^(ID|ID_LIKE|PRETTY_NAME|VARIANT|VARIANT_ID|IMAGE_ID|VERSION_ID|OSTREE_VERSION)=' "${OS_RELEASE}" || true

echo "--- [03] Branding complete ---"
