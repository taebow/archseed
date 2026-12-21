# archseed

A personal Arch Linux ISO builder. It starts from the archiso `releng` profile and changes three things:

- Live console keymap: `dvorak`.
- No boot menu delay (`timeout 0`).
- No boot beep (`beep off`).

## Prerequisites

```sh
sudo pacman -S archiso qemu-desktop edk2-ovmf just
```

## Usage

```sh
just build   # needs sudo; writes images/archlinux-<date>-x86_64.iso
just run     # boots the newest ISO in QEMU (UEFI, KVM)
```

## Write to USB

**Warning:** `dd` erases everything on the target device. Check the device name with `lsblk` first.

```sh
sudo dd if=images/archlinux-<date>-x86_64.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

## Customize

Edit `scripts/build_iso.sh`: it copies the `releng` profile to `profiles/releng`, then patches it.

The previous installer is in `archive/`.
