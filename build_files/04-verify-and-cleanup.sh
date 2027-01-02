#!/usr/bin/env bash
set -euo pipefail

echo "--- [04] Running guardrails, cleanup, and bootc lint ---"

FAIL=0

assert_installed() {
    local pkg="$1"
    if ! rpm -q "${pkg}" >/dev/null 2>&1; then
        echo "ASSERT FAILED: Required package is NOT installed: ${pkg}" >&2
        FAIL=1
    fi
}

assert_any_installed() {
    local pkg
    for pkg in "$@"; do
        if rpm -q "${pkg}" >/dev/null 2>&1; then
            return 0
        fi
    done
    echo "ASSERT FAILED: None of the required packages are installed: $*" >&2
    FAIL=1
}

assert_absent() {
    local pkg="$1"
    if rpm -q "${pkg}" >/dev/null 2>&1; then
        echo "ASSERT FAILED: Stripped KDE package is STILL installed: ${pkg}" >&2
        FAIL=1
    fi
}

echo "Checking required COSMIC & desktop plumbing packages..."
REQUIRED_COSMIC=(
    cosmic-session
    cosmic-comp
    cosmic-greeter
    cosmic-panel
    cosmic-settings
    cosmic-files
    cosmic-term
    xdg-desktop-portal-cosmic
    xdg-desktop-portal-gtk
)
for pkg in "${REQUIRED_COSMIC[@]}"; do
    assert_installed "${pkg}"
done
# Fedora 45's cosmic-desktop group uses pam_oo7; allow gnome-keyring as fallback.
assert_any_installed pam_oo7 gnome-keyring

echo "Checking stripped KDE packages and excluded components are absent..."
STRIPPED_KDE=(
    plasma-workspace
    plasma-desktop
    kwin
    kwin-wayland
    plasma-login-manager
    sddm
    plasma-discover
    dolphin
    konsole
    xdg-desktop-portal-kde
    qt6-qtwebengine
    mariadb-server
    oxygen-cursor-themes
    kdebugsettings
    kjournald
    cosmic-store
    gamescope-session
    gamescope-session-steam
    gamescope-session-ogui-steam
    opengamepadui
    steamdeck-kde-presets
    steamdeck-dsp
    jupiter-fan-control
    jupiter-hw-support-btrfs
    kf6-kwallet
    kf6-kded
    kf6-ktexteditor
    kf6-baloo-file
    kunifiedpush
    ksystemstats
    libksysguard
    libkscreen
    kdesu
    krunner-bazaar
    knighttime
    oxygen-icon-theme
    vlc-libs
    mariadb
    qt6-qtpdf
)
for pkg in "${STRIPPED_KDE[@]}"; do
    assert_absent "${pkg}"
done

echo "Checking core Bazzite DX & system packages remain installed..."
REQUIRED_CORE=(
    steam
    flatpak
    podman
    distrobox
    pipewire
    NetworkManager
    just
    bazzite-updater
    bazzite-portal
    bazaar
    docker-ce
    qt6-qtwayland
    qt6ct
    cutecosmic-qt6
    accountsservice
    btrfs-assistant
    libnotify
    conky
    wlopm
    incus
    incus-agent
    incus-tools
    lxc
)
for pkg in "${REQUIRED_CORE[@]}"; do
    assert_installed "${pkg}"
done
# Bazzite ships Terra-packaged variants of these core components on Fedora 45+.
assert_any_installed gamescope terra-gamescope
assert_any_installed mangohud terra-mangohud
assert_any_installed wireplumber terra-wireplumber
assert_any_installed bluez terra-bluez

echo "Checking session files and display manager..."
if [[ ! -f /usr/share/wayland-sessions/cosmic.desktop ]]; then
    echo "ASSERT FAILED: /usr/share/wayland-sessions/cosmic.desktop is missing." >&2
    FAIL=1
fi

for f in /usr/share/wayland-sessions/plasma*.desktop \
         /usr/share/xsessions/plasma*.desktop \
         /usr/share/wayland-sessions/gamescope-session*.desktop; do
    if [[ -e "${f}" ]]; then
        echo "ASSERT FAILED: Leftover session file exists: ${f}" >&2
        FAIL=1
    fi
done

for f in /usr/share/applications/gamemode-nested.desktop \
         /usr/bin/gamemode-nested \
         /usr/bin/steamos-nested-desktop \
         /usr/bin/kde-ptyxis \
         /usr/share/applications/steam/steamos-nested-desktop/steamos-nested-desktop.desktop \
         /etc/xdg/autostart/baloo_file.desktop \
         /etc/xdg/autostart/org.kde.kunifiedpush-distributor.desktop \
         /usr/share/ublue-os/announcements/fcitx5-flatpak.msg.json \
         /usr/share/ublue-os/motd/tips/25-bazzite-deck.md \
         /usr/share/ublue-os/motd/tips/30-kde.md \
         /usr/share/ublue-os/motd/tips/sv/25-bazzite-deck.md; do
    if [[ -e "${f}" ]]; then
        echo "ASSERT FAILED: Removed file still exists: ${f}" >&2
        FAIL=1
    fi
done

for f in /usr/share/applications/org.kde.*.desktop; do
    if [[ -e "${f}" ]]; then
        echo "ASSERT FAILED: Leftover KDE desktop entry exists: ${f}" >&2
        FAIL=1
    fi
done

if [[ ! -e /etc/systemd/system/display-manager.service ]]; then
    echo "ASSERT FAILED: /etc/systemd/system/display-manager.service does not exist." >&2
    FAIL=1
else
    dm_target="$(readlink -f /etc/systemd/system/display-manager.service)"
    echo "display-manager.service -> ${dm_target}"
    case "${dm_target}" in
        *cosmic-greeter.service|*greetd.service)
            ;;
        *)
            echo "ASSERT FAILED: display-manager.service points to unexpected target: ${dm_target}" >&2
            FAIL=1
            ;;
    esac
fi

echo "Checking COSMIC dock favorites and Flatpak preinstall wiring..."
COSMIC_FAVORITES="/usr/share/cosmic/com.system76.CosmicAppList/v1/favorites"
if [[ ! -f "${COSMIC_FAVORITES}" ]]; then
    echo "ASSERT FAILED: ${COSMIC_FAVORITES} is missing." >&2
    FAIL=1
else
    if ! grep -q '"io\.github\.kolunmi\.Bazaar"' "${COSMIC_FAVORITES}"; then
        echo "ASSERT FAILED: ${COSMIC_FAVORITES} does not pin io.github.kolunmi.Bazaar." >&2
        FAIL=1
    fi
    if ! grep -q '"org\.mozilla\.firefox"' "${COSMIC_FAVORITES}"; then
        echo "ASSERT FAILED: ${COSMIC_FAVORITES} does not pin org.mozilla.firefox." >&2
        FAIL=1
    fi
    if grep -q '"com\.system76\.CosmicStore"' "${COSMIC_FAVORITES}"; then
        echo "ASSERT FAILED: ${COSMIC_FAVORITES} still pins com.system76.CosmicStore." >&2
        FAIL=1
    fi
fi

if [[ ! -f /usr/share/flatpak/preinstall.d/10-cosmically-bazzite-dx.preinstall ]]; then
    echo "ASSERT FAILED: /usr/share/flatpak/preinstall.d/10-cosmically-bazzite-dx.preinstall is missing." >&2
    FAIL=1
fi

if [[ ! -L /etc/systemd/system/multi-user.target.wants/cosmically-bazzite-flatpak-preinstall.service ]]; then
    echo "ASSERT FAILED: cosmically-bazzite-flatpak-preinstall.service is not enabled." >&2
    FAIL=1
fi

echo "Checking COSMIC wallpapers, theme bundles, and default xkb_config..."
COSMIC_BG_DEFAULT="/usr/share/cosmic/com.system76.CosmicBackground/v1/all"
if [[ ! -f "${COSMIC_BG_DEFAULT}" ]]; then
    echo "ASSERT FAILED: ${COSMIC_BG_DEFAULT} is missing." >&2
    FAIL=1
else
    if grep -q '#true' "${COSMIC_BG_DEFAULT}"; then
        echo "ASSERT FAILED: ${COSMIC_BG_DEFAULT} still contains invalid RON '#true'." >&2
        FAIL=1
    fi
    if ! grep -q '/usr/share/backgrounds/cosmic/system76-cosmic-dark\.png' "${COSMIC_BG_DEFAULT}"; then
        echo "ASSERT FAILED: ${COSMIC_BG_DEFAULT} does not reference system76-cosmic-dark.png." >&2
        FAIL=1
    fi
fi

for wp in /usr/share/backgrounds/cosmic/system76-cosmic-dark.png \
          /usr/share/backgrounds/cosmic/system76-cosmic-light.png; do
    if [[ ! -f "${wp}" ]]; then
        echo "ASSERT FAILED: Missing wallpaper: ${wp}" >&2
        FAIL=1
    elif (( $(stat -c%s "${wp}") <= 100000 )); then
        echo "ASSERT FAILED: Wallpaper appears to be a stub or LFS pointer: ${wp}" >&2
        FAIL=1
    fi
done

if grep -rq '^version https://git-lfs\.github\.com/spec/v1' /usr/share/backgrounds/cosmic; then
    echo "ASSERT FAILED: Found unresolved Git LFS pointer file(s) in /usr/share/backgrounds/cosmic." >&2
    FAIL=1
fi

if [[ ! -d /usr/share/cosmic/com.system76.CosmicThemeBundle.cosmic-dark.Package ]]; then
    echo "ASSERT FAILED: Missing built-in COSMIC dark theme bundle." >&2
    FAIL=1
fi
if command -v getfattr >/dev/null 2>&1; then
    wp_component="$(getfattr --only-values -n user.component /usr/share/backgrounds/cosmic 2>/dev/null || true)"
    if [[ "${wp_component}" != "cosmic-theme-bundles" ]]; then
        echo "ASSERT FAILED: Expected user.component=cosmic-theme-bundles on /usr/share/backgrounds/cosmic, got '${wp_component}'." >&2
        FAIL=1
    fi
fi
bundle_count="$(find /usr/share/cosmic -maxdepth 1 -type d -name 'com.system76.CosmicThemeBundle.*.Package' | wc -l)"
if (( bundle_count < 16 )); then
    echo "ASSERT FAILED: Expected at least 16 COSMIC theme bundles, found ${bundle_count}." >&2
    FAIL=1
fi

XKB_DEFAULT="/usr/share/cosmic/com.system76.CosmicComp/v1/xkb_config"
if [[ ! -f "${XKB_DEFAULT}" ]]; then
    echo "ASSERT FAILED: ${XKB_DEFAULT} is missing." >&2
    FAIL=1
elif ! grep -q 'layout: "us"' "${XKB_DEFAULT}"; then
    echo "ASSERT FAILED: ${XKB_DEFAULT} does not set layout: \"us\"." >&2
    FAIL=1
fi

echo "Checking os-release branding..."
if ! grep -q '^ID=bazzite$' /usr/lib/os-release; then
    echo "ASSERT FAILED: ID=bazzite is missing from /usr/lib/os-release" >&2
    FAIL=1
fi
if ! grep -q '^PRETTY_NAME="Cosmically Bazzite DX' /usr/lib/os-release; then
    echo "ASSERT FAILED: PRETTY_NAME does not start with 'Cosmically Bazzite DX'" >&2
    FAIL=1
fi

echo "Checking MOTD branding, tips, and image-info.json..."
EXPECTED_IMAGE_NAME="${IMAGE_NAME:-cosmically-bazzite-dx}"
if [[ ! -x /usr/libexec/ublue-motd ]]; then
    echo "ASSERT FAILED: /usr/libexec/ublue-motd is missing or not executable." >&2
    FAIL=1
fi
if [[ ! -f /usr/share/ublue-os/motd/tips/30-cosmic.md ]]; then
    echo "ASSERT FAILED: /usr/share/ublue-os/motd/tips/30-cosmic.md is missing." >&2
    FAIL=1
fi
if ! grep -q 'Welcome to Cosmically Bazzite' /usr/share/ublue-os/motd/template.md; then
    echo "ASSERT FAILED: MOTD template does not contain 'Welcome to Cosmically Bazzite'." >&2
    FAIL=1
fi
if grep -q 'issues\.bazzite\.gg' /usr/share/ublue-os/motd/template.md; then
    echo "ASSERT FAILED: MOTD template still contains upstream issues.bazzite.gg link." >&2
    FAIL=1
fi
if ! grep -q 'MOTD_OSTREE_VERSION' /usr/share/ublue-os/motd/template.md || ! grep -q 'MOTD_OSTREE_VERSION' /usr/share/ublue-os/motd/env.sh; then
    echo "ASSERT FAILED: MOTD_OSTREE_VERSION missing from MOTD template.md or env.sh." >&2
    FAIL=1
fi
if [[ ! -f /usr/share/ublue-os/image-info.json ]]; then
    echo "ASSERT FAILED: /usr/share/ublue-os/image-info.json is missing." >&2
    FAIL=1
else
    info_name="$(jq -r '."image-name" // empty' /usr/share/ublue-os/image-info.json)"
    info_base="$(jq -r '."base-image-name" // empty' /usr/share/ublue-os/image-info.json)"
    info_ref="$(jq -r '."image-ref" // empty' /usr/share/ublue-os/image-info.json)"
    if [[ "${info_name}" != "${EXPECTED_IMAGE_NAME}" ]]; then
        echo "ASSERT FAILED: image-info.json image-name='${info_name}', expected '${EXPECTED_IMAGE_NAME}'." >&2
        FAIL=1
    fi
    if [[ "${info_base}" != "cosmic" ]]; then
        echo "ASSERT FAILED: image-info.json base-image-name='${info_base}', expected 'cosmic'." >&2
        FAIL=1
    fi
    if [[ "${info_ref}" != *"ghcr.io/"*"${EXPECTED_IMAGE_NAME}" ]]; then
        echo "ASSERT FAILED: image-info.json image-ref='${info_ref}' does not reference ghcr.io/.../${EXPECTED_IMAGE_NAME}." >&2
        FAIL=1
    fi
    os_ostree_ver="$(sed -n 's/^OSTREE_VERSION=//p' /usr/lib/os-release | tr -d "\"'" | head -n 1)"
    info_ver="$(jq -r '.version // empty' /usr/share/ublue-os/image-info.json)"
    if [[ -z "${os_ostree_ver}" || "${os_ostree_ver}" != "${info_ver}" ]]; then
        echo "ASSERT FAILED: OSTREE_VERSION='${os_ostree_ver}' does not match image-info.json version='${info_ver}'." >&2
        FAIL=1
    fi
    if [[ -n "${os_ostree_ver}" ]] && ! grep -q "^PRETTY_NAME=\".*${os_ostree_ver}\"" /usr/lib/os-release; then
        echo "ASSERT FAILED: PRETTY_NAME does not include OSTREE_VERSION '${os_ostree_ver}' for GRUB entries." >&2
        FAIL=1
    fi
fi

if [[ ! -f /etc/profile.d/99-cosmic-home-pwd.sh ]]; then
    echo "ASSERT FAILED: /etc/profile.d/99-cosmic-home-pwd.sh is missing." >&2
    FAIL=1
fi

echo "Checking staged update notification wiring..."
if [[ ! -x /usr/libexec/cosmically-bazzite-update-notify ]]; then
    echo "ASSERT FAILED: /usr/libexec/cosmically-bazzite-update-notify is missing or not executable." >&2
    FAIL=1
fi
for u in service timer path; do
    if [[ ! -f "/usr/lib/systemd/user/cosmically-bazzite-update-notify.${u}" ]]; then
        echo "ASSERT FAILED: Missing user unit cosmically-bazzite-update-notify.${u}" >&2
        FAIL=1
    fi
done
for u in timer path; do
    if [[ ! -L "/etc/systemd/user/graphical-session.target.wants/cosmically-bazzite-update-notify.${u}" ]]; then
        echo "ASSERT FAILED: cosmically-bazzite-update-notify.${u} is not globally enabled." >&2
        FAIL=1
    fi
done

echo "Checking Incus systemd wiring..."
if [[ ! -f /usr/lib/systemd/system/cosmically-bazzite-incus-subids.service ]]; then
    echo "ASSERT FAILED: Missing /usr/lib/systemd/system/cosmically-bazzite-incus-subids.service" >&2
    FAIL=1
fi
if [[ ! -L /etc/systemd/system/multi-user.target.wants/cosmically-bazzite-incus-subids.service ]]; then
    echo "ASSERT FAILED: cosmically-bazzite-incus-subids.service is not enabled." >&2
    FAIL=1
fi
if [[ ! -L /etc/systemd/system/sockets.target.wants/incus.socket ]]; then
    echo "ASSERT FAILED: incus.socket is not enabled in sockets.target.wants." >&2
    FAIL=1
fi

if (( FAIL != 0 )); then
    echo "One or more guardrail assertions failed!" >&2
    exit 1
fi

echo "All guardrail assertions passed."

echo "Cleaning package manager caches and temp files..."
dnf5 clean all
find /tmp /var/tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} +
rm -rf /run/dnf \
       /run/selinux-policy \
       /var/log/dnf5.log \
       /var/cache/libdnf5 \
       /var/lib/dnf/repos \
       /var/cache/ldconfig/aux-cache

echo "Running bootc container lint..."
bootc container lint --no-truncate

echo "--- [04] Verification and cleanup complete ---"
