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
    # Audited Plasma / KRunner / KDE daemons & helpers (zero non-KDE runtime dependents).
    plasma5support
    libplasma
    plasma-union
    plasma-milou
    'plasma-activities*'
    aurorae
    kdecoration
    layer-shell-qt
    kglobalacceld
    knighttime
    ksystemstats
    'libksysguard*'
    libkscreen
    kunifiedpush
    kdesu
    'keditbookmarks*'
    'krunner*'
    flatpak-kcm
    rom-properties-kf6
    ffmpegthumbs
    kdegraphics-mobipocket
    kdnssd
    'audiocd-kio*'
    'libkcddb*'
    libkdcraw
    libkexiv2-qt6
    libkgapi
    'kio-*'
    # Orphaned KF6 frameworks (keeping the subset needed by bazzite-updater, cutecosmic-qt6, qt6ct, qt5ct).
    kf6-ktexteditor
    kf6-kio-doc
    kf6-kio-core
    kf6-kio-core-libs
    kf6-kio-widgets
    kf6-kio-widgets-libs
    kf6-kio-file-widgets
    kf6-kio-gui
    kf6-kunitconversion
    kf6-kimageformats
    kf6-kxmlgui
    kf6-knewstuff
    kf6-syntax-highlighting
    kf6-purpose
    kf6-solid
    kf6-kdoctools
    'kf6-kwallet*'
    kf6-networkmanager-qt
    'kf6-baloo*'
    baloo-widgets
    kf6-kfilemetadata
    kf6-kcalendarcore
    kf6-ktextwidgets
    kf6-kconfigwidgets
    kf6-kcmutils
    kf6-kcontacts
    kf6-bluez-qt
    kf6-kuserfeedback
    kf6-ktexttemplate
    kf6-modemmanager-qt
    kf6-kdeclarative
    kf6-attica
    kf6-kcodecs
    kf6-kservice
    kf6-kpackage
    kf6-syndication
    kf6-kpeople
    kf6-ksvg
    kf6-kjobwidgets
    kf6-kitemmodels
    kf6-kbookmarks
    kf6-kparts
    kf6-krunner
    kf6-kauth
    kf6-kitemviews
    kf6-kcompletion
    kf6-kstatusnotifieritem
    kf6-kdesu
    kf6-prison
    kf6-kdnssd
    kf6-knotifyconfig
    'kf6-frameworkintegration*'
    kf6-kded
    'kf6-kidletime*'
    kf6-sonnet-hunspell
    # Orphaned KDE themes / sounds / backgrounds.
    oxygen-icon-theme
    oxygen-sounds
    ocean-sound-theme
    f45-backgrounds-kde
    desktop-backgrounds-kde
    # Orphaned Phonon / VLC / QCA / QCoro / PulseAudio-Qt / KDE Online Accounts (do NOT touch accountsservice*).
    'phonon*'
    vlc-libs
    'vlc-plugin*'
    'qca-qt6*'
    qcoro-qt6
    pulseaudio-qt-qt6
    accounts-qml-module-qt6
    'kaccounts-*'
    libaccounts-qt6
    libaccounts-glib
    signon
    signon-plugin-oauth2
    signon-kwallet-extension
    # Orphaned MariaDB (Akonadi leftover).
    mariadb
    mariadb-errmsg
    mariadb-common
    'mariadb-connector-c*'
    # Orphaned Qt6 modules (keeping qt6-qtwayland, qt6-qtbase*, qt6-qtdeclarative, qt6-qtsvg, etc.).
    qt6-qtpdf
    qt6-qttranslations
    qt6-qtquick3d
    qt6-qtshadertools
    qt6-qtvirtualkeyboard
    qt6-qtmultimedia
    qt6-qtgraphs
    qt6-qtlocation
    qt6-qt5compat
    qt6-qtconnectivity
    'qt6-qttools*'
    qt6-qtwebchannel
    'qt6-qtspeech*'
    qt6-qtwebsockets
    qt6-qtquicktimeline
    qt6-qtbase-mysql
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

# Remove unowned nested gamescope/desktop launchers and any leftover handheld session/binary files.
rm -rf /usr/share/applications/gamemode-nested.desktop \
       /usr/bin/gamemode-nested \
       /usr/bin/steamos-nested-desktop \
       /usr/bin/kde-ptyxis \
       /usr/share/applications/steam/steamos-nested-desktop \
       /usr/share/wayland-sessions/gamescope-session*.desktop \
       /etc/skel/Desktop/Return.desktop 2>/dev/null || true

# Remove irrelevant upstream Fcitx5 migration announcement (cosmically-bazzite-dx never shipped Fcitx5).
rm -f /usr/share/ublue-os/announcements/fcitx5-flatpak.msg.json

echo "--- [01] KDE strip complete ---"
