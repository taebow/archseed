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
just build-iso    # writes images/archlinux-<date>-x86_64.iso
just boot-iso     # boots the newest ISO in QEMU (UEFI, KVM); no disk, nothing is installed
just install-vm   # erases the test VM, installs the newest ISO to it, powers off
just boot-vm      # boots the installed test VM
just check-vm     # install-vm with no window, then 9 boots check the system, TPM unlock, both kernels and hibernation
```

The test VM is a QEMU machine with a TPM; its disk, UEFI variables and TPM state are in `~/.cache/archseed-test`.
`just install-vm boot-vm` installs, then boots. `just check-vm` exits 1 on a FAIL. Every password of the test VM
is `test`: type it when the boot asks for the disk password; log in as `tb` / `test`. Root login is locked: use `sudo`.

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

It asks the hostname (Enter alone: `arch`), then the passwords. The dotfiles pick the files of each laptop by hostname.

## Disk unlock

The root partition is LUKS2 with a password slot and a TPM slot. The TPM slot is bound to PCRs 1+4+7+9+12 (firmware
config, boot loader and kernel binaries, Secure Boot state, initramfs, kernel command line) and to an empty PCR
15, which blocks a fake root partition. The first boot, the first boot after a kernel, initramfs or `bootctl update`,
and a boot of the other kernel ask the password once; the `tpm-reenroll` service then binds the TPM slot again.
A password prompt with no update before it is a warning sign.
Check: `systemctl status tpm-reenroll`; `sudo systemd-cryptenroll <root partition>` must list a `tpm2` slot.

## Installed system

- Network: systemd-networkd (DHCP, wired and Wi-Fi) and systemd-resolved; join Wi-Fi with `iwctl`. Wi-Fi or wired
  alone counts as online.
- Weekly timers: `reflector.timer` (config in `/etc/xdg/reflector/reflector.conf`), `paccache.timer`,
  `fstrim.timer` (the LUKS volume passes `discard`). The root Btrfs is mounted
  `compress=zstd:1,noatime`.
- Docker starts on the first `docker` command; `tb` is in the `docker` group.
- Boot menu: `Arch Linux` and `Arch Linux (LTS)`; `sudo bootctl set-oneshot arch-lts.conf` picks LTS for the
  next boot. After a systemd upgrade, `systemd-boot-update.service` updates the boot loader at the next boot; the
  boot after that one asks the password.
- Power (`/etc/systemd/logind.conf.d/power.conf`): the power button hibernates. A lid close suspends on battery;
  it does nothing on AC or with an external display. No sleep on idle. At 2% battery, `upower` does a hybrid sleep
  when its daemon runs.
- Firmware: `fwupdmgr refresh`, `fwupdmgr get-updates`, then `fwupdmgr update`; nothing updates by itself. The boot after
  a BIOS update may ask the disk password once.
- Wi-Fi country `FR` (`/etc/conf.d/wireless-regdom`). The boot is `quiet`: see warnings with
  `journalctl -b -p warning`.
- Rust needs `rustup default stable` once. The default shell is bash; `zsh` is installed.

## Customize

Edit `scripts/build_iso.sh` for the ISO: it copies the `releng` profile to `profiles/releng`, then patches it.
Folders follow where files land: `iso/` is the installer on the ISO, `target/packages` lists the installed packages,
`target/rootfs/` is copied onto the installed system, `tests/vm/` runs in the test VM. The parameters (default
hostname, keymap, locale, time zone, user, units) are constants in `iso/install`. It passes them as named options to
`iso/configure`, which runs once inside the installed system: it fills the `${NAME}` placeholders of each
`*.template` file of `target/rootfs/`, then sets up the boot loader, the user and the units.

The previous installer is in `archive/`.
