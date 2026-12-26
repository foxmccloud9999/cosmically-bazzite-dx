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
        -t "localhost/${image_name}:{{ tag }}" \
        .

# Build both standard and nvidia variants
build-all tag=default_tag: (build "standard" tag) (build "nvidia" tag)

# Build a local QCOW2 VM disk image with bootc-image-builder (requires root/sudo podman)
build-qcow2 variant="standard" tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    image_name="$([[ "{{ variant }}" == "nvidia" ]] && echo "cosmically-bazzite-dx-nvidia" || echo "cosmically-bazzite-dx")"
    mkdir -p output
    sudo podman run \
        --rm -it --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v "${PWD}/disk_config/disk.toml:/config.toml:ro" \
        -v "${PWD}/output:/output" \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        "{{ bib_image }}" \
        --type qcow2 \
        --rootfs btrfs \
        "localhost/${image_name}:{{ tag }}"

# Build a local Anaconda installer ISO with bootc-image-builder (requires root/sudo podman)
build-iso variant="standard" tag=default_tag:
    #!/usr/bin/env bash
    set -euo pipefail
    image_name="$([[ "{{ variant }}" == "nvidia" ]] && echo "cosmically-bazzite-dx-nvidia" || echo "cosmically-bazzite-dx")"
    mkdir -p output
    sudo podman run \
        --rm -it --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v "${PWD}/disk_config/iso.toml:/config.toml:ro" \
        -v "${PWD}/output:/output" \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        "{{ bib_image }}" \
        --type anaconda-iso \
        --rootfs btrfs \
        "localhost/${image_name}:{{ tag }}"

# Boot output/qcow2/disk.qcow2 in QEMU/KVM for quick local testing
run-vm-qcow2:
    #!/usr/bin/env bash
    set -euo pipefail
    disk="output/qcow2/disk.qcow2"
    if [[ ! -f "${disk}" ]]; then
        echo "Missing ${disk}. Run 'just build-qcow2' first." >&2
        exit 1
    fi
    if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
        echo "qemu-system-x86_64 is not installed." >&2
        exit 1
    fi
    ovmf=""
    for candidate in /usr/share/edk2/ovmf/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE_4M.fd; do
        if [[ -f "${candidate}" ]]; then
            ovmf="${candidate}"
            break
        fi
    done
    args=(
        -enable-kvm -cpu host -m 8192 -smp 4
        -device virtio-vga-gl -display gtk,gl=on
        -drive "file=${disk},if=virtio,format=qcow2"
        -netdev user,id=net0 -device virtio-net-pci,netdev=net0
    )
    if [[ -n "${ovmf}" ]]; then
        args+=(-bios "${ovmf}")
    fi
    exec qemu-system-x86_64 "${args[@]}"

# Remove local build artifacts
clean:
    rm -rf output
