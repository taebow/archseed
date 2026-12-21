#!/usr/bin/bash
set -euo pipefail

OVMF_DIR=/usr/share/ovmf/x64
EFI_VARS=/tmp/archiso-efi-vars.fd

shopt -s nullglob
isos=(images/*.iso)
if (( ${#isos[@]} == 0 )); then
    echo "No ISO in images/. Run 'just build' first." >&2
    exit 1
fi
# Names hold the build date (archlinux-YYYY.MM.DD-x86_64.iso), so the glob's sort order puts the newest last.
newest_iso=${isos[-1]}

cp "$OVMF_DIR/OVMF_VARS.4m.fd" "$EFI_VARS"

qemu-system-x86_64 \
    -enable-kvm \
    -m 2G \
    -cpu host,kvm=on \
    -smp 4 \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_DIR/OVMF_CODE.4m.fd" \
    -drive if=pflash,format=raw,file="$EFI_VARS" \
    -nic user,model=virtio-net-pci \
    -vga virtio \
    -display sdl,gl=on \
    -cdrom "$newest_iso"
