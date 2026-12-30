#!/usr/bin/env bash
set -euo pipefail

echo "--- [03] Applying light OS branding ---"

OS_RELEASE="/usr/lib/os-release"
IMAGE_INFO="/usr/share/ublue-os/image-info.json"
IMAGE_NAME="${IMAGE_NAME:-cosmically-bazzite-dx}"
IMAGE_VARIANT="${IMAGE_VARIANT:-desktop}"
IMAGE_VENDOR="${IMAGE_VENDOR:-foxmccloud9999}"
BASE_TAG="${BASE_TAG:-stable}"
BUILD_DATE="${BUILD_DATE:-$(date -u +%Y%m%d)}"
BUILD_RUN_NUMBER="${BUILD_RUN_NUMBER:-}"

if [[ ! -f "${OS_RELEASE}" ]]; then
    echo "ERROR: ${OS_RELEASE} not found." >&2
    exit 1
fi

FEDORA_VER="$(sed -n 's/^VERSION_ID=//p' "${OS_RELEASE}" | tr -d "\"'" | head -n 1)"
if [[ -n "${BUILD_RUN_NUMBER}" ]]; then
    IMG_VERSION="${FEDORA_VER}.${BUILD_DATE}.${BUILD_RUN_NUMBER}"
else
    IMG_VERSION="${FEDORA_VER}.${BUILD_DATE}"
fi
IMG_VERSION_PRETTY="${BASE_TAG^} (F${IMG_VERSION})"

if [[ "${IMAGE_VARIANT}" == "nvidia" ]]; then
    PRETTY_NAME="Cosmically Bazzite DX (NVIDIA) ${IMG_VERSION}"
    VARIANT="COSMIC DX NVIDIA"
    VARIANT_ID="cosmic-dx-nvidia"
else
    PRETTY_NAME="Cosmically Bazzite DX ${IMG_VERSION}"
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
# Embedding IMG_VERSION in PRETTY_NAME ensures GRUB BLS entries show distinct versions
# (ostree checks !strstr(PRETTY_NAME, deployment_version), so it never duplicates).
set_os_release_key "PRETTY_NAME" "\"${PRETTY_NAME}\""
set_os_release_key "VERSION" "\"${IMG_VERSION} (COSMIC)\""
set_os_release_key "VERSION_CODENAME" "\"COSMIC\""
set_os_release_key "VARIANT" "\"${VARIANT}\""
set_os_release_key "VARIANT_ID" "\"${VARIANT_ID}\""
set_os_release_key "IMAGE_ID" "\"${IMAGE_NAME}\""
set_os_release_key "OSTREE_VERSION" "'${IMG_VERSION}'"
set_os_release_key "BUILD_ID" "\"${IMG_VERSION_PRETTY}\""
set_os_release_key "BOOTLOADER_NAME" "\"${PRETTY_NAME}\""

echo "Updated ${OS_RELEASE}:"
grep -E '^(ID|ID_LIKE|PRETTY_NAME|VERSION|VERSION_CODENAME|VARIANT|VARIANT_ID|IMAGE_ID|VERSION_ID|OSTREE_VERSION|BUILD_ID|BOOTLOADER_NAME)=' "${OS_RELEASE}" || true

if [[ -f "${IMAGE_INFO}" ]]; then
    IMAGE_INFO_TMP="$(mktemp)"
    jq \
        --arg name "${IMAGE_NAME}" \
        --arg vendor "${IMAGE_VENDOR}" \
        --arg ref "ostree-image-signed:docker://ghcr.io/${IMAGE_VENDOR}/${IMAGE_NAME}" \
        --arg tag "${BASE_TAG}" \
        --arg ver "${IMG_VERSION}" \
        --arg ver_pretty "${IMG_VERSION_PRETTY}" \
        '."image-name" = $name
         | ."image-vendor" = $vendor
         | ."image-ref" = $ref
         | ."image-tag" = $tag
         | ."image-branch" = $tag
         | ."base-image-name" = "cosmic"
         | ."version" = $ver
         | ."version-pretty" = $ver_pretty' \
        "${IMAGE_INFO}" > "${IMAGE_INFO_TMP}"
    install -Dm0644 "${IMAGE_INFO_TMP}" "${IMAGE_INFO}"
    rm -f "${IMAGE_INFO_TMP}"
    echo "Updated ${IMAGE_INFO}:"
    cat "${IMAGE_INFO}"
else
    echo "ERROR: ${IMAGE_INFO} not found." >&2
    exit 1
fi

# Remove upstream handheld/KDE MOTD tips replaced by our COSMIC tip set.
rm -f \
    /usr/share/ublue-os/motd/tips/25-bazzite-deck.md \
    /usr/share/ublue-os/motd/tips/30-kde.md \
    /usr/share/ublue-os/motd/tips/sv/25-bazzite-deck.md

if [[ -f /usr/libexec/ublue-motd ]]; then
    chmod 0755 /usr/libexec/ublue-motd
fi

echo "--- [03] Branding complete ---"
