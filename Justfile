default_tag := env("DEFAULT_TAG", "stable")
bib_image := env("BIB_IMAGE", "quay.io/centos-bootc/bootc-image-builder:latest")
repo_owner := env("REPO_OWNER", "foxmccloud9999")

# List available recipes
default:
    @just --list

# Validate build scripts syntax
lint:
    bash -n build_files/*.sh
    @if command -v shellcheck >/dev/null 2>&1; then \
        shellcheck build_files/*.sh; \
    else \
        echo "shellcheck not installed; skipped."; \
    fi

# Build a single variant locally: variant = standard | nvidia
build variant="standard" tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{ variant }}" in
        standard)
            base_image="ghcr.io/ublue-os/bazzite-dx"
            image_name="cosmically-bazzite-dx"
            image_variant="desktop"
            ;;
        nvidia)
            base_image="ghcr.io/ublue-os/bazzite-dx-nvidia"
            image_name="cosmically-bazzite-dx-nvidia"
            image_variant="nvidia"
            ;;
        *)
            echo "Unknown variant: {{ variant }} (expected 'standard' or 'nvidia')" >&2
            exit 1
            ;;
    esac
    podman build \
        --pull=newer \
        --build-arg "BASE_IMAGE=${base_image}" \
        --build-arg "BASE_TAG={{ tag }}" \
        --build-arg "IMAGE_NAME=${image_name}" \
        --build-arg "IMAGE_VARIANT=${image_variant}" \
        --build-arg "IMAGE_VENDOR={{ repo_owner }}" \
        -t "localhost/${image_name}:{{ tag }}" \
        .

# Build both standard and nvidia variants
build-all tag=default_tag: (build "standard" tag) (build "nvidia" tag)

# Rechunk a locally built image with CoreOS chunkah to strip whiteouts and minimize update deltas
rechunk variant="standard" tag=default_tag max_layers="256":
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{ variant }}" in
        standard) image_name="cosmically-bazzite-dx" ;;
        nvidia)   image_name="cosmically-bazzite-dx-nvidia" ;;
        *)
            echo "Unknown variant: {{ variant }} (expected 'standard' or 'nvidia')" >&2
            exit 1
            ;;
    esac
    podman tag "localhost/${image_name}:{{ tag }}" "localhost/${image_name}:raw"
    ./build_files/rechunk.sh "localhost/${image_name}:raw" "localhost/${image_name}:{{ tag }}" "{{ max_layers }}"

# Build a local QCOW2 VM disk image via `bootc install to-disk --via-loopback`
# (bypasses bootc-image-builder/osbuild issues on Linux 7.0+ kernels; provisions local-only VM user on first boot)
build-qcow2 variant="standard" tag=default_tag size="30G" vm_user="test" vm_pass="test":
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{ variant }}" in
        standard) image_name="cosmically-bazzite-dx" ;;
        nvidia)   image_name="cosmically-bazzite-dx-nvidia" ;;
        *)
            echo "Unknown variant: {{ variant }} (expected 'standard' or 'nvidia')" >&2
            exit 1
            ;;
    esac
    if ! command -v qemu-img >/dev/null 2>&1; then
        echo "qemu-img is not installed." >&2
        exit 1
    fi
    if ! sudo podman image exists "localhost/${image_name}:{{ tag }}"; then
        echo "Missing localhost/${image_name}:{{ tag }} in rootful Podman storage." >&2
        echo "Load it with: podman save localhost/${image_name}:{{ tag }} | sudo podman load" >&2
        exit 1
    fi
    mkdir -p output/qcow2
    sudo rm -f output/qcow2/disk.raw output/qcow2/disk.qcow2
    truncate -s "{{ size }}" output/qcow2/disk.raw
    podman_sec_opts=()
    bootc_extra_opts=()
    if [[ -e /sys/fs/selinux/enforce ]]; then
        podman_sec_opts+=(--security-opt label=type:unconfined_t)
    else
        # AppArmor / non-SELinux host (e.g. Pop!_OS, Ubuntu)
        podman_sec_opts+=(--security-opt apparmor=unconfined)
        bootc_extra_opts+=(--disable-selinux)
    fi
    sudo podman run --rm -it --privileged --pid=host \
        "${podman_sec_opts[@]}" \
        -v /dev:/dev \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        -v "${PWD}/output/qcow2:/data" \
        "localhost/${image_name}:{{ tag }}" \
        bootc install to-disk \
        --via-loopback \
        --generic-image \
        --filesystem btrfs \
        --wipe \
        --target-imgref "ghcr.io/{{ repo_owner }}/${image_name}:{{ tag }}" \
        --skip-fetch-check \
        "${bootc_extra_opts[@]}" \
        /data/disk.raw
    if [[ -n "{{ vm_user }}" ]]; then
        loopdev=""
        mnt=""
        cleanup_vm_mount() {
            if [[ -n "${mnt}" ]]; then
                sudo umount "${mnt}" 2>/dev/null || true
                rmdir "${mnt}" 2>/dev/null || true
            fi
            if [[ -n "${loopdev}" ]]; then
                sudo losetup -d "${loopdev}" 2>/dev/null || true
            fi
        }
        trap cleanup_vm_mount EXIT
        loopdev="$(sudo losetup --find --show --partscan output/qcow2/disk.raw)"
        sudo udevadm settle 2>/dev/null || sleep 1
        root_part=""
        for part in "${loopdev}"p*; do
            [[ -b "${part}" ]] || continue
            fstype="$(sudo blkid -o value -s TYPE "${part}" 2>/dev/null || true)"
            if [[ "${fstype}" == "btrfs" ]]; then
                root_part="${part}"
                break
            fi
        done
        if [[ -z "${root_part}" ]]; then
            echo "ERROR: Could not locate btrfs root partition on ${loopdev}" >&2
            exit 1
        fi
        mnt="$(mktemp -d)"
        sudo mount "${root_part}" "${mnt}"
        deploy_etc="$(sudo find "${mnt}/ostree/deploy" -maxdepth 4 -type d -name etc | head -n 1)"
        if [[ -z "${deploy_etc}" ]]; then
            echo "ERROR: Could not locate OSTree deployment etc/ directory under ${mnt}/ostree/deploy" >&2
            exit 1
        fi
        sudo tee "${deploy_etc}/systemd/system/vm-test-user.service" >/dev/null <<EOF
    [Unit]
    Description=Provision local VM test user
    ConditionPathExists=!/var/lib/.vm-test-user-provisioned
    After=local-fs.target
    Before=display-manager.service cosmic-greeter.service

    [Service]
    Type=oneshot
    ExecStart=/bin/sh -ec 'id -u {{ vm_user }} >/dev/null 2>&1 || useradd -m -G wheel {{ vm_user }}; printf "%%s:%%s\n" "{{ vm_user }}" "{{ vm_pass }}" | chpasswd; touch /var/lib/.vm-test-user-provisioned'
    RemainAfterExit=yes

    [Install]
    WantedBy=multi-user.target
    EOF
        sudo mkdir -p "${deploy_etc}/systemd/system/multi-user.target.wants"
        sudo ln -sf /etc/systemd/system/vm-test-user.service \
            "${deploy_etc}/systemd/system/multi-user.target.wants/vm-test-user.service"
        sudo umount "${mnt}"
        rmdir "${mnt}"
        mnt=""
        sudo losetup -d "${loopdev}"
        loopdev=""
        trap - EXIT
    fi
    sudo qemu-img convert -f raw -O qcow2 output/qcow2/disk.raw output/qcow2/disk.qcow2
    sudo rm -f output/qcow2/disk.raw
    sudo chown -R "${SUDO_UID:-$(id -u)}:${SUDO_GID:-$(id -g)}" output

# Build a local Anaconda installer ISO with bootc-image-builder (requires root/sudo podman)
build-iso variant="standard" tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    image_name="$([[ "{{ variant }}" == "nvidia" ]] && echo "cosmically-bazzite-dx-nvidia" || echo "cosmically-bazzite-dx")"
    mkdir -p output
    sudo podman run \
        --rm -it --privileged --pull=newer \
        --security-opt apparmor=unconfined \
        -v "${PWD}/disk_config/iso.toml:/config.toml:ro" \
        -v "${PWD}/output:/output" \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        "{{ bib_image }}" \
        --type anaconda-iso \
        --rootfs btrfs \
        "localhost/${image_name}:{{ tag }}"

# Boot output/qcow2/disk.qcow2 in QEMU/KVM for quick local testing (display = gtk | sdl | none)
run-vm-qcow2 display="gtk":
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ "$(id -u)" -eq 0 ]]; then
        echo "Run 'just run-vm-qcow2' without sudo so QEMU can access your desktop display." >&2
        exit 1
    fi
    disk="output/qcow2/disk.qcow2"
    if [[ ! -f "${disk}" ]]; then
        echo "Missing ${disk}. Run 'just build-qcow2' first." >&2
        exit 1
    fi
    if [[ ! -w "${disk}" ]]; then
        echo "${disk} is not writable. Fix ownership with: sudo chown -R \"\$USER:\$USER\" output" >&2
        exit 1
    fi
    if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
        echo "qemu-system-x86_64 is not installed." >&2
        exit 1
    fi
    case "{{ display }}" in
        gtk)  display_args=(-device virtio-vga-gl -display gtk,gl=on) ;;
        sdl)  display_args=(-device virtio-vga-gl -display sdl,gl=on) ;;
        none) display_args=(-nographic) ;;
        *)
            echo "Unknown display: {{ display }} (expected 'gtk', 'sdl', or 'none')" >&2
            exit 1
            ;;
    esac
    args=(
        -enable-kvm -cpu host -m 8192 -smp 4
        "${display_args[@]}"
        -drive "file=${disk},if=virtio,format=qcow2"
        -netdev user,id=net0 -device virtio-net-pci,netdev=net0
    )
    if [[ -f /usr/share/OVMF/OVMF_CODE_4M.fd && -f /usr/share/OVMF/OVMF_VARS_4M.fd ]]; then
        vars="output/qcow2/OVMF_VARS.fd"
        if [[ ! -f "${vars}" ]]; then
            cp /usr/share/OVMF/OVMF_VARS_4M.fd "${vars}"
        fi
        args=(
            -machine q35
            -drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd"
            -drive "if=pflash,format=raw,file=${vars}"
            "${args[@]}"
        )
    else
        for candidate in /usr/share/edk2/ovmf/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd; do
            if [[ -f "${candidate}" ]]; then
                args+=(-bios "${candidate}")
                break
            fi
        done
    fi
    exec qemu-system-x86_64 "${args[@]}"

# Remove local build artifacts
clean:
    rm -rf output
