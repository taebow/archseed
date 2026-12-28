#!/usr/bin/bash
set -euo pipefail

OVMF_DIR=/usr/share/ovmf/x64
ISO_EFI_VARS=/tmp/archiso-efi-vars.fd
# Not in /tmp: it is a RAM tmpfs with a per-user quota, and the install writes about 5G to the disk.
TEST_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/archseed-test"
TEST_DISK=$TEST_DIR/disk.qcow2
TEST_DISK_SIZE=20G
TEST_EFI_VARS=$TEST_DIR/efi-vars.fd
TPM_STATE_DIR=$TEST_DIR/tpm
TPM_SOCKET=$TEST_DIR/swtpm.sock
AUTORUN_FW_CFG=opt/archseed/autorun
# A desktop and its AUR builds need more than the 2G of the other modes.
DESKTOP_MEMORY=4G

usage() {
    cat <<EOF
Usage: $0 <boot-iso|install-vm|boot-vm>

    boot-iso     Boot the newest ISO, no disk, no TPM.
    install-vm   Erase the test VM ($TEST_DIR), then install the newest ISO to it; powers off at the end.
    boot-vm      Boot the installed test VM.
EOF
}

newest_iso() {
    shopt -s nullglob
    local isos=(images/*.iso)
    if (( ${#isos[@]} == 0 )); then
        echo "No ISO in images/. Run 'just build-iso' first." >&2
        exit 1
    fi
    # Names hold the build date (archlinux-YYYY.MM.DD-x86_64.iso), so the glob's sort order puts the newest last.
    echo "${isos[-1]}"
}

create_test_dir() {
    rm -rf "$TEST_DIR"
    mkdir -p "$TPM_STATE_DIR"
    qemu-img create -f qcow2 "$TEST_DISK" "$TEST_DISK_SIZE"
    cp "$OVMF_DIR/OVMF_VARS.4m.fd" "$TEST_EFI_VARS"
}

# --terminate stops swtpm when QEMU closes the socket, so no process outlives the VM.
start_tpm() {
    rm -f "$TPM_SOCKET"
    swtpm socket --tpm2 --daemon --terminate \
        --tpmstate dir="$TPM_STATE_DIR" \
        --ctrl type=unixio,path="$TPM_SOCKET"
}

MACHINE_ARGS=(
    -enable-kvm
    -m 2G
    -cpu "host,kvm=on"
    -smp 4
    -drive "if=pflash,format=raw,readonly=on,file=$OVMF_DIR/OVMF_CODE.4m.fd"
    -nic "user,model=virtio-net-pci"
)

# niri refuses software rendering, so the window modes need a 3D card.
DISPLAY_ARGS=(-display "sdl,gl=on" -vga none -device virtio-vga-gl)
# SDL picks XWayland on niri, and there Ctrl+Alt+G cannot send the desktop's own shortcuts to the VM.
export SDL_VIDEO_DRIVER=wayland

TEST_DISK_ARGS=(
    -drive "if=pflash,format=raw,file=$TEST_EFI_VARS"
    -drive "file=$TEST_DISK,if=none,id=nvm,cache=none,aio=native,discard=unmap"
    -device "nvme,serial=deadbeef,drive=nvm"
    -chardev "socket,id=chrtpm,path=$TPM_SOCKET"
    -tpmdev "emulator,id=tpm0,chardev=chrtpm"
    -device "tpm-tis,tpmdev=tpm0"
)

boot_iso() {
    local iso
    iso=$(newest_iso)
    cp "$OVMF_DIR/OVMF_VARS.4m.fd" "$ISO_EFI_VARS"
    qemu-system-x86_64 "${MACHINE_ARGS[@]}" "${DISPLAY_ARGS[@]}" -drive "if=pflash,format=raw,file=$ISO_EFI_VARS" -cdrom "$iso"
}

# shellcheck disable=SC2120 # check_vm.sh passes extra QEMU args; the install-vm mode passes none.
install_vm() {
    local iso
    iso=$(newest_iso)
    create_test_dir
    start_tpm
    qemu-system-x86_64 "${MACHINE_ARGS[@]}" "${DISPLAY_ARGS[@]}" "${TEST_DISK_ARGS[@]}" \
        -fw_cfg "name=$AUTORUN_FW_CFG,string=1" \
        -cdrom "$iso" "$@"
}

boot_vm() {
    if [[ ! -f $TEST_DISK ]]; then
        echo "No test VM in $TEST_DIR. Run 'just install-vm' first." >&2
        exit 1
    fi
    start_tpm
    qemu-system-x86_64 "${MACHINE_ARGS[@]}" "${DISPLAY_ARGS[@]}" "${TEST_DISK_ARGS[@]}" "$@"
}

# Sourced by check_vm.sh for its functions and arrays: run a mode only when executed.
[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0

# shellcheck disable=SC2119 # install-vm passes no extra QEMU args.
case ${1:-} in
    boot-iso) boot_iso ;;
    install-vm) install_vm ;;
    boot-vm) boot_vm -m "$DESKTOP_MEMORY" ;;
    *) usage >&2; exit 1 ;;
esac
