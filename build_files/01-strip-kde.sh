#!/usr/bin/env bash
set -euo pipefail

echo "--- [01] Stripping KDE Plasma, KWin, SDDM, and KDE GUI apps ---"

# Candidate KDE Plasma / KWin / SDDM / GUI app package patterns.
# Only patterns matching currently installed RPMs are passed to dnf5 remove.
CANDIDATE_PATTERNS=(
    plasma-desktop
    plasma-workspace
    plasma-workspace-wayland
    plasma-workspace-x11
    'plasma-nm*'
    plasma-pa
    plasma-systemmonitor
    plasma-disks
    plasma-firewall
    plasma-thunderbolt
    plasma-vault
    plasma-welcome
    'plasma-discover*'
    plasma-drkonqi
    plasma-browser-integration
    'plasma-integration*'
    'plasma-breeze*'
    'plasma-oxygen*'
    breeze-cursor-theme
    'breeze-gtk*'
    'kwin*'
    'kscreen*'
    kscreenlocker
    kinfocenter
    kmenuedit
    kactivitymanagerd
    powerdevil
    bluedevil
    kde-gtk-config
    kde-cli-tools
    'kde-settings*'
    kde-partitionmanager
    kdeplasma-addons
    kde-inotify-survey
    colord-kde
    kdegraphics-thumbnailers
    kdenetwork-filesharing
    plasma-login-manager
    kcm-plasmalogin
    plasma-keyboard
    kcm-plasma-keyboard
    plasma-systemsettings
    'plasma-print-manager*'
    plasma-workspace-wallpapers
    plasma-workspace-common
    plasma-desktop-doc
    xdg-desktop-portal-kde
    polkit-kde
    'kwallet*'
    pam-kwallet
    ksshaskpass
    kdialog
    kwrite
    'kate*'
    'dolphin*'
    'konsole*'
    'gwenview*'
    'ark*'
    spectacle
    'okular*'
    kcalc
    kcharselect
    kfind
    khelpcenter
    krfb
    krdc
    filelight
    elisa-player
    dragon
    neochat
    skanpage
    haruna
    kamoso
    kolourpaint
    kpat
    kmahjongg
    kmines
    krdp
    'sddm*'
    'kdeconnect*'
    # Orphaned KDE/Akonadi/Qt packages left behind by clean_requirements_on_remove=false.
    # Avoid mariadb-connector-c* and mariadb-common so client libs remain untouched.
    qt6-qtwebengine
    oxygen-cursor-themes
    mariadb-server
    mariadb-backup
    mariadb-cracklib-password-check
    mariadb-gssapi-server
    kdebugsettings
    kjournald
    'akonadi*'
    # Handheld / Game Mode packages (keep terra-gamescope for desktop per-game launches).
    'gamescope-session*'
    opengamepadui
    steamdeck-kde-presets
    steamdeck-dsp
    jupiter-fan-control
    jupiter-hw-support-btrfs
)

# Collect exact installed package names matching the candidate patterns.
mapfile -t INSTALLED_KDE < <(
    for pat in "${CANDIDATE_PATTERNS[@]}"; do
        rpm -qa --qf '%{NAME}\n' "$pat"
    done | sort -u
)

if (( ${#INSTALLED_KDE[@]} == 0 )); then
    echo "No matching KDE packages found to remove."
else
    echo "Matched ${#INSTALLED_KDE[@]} installed KDE packages:"
    printf '  %s\n' "${INSTALLED_KDE[@]}"

    # Keep clean_requirements_on_remove=false so shared Qt/system libs required by
    # gaming or DX tools are not aggressively orphaned; verify dependency safety below.
    dnf5 remove -y --setopt=clean_requirements_on_remove=false "${INSTALLED_KDE[@]}"
fi

# Disable Plasma login manager / SDDM if their unit files still exist.
for dm_unit in plasmalogin.service sddm.service; do
    if systemctl list-unit-files "${dm_unit}" >/dev/null 2>&1; then
        systemctl disable "${dm_unit}" || true
    fi
done

rm -f /usr/share/wayland-sessions/plasma*.desktop \
      /usr/share/xsessions/plasma*.desktop \
      /etc/sddm.conf \
      /etc/sddm.conf.d/* \
      /etc/plasmalogin.conf \
      /etc/plasmalogin.conf.d/* 2>/dev/null || true

# Remove unowned nested gamescope/desktop launchers and any leftover handheld session files.
rm -rf /usr/share/applications/gamemode-nested.desktop \
       /usr/bin/gamemode-nested \
       /usr/bin/steamos-nested-desktop \
       /usr/share/applications/steam/steamos-nested-desktop \
       /usr/share/wayland-sessions/gamescope-session*.desktop \
       /etc/skel/Desktop/Return.desktop 2>/dev/null || true

# Remove irrelevant upstream Fcitx5 migration announcement (cosmically-bazzite-dx never shipped Fcitx5).
rm -f /usr/share/ublue-os/announcements/fcitx5-flatpak.msg.json

echo "--- [01] KDE strip complete ---"
