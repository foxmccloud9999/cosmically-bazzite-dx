#!/usr/bin/env bash
set -euo pipefail

echo "--- [02] Installing COSMIC desktop environment from official Fedora repos ---"

# Install the official Fedora COSMIC desktop package group.
# Using the 'cosmic-desktop' group (rather than the full 'cosmic-desktop-environment'
# environment group) avoids pulling in Fedora wireplumber/bluez-cups/firefox packages
# that conflict with Bazzite DX's Terra packages and codecs.
# Exclude cosmic-store so Bazzite's Bazaar remains the single software store
# (matching upstream Bazzite on KDE and GNOME).
dnf5 group install -y --setopt=install_weak_deps=True --exclude=cosmic-store cosmic-desktop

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
)

dnf5 install -y "${PLUMBING_PACKAGES[@]}"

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

systemctl set-default graphical.target

echo "--- [02] COSMIC installation complete ---"
