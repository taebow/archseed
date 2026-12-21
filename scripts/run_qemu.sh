#!/usr/bin/bash
set -euo pipefail

OVMF_DIR=/usr/share/ovmf/x64
LIVE_EFI_VARS=/tmp/archiso-efi-vars.fd
# Not in /tmp: it is a RAM tmpfs with a per-user quota, and the install writes about 5G to the disk.
TEST_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/archseed-test"
TEST_DISK=$TEST_DIR/disk.qcow2
TEST_DISK_SIZE=20G
TEST_EFI_VARS=$TEST_DIR/efi-vars.fd
TPM_STATE_DIR=$TEST_DIR/tpm
TPM_SOCKET=$TEST_DIR/swtpm.sock
AUTORUN_FW_CFG=opt/archseed/autorun

usage() {
    cat <<EOF
Usage: $0 <live|install|disk>

    live      Boot the newest ISO, no disk, no TPM.
    install   Recreate $TEST_DIR and boot the ISO; it installs to the disk by itself, then powers off.
    disk      Boot the installed disk of $TEST_DIR.
EOF
}

newest_iso() {
    shopt -s nullglob
    local isos=(images/*.iso)
    if (( ${#isos[@]} == 0 )); then
        echo "No ISO in images/. Run 'just build' first." >&2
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
    -vga virtio
    -display "sdl,gl=on"
)

TEST_DISK_ARGS=(
    -drive "if=pflash,format=raw,file=$TEST_EFI_VARS"
    -drive "file=$TEST_DISK,if=none,id=nvm,cache=none,aio=native,discard=unmap"
    -device "nvme,serial=deadbeef,drive=nvm"
    -chardev "socket,id=chrtpm,path=$TPM_SOCKET"
    -tpmdev "emulator,id=tpm0,chardev=chrtpm"
    -device "tpm-tis,tpmdev=tpm0"
)

run_live() {
    local iso
    iso=$(newest_iso)
    cp "$OVMF_DIR/OVMF_VARS.4m.fd" "$LIVE_EFI_VARS"
    qemu-system-x86_64 "${MACHINE_ARGS[@]}" -drive "if=pflash,format=raw,file=$LIVE_EFI_VARS" -cdrom "$iso"
}

run_install() {
    local iso
    iso=$(newest_iso)
    create_test_dir
    start_tpm
    qemu-system-x86_64 "${MACHINE_ARGS[@]}" "${TEST_DISK_ARGS[@]}" \
        -fw_cfg "name=$AUTORUN_FW_CFG,string=1" \
        -cdrom "$iso"
}

run_disk() {
    if [[ ! -f $TEST_DISK ]]; then
        echo "No test disk in $TEST_DIR. Run 'just test' first." >&2
        exit 1
    fi
    start_tpm
    qemu-system-x86_64 "${MACHINE_ARGS[@]}" "${TEST_DISK_ARGS[@]}"
}

case ${1:-} in
    live) run_live ;;
    install) run_install ;;
    disk) run_disk ;;
    *) usage >&2; exit 1 ;;
esac
