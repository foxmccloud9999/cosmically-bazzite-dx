#!/usr/bin/env bash
set -euo pipefail

echo "--- [02] Installing COSMIC desktop environment from official Fedora repos ---"

# Install the official Fedora COSMIC desktop package group.
# Using the 'cosmic-desktop' group (rather than the full 'cosmic-desktop-environment'
# environment group) avoids pulling in Fedora wireplumber/bluez-cups/firefox packages
# that conflict with Bazzite DX's Terra packages and codecs.
# Exclude cosmic-store so Bazzite's Bazaar remains the single software store
# (matching upstream Bazzite on KDE and GNOME), and exclude plasma-breeze-qt6
# (a weak dep that otherwise pulls back kf6-frameworkintegration and kf6-knewstuff).
dnf5 group install -y --setopt=install_weak_deps=True --exclude=cosmic-store,plasma-breeze-qt6,plasma-breeze-common cosmic-desktop

# Ensure essential COSMIC greeter, portal, and GVFS plumbing are present.
# Note: Fedora 45's cosmic-desktop group installs pam_oo7 as COSMIC's native
# Secret Service provider/PAM module, so we intentionally avoid installing
# gnome-keyring alongside it to prevent competing org.freedesktop.secrets providers.
PLUMBING_PACKAGES=(
    cosmic-greeter
    xdg-desktop-portal-cosmic
    xdg-desktop-portal-gtk
    gvfs
    gvfs-mtp
    gvfs-smb
    gvfs-fuse
    libnotify
    conky
    wlopm
)

INCUS_PACKAGES=(
    incus
    incus-agent
    incus-tools
    lxc
)

dnf5 install -y "${PLUMBING_PACKAGES[@]}" "${INCUS_PACKAGES[@]}"

# Install upstream pop-os/cosmic-theme-bundles (COSMIC 1.12 built-in themes,
# wallpapers, and Universe icon themes) since Fedora 45 has not packaged it yet.
THEME_BUNDLES_COMMIT="c5eb213bb254737c3136c68a6dc32c64269e8c29"
THEME_BUNDLES_MTIME="2026-12-10T16:14:16Z"
THEME_BUNDLES_URL="https://github.com/pop-os/cosmic-theme-bundles/archive/${THEME_BUNDLES_COMMIT}.tar.gz"
THEME_BUNDLES_TMP="$(mktemp -d)"
echo "Installing pop-os/cosmic-theme-bundles (${THEME_BUNDLES_COMMIT})..."
curl -fsSL "${THEME_BUNDLES_URL}" | tar -xz -C "${THEME_BUNDLES_TMP}" --strip-components=1
COSMIC_BUNDLE_PATHS=("/usr/share/backgrounds/cosmic")
(
    cd "${THEME_BUNDLES_TMP}/resources/default_schema"
    find * -type f -exec install -Dm0644 '{}' '/usr/share/cosmic/{}' \;
)
while IFS= read -r -d '' entry; do
    COSMIC_BUNDLE_PATHS+=("/usr/share/cosmic/${entry}")
done < <(find "${THEME_BUNDLES_TMP}/resources/default_schema" -mindepth 1 -maxdepth 1 -printf '%f\0' | sort -z)
(
    cd "${THEME_BUNDLES_TMP}/resources/backgrounds"
    while IFS= read -r -d '' rel; do
        if head -n 1 "${rel}" | grep -q '^version https://git-lfs\.github\.com/spec/v1$'; then
            expected_sha="$(sed -n 's/^oid sha256://p' "${rel}")"
            if [[ -z "${expected_sha}" ]]; then
                echo "ERROR: Missing sha256 in LFS pointer ${rel}" >&2
                exit 1
            fi
            tmp_out="$(mktemp)"
            curl -fsSL \
                "https://media.githubusercontent.com/media/pop-os/cosmic-theme-bundles/${THEME_BUNDLES_COMMIT}/resources/backgrounds/${rel}" \
                -o "${tmp_out}"
            echo "${expected_sha}  ${tmp_out}" | sha256sum -c -
            install -Dm0644 "${tmp_out}" "/usr/share/backgrounds/cosmic/${rel}"
            rm -f "${tmp_out}"
        else
            install -Dm0644 "${rel}" "/usr/share/backgrounds/cosmic/${rel}"
        fi
    done < <(find . -type f -printf '%P\0' | sort -z)
)
(
    cd "${THEME_BUNDLES_TMP}/resources/icons"
    find * -type f -exec install -Dm0644 '{}' '/usr/share/icons/{}' \;
)
while IFS= read -r -d '' entry; do
    COSMIC_BUNDLE_PATHS+=("/usr/share/icons/${entry}")
done < <(find "${THEME_BUNDLES_TMP}/resources/icons" -mindepth 1 -maxdepth 1 -printf '%f\0' | sort -z)

# Normalize mtimes and isolate static theme bundles/wallpapers into their own
# chunkah xattr component so they do not invalidate Bazzite's ~350 MiB
# xattr/bazzite-wallpapers layer or bloat chunkah/unclaimed.
for bundle_path in "${COSMIC_BUNDLE_PATHS[@]}"; do
    case "${bundle_path}" in
        /usr/share/backgrounds|/usr/share/cosmic|/usr/share/icons)
            echo "ERROR: Refusing to tag shared parent directory: ${bundle_path}" >&2
            exit 1
            ;;
    esac
done
find "${COSMIC_BUNDLE_PATHS[@]}" -exec touch -h -d "${THEME_BUNDLES_MTIME}" {} +
find "${COSMIC_BUNDLE_PATHS[@]}" -exec setfattr -h -n user.component -v "cosmic-theme-bundles" {} +
setfattr -h -n user.update-interval -v "365" /usr/share/backgrounds/cosmic
rm -rf "${THEME_BUNDLES_TMP}"

# Fix Fedora 45's cosmic-bg default RON config (typo `filter_by_theme: #true,`)
# and point it at the installed system76-cosmic-dark.png wallpaper.
COSMIC_BG_DEFAULT="/usr/share/cosmic/com.system76.CosmicBackground/v1/all"
if [[ ! -f "${COSMIC_BG_DEFAULT}" ]]; then
    echo "ERROR: ${COSMIC_BG_DEFAULT} not found!" >&2
    exit 1
fi
sed -i \
    -e 's|filter_by_theme: #true,|filter_by_theme: true,|' \
    -e 's|source: Path(".*")|source: Path("/usr/share/backgrounds/cosmic/system76-cosmic-dark.png")|' \
    "${COSMIC_BG_DEFAULT}"
echo "Updated ${COSMIC_BG_DEFAULT}:"
cat "${COSMIC_BG_DEFAULT}"

# Patch COSMIC's default dock favorites after cosmic-applets is installed so the RPM
# cannot overwrite our edit. Replace COSMIC Store with Bazaar; keep org.mozilla.firefox
# (which matches the Flathub Flatpak ID preinstalled on first boot).
COSMIC_FAVORITES="/usr/share/cosmic/com.system76.CosmicAppList/v1/favorites"
if [[ ! -f "${COSMIC_FAVORITES}" ]]; then
    echo "ERROR: ${COSMIC_FAVORITES} not found!" >&2
    exit 1
fi
sed -i 's|"com\.system76\.CosmicStore"|"io.github.kolunmi.Bazaar"|g' "${COSMIC_FAVORITES}"
echo "Updated ${COSMIC_FAVORITES}:"
cat "${COSMIC_FAVORITES}"

echo "Inspecting systemd units shipped by cosmic-greeter:"
rpm -ql cosmic-greeter | grep -E '\.service$' || true

# Configure display manager and graphical target.
for dm_unit in plasmalogin.service sddm.service; do
    if systemctl list-unit-files "${dm_unit}" >/dev/null 2>&1; then
        systemctl disable "${dm_unit}" || true
    fi
done

# Remove any stale display-manager.service symlink before enabling cosmic-greeter.
if [[ -L /etc/systemd/system/display-manager.service ]]; then
    target="$(readlink -f /etc/systemd/system/display-manager.service || true)"
    echo "Existing display-manager.service symlink target: ${target}"
    rm -f /etc/systemd/system/display-manager.service
fi

if systemctl list-unit-files cosmic-greeter.service >/dev/null 2>&1; then
    systemctl enable cosmic-greeter.service
elif systemctl list-unit-files greetd.service >/dev/null 2>&1; then
    systemctl enable greetd.service
else
    echo "ERROR: Neither cosmic-greeter.service nor greetd.service unit file found!" >&2
    exit 1
fi

if systemctl list-unit-files cosmic-greeter-daemon.service >/dev/null 2>&1; then
    systemctl enable cosmic-greeter-daemon.service
fi

systemctl enable cosmically-bazzite-flatpak-preinstall.service
for incus_unit in incus.socket incus-user.socket incus-workaround.service cosmically-bazzite-incus-subids.service; do
    if systemctl list-unit-files "${incus_unit}" >/dev/null 2>&1; then
        systemctl enable "${incus_unit}"
    fi
done
chmod 0755 /usr/libexec/cosmically-bazzite-update-notify
systemctl --global enable cosmically-bazzite-update-notify.timer cosmically-bazzite-update-notify.path
systemctl set-default graphical.target

echo "--- [02] COSMIC installation complete ---"
