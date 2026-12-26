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

for f in /usr/share/wayland-sessions/plasma*.desktop /usr/share/xsessions/plasma*.desktop; do
    if [[ -e "${f}" ]]; then
        echo "ASSERT FAILED: Leftover Plasma session file exists: ${f}" >&2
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

echo "Checking os-release branding..."
if ! grep -q '^ID=bazzite$' /usr/lib/os-release; then
    echo "ASSERT FAILED: ID=bazzite is missing from /usr/lib/os-release" >&2
    FAIL=1
fi
if ! grep -q '^PRETTY_NAME="Cosmically Bazzite DX' /usr/lib/os-release; then
    echo "ASSERT FAILED: PRETTY_NAME does not start with 'Cosmically Bazzite DX'" >&2
    FAIL=1
fi

if (( FAIL != 0 )); then
    echo "One or more guardrail assertions failed!" >&2
    exit 1
fi

echo "All guardrail assertions passed."

echo "Cleaning package manager caches and temp files..."
dnf5 clean all
rm -rf /tmp/* /var/tmp/*

echo "Running bootc container lint..."
bootc container lint

echo "--- [04] Verification and cleanup complete ---"
