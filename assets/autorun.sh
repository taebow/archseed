#!/usr/bin/env bash
# Runs at each live login. It installs only in the QEMU test: run_qemu.sh passes the fw_cfg value checked here.
set -euo pipefail

AUTORUN_FLAG=/sys/firmware/qemu_fw_cfg/by_name/opt/archseed/autorun/raw
DISK="/dev/nvme0n1"
EFI_SIZE="+512M"

modprobe -q qemu_fw_cfg || true
[[ -e $AUTORUN_FLAG ]] || exit 0

sgdisk --zap-all "$DISK"
sgdisk --clear "$DISK"
sgdisk -n 1:0:$EFI_SIZE -t 1:ef00 -c 1:"EFI System" "$DISK"
sgdisk -n 2:0:0 -t 2:8309 -c 2:"LUKS" "$DISK"
partprobe "$DISK"
udevadm settle

echo "Partitioning complete:"
sgdisk -p "$DISK"

echo "Format EFI partition"
mkfs.fat -F 32 "${DISK}p1"

/root/install --efi "${DISK}p1" --root "${DISK}p2" --test
poweroff
