# archseed

A personal Arch Linux ISO builder. It starts from the archiso `releng` profile and changes four things:

- Live console keymap: `dvorak`.
- No boot menu delay (`timeout 0`).
- No boot beep (`beep off`).
- Installer `install` in `/root` (see "Install on real hardware").

## Prerequisites

```sh
sudo pacman -S archiso qemu-desktop edk2-ovmf just swtpm
```

## Usage

```sh
just build   # needs sudo; writes images/archlinux-<date>-x86_64.iso
just run     # boots the newest ISO in QEMU (UEFI, KVM)
just test    # installs the ISO to a disk in ~/.cache/archseed-test (with a TPM), then boots that disk
just boot    # boots the installed test disk again
```

The test install sets every password to `test`. When the boot asks for the disk password, type `test`; log in as
`tb` / `test`. Root login is locked: use `sudo`.

## Write to USB

**Warning:** `dd` erases everything on the target device. Check the device name with `lsblk` first.

```sh
sudo dd if=images/archlinux-<date>-x86_64.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

## Install on real hardware

**Warning:** `install` erases the root partition. Check the partition names with `lsblk` first.

Boot the ISO. Partition with `cgdisk`: EFI `ef00` 512M, optional XBOOTLDR `ea00` 1G, LUKS `8309` for the rest.
Format a new EFI partition with `mkfs.fat -F 32`. Then:

```sh
./install --efi /dev/nvme0n1p1 --root /dev/nvme0n1p2 [--xbootldr /dev/nvme0n1pN]
```

## Disk unlock

The root partition is LUKS2 with a password slot and a TPM slot. The TPM slot is bound to PCRs 1+7+9+12 (firmware
config, Secure Boot state, initramfs, kernel command line) and to an empty PCR 15, which blocks a fake root
partition. The first boot and the first boot after each kernel or initramfs update ask the password once; the
`tpm-reenroll` service then binds the TPM slot again. A password prompt with no update before it is a warning sign.
Check: `systemctl status tpm-reenroll`; `sudo systemd-cryptenroll <root partition>` must list a `tpm2` slot.

## Installed system

- Network: systemd-networkd (DHCP, wired and Wi-Fi) and systemd-resolved; join Wi-Fi with `iwctl`.
- Weekly timers: `reflector.timer` (config in `/etc/xdg/reflector/reflector.conf`), `paccache.timer`,
  `fstrim.timer` (the LUKS volume passes `discard`). `systemd-oomd` runs.
- Docker starts on the first `docker` command; `tb` is in the `docker` group.
- Rust needs `rustup default stable` once. The default shell is bash; `zsh` is installed.

## Customize

Edit `scripts/build_iso.sh` for the ISO: it copies the `releng` profile to `profiles/releng`, then patches it.
Packages of the installed system are in `assets/packages`; the rest of the installed system is in `assets/install`.

The previous installer is in `archive/`.
