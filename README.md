# cosmically-bazzite-dx

A clean, general-purpose Universal Blue (`bootc`) OCI image that combines **Bazzite DX** with System76's **COSMIC** desktop environment (from official Fedora repositories), replacing KDE Plasma and its login manager (`plasmalogin` / `sddm`) with `cosmic-greeter`.

## Image Variants

| Image | Base Image | GPU Support |
| --- | --- | --- |
| `ghcr.io/foxmccloud9999/cosmically-bazzite-dx:stable` | `ghcr.io/ublue-os/bazzite-dx:stable` | AMD / Intel |
| `ghcr.io/foxmccloud9999/cosmically-bazzite-dx-nvidia:stable` | `ghcr.io/ublue-os/bazzite-dx-nvidia:stable` | NVIDIA |

Each image:
- Tracks upstream `:stable` Bazzite DX (preserving `ID=bazzite` and `ID_LIKE=fedora` in `/usr/lib/os-release` so upstream Bazzite scripts continue working).
- Strips KDE Plasma, KWin, Plasma Login Manager / SDDM, Discover, KDE portals/KWallet, KDE GUI apps, and orphaned KDE dependencies (`qt6-qtwebengine`, `mariadb-server`, `oxygen-cursor-themes`, `kdebugsettings`, `kjournald`) while leaving shared Qt/Bazzite libraries (`bazzite-updater`, `breeze-icon-theme`, etc.) needed by gaming/DX tools intact.
- Installs Fedora's official `cosmic-desktop` group (excluding `cosmic-store` so Bazzite's `bazaar` remains the sole software store, matching upstream Bazzite on KDE/GNOME) plus `cosmic-greeter`, `xdg-desktop-portal-cosmic`, `xdg-desktop-portal-gtk`, `pam_oo7` (COSMIC's Secret Service keyring), and `gvfs` plumbing. (Using `cosmic-desktop` instead of the full `cosmic-desktop-environment` meta-group avoids conflicts with Bazzite DX's Terra-packaged `wireplumber`/`bluez-cups` and codec setup.)
- Applies light branding (`PRETTY_NAME`, `VARIANT`, `VARIANT_ID`, `IMAGE_ID`).
- Verifies package guardrails, session files, display manager wiring, and `bootc container lint` during every build.

## Repository Setup

1. **Create your GitHub repository** and push this project to `main`.
2. **Replace placeholders**: update `foxmccloud9999` in `README.md`, `Justfile`, and `disk_config/iso.toml` with your GitHub username or org (GitHub Actions workflows automatically use `${{ github.repository_owner }}`).
3. **Configure Cosign signing** (recommended):
   ```bash
   cosign generate-key-pair
   ```
   - Press Enter twice for an empty password (matching `COSIGN_PASSWORD=""` in `.github/workflows/build.yml`).
   - Commit the generated `cosign.pub` to the root of your repository.
   - Copy the contents of `cosign.key` into a GitHub Actions repository secret named `SIGNING_SECRET`.
   - **Do not commit `cosign.key`** (it is listed in `.gitignore`).
4. **Enable GHCR packages** in your repository settings (`Settings -> Actions -> General -> Workflow permissions -> Read and write permissions`), then run the **Build and Publish Images** workflow (or push to `main`).
5. **Make published packages public** in GitHub Packages settings if you want unauthenticated `bootc switch` / `rpm-ostree rebase` pulls.

Weekly builds run automatically every Monday at 06:00 UTC, and old untagged GHCR digests are pruned every Tuesday at 07:00 UTC.

## Switching / Rebasing

### Using `bootc`

First switch from an existing Bazzite or Fedora Atomic install (before installing `cosign.pub` policy on the host):

```bash
# AMD / Intel
sudo bootc switch ghcr.io/foxmccloud9999/cosmically-bazzite-dx:stable

# NVIDIA
sudo bootc switch ghcr.io/foxmccloud9999/cosmically-bazzite-dx-nvidia:stable
```

### Using `rpm-ostree`

```bash
# Unsigned first rebase (AMD / Intel)
sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/foxmccloud9999/cosmically-bazzite-dx:stable

# Signed rebase (after configuring your cosign.pub in /etc/pki/containers/ and /etc/containers/policy.json)
sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/foxmccloud9999/cosmically-bazzite-dx:stable
```

Reboot after switching:

```bash
systemctl reboot
```

> **Note on switching from KDE Plasma to COSMIC:**
> Existing user home directories retain KDE configs in `~/.config` and `~/.local/share`. While COSMIC keeps its own config under `~/.config/cosmic`, leftover GTK/Qt theme overrides from Plasma can occasionally cause visual quirks. If you see odd styling after rebasing, test with a fresh user account or back up and prune old Plasma theme files in `~/.config/gtk-*`.

## Local Builds & Disk Images

### Using `just`

```bash
just lint                  # Validate shell scripts (bash -n, shellcheck if installed)
just build standard        # Build localhost/cosmically-bazzite-dx:stable
just build nvidia          # Build localhost/cosmically-bazzite-dx-nvidia:stable
just build-all             # Build both variants
just build-qcow2 standard  # Build output/qcow2/disk.qcow2 via bootc-image-builder
just build-iso standard    # Build output/bootiso/install.iso via bootc-image-builder
just run-vm-qcow2          # Boot the QCOW2 VM in QEMU/KVM
```

### Without `just` (raw `podman`)

```bash
podman build \
  --pull=newer \
  --build-arg BASE_IMAGE=ghcr.io/ublue-os/bazzite-dx \
  --build-arg BASE_TAG=stable \
  --build-arg IMAGE_NAME=cosmically-bazzite-dx \
  --build-arg IMAGE_VARIANT=desktop \
  -t localhost/cosmically-bazzite-dx:stable \
  .
```

> **Warning:** `disk_config/disk.toml` creates a `test`/`test` wheel user for local VM testing only. Do not use it for production or shared images.

## License

[Apache-2.0](LICENSE)
