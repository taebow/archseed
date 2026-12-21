#!/usr/bin/bash
set -euo pipefail

TMP_DIR=/tmp/archiso-tmp
IMAGES_DIR=./images
PROFILE_DIR=./profiles
PROFILE_NAME=releng
PROFILE_PATH=$PROFILE_DIR/$PROFILE_NAME

rm -rf "$PROFILE_PATH"
mkdir -p "$PROFILE_DIR"
cp -R /usr/share/archiso/configs/$PROFILE_NAME "$PROFILE_DIR/"

echo 'KEYMAP=dvorak' >> "$PROFILE_PATH/airootfs/etc/vconsole.conf"
sed -i -e 's/^timeout .*/timeout 0/' -e 's/^beep on/beep off/' "$PROFILE_PATH/efiboot/loader/loader.conf"

# Created before sudo so the folder belongs to the user, not root.
mkdir -p "$IMAGES_DIR"

# mkarchiso skips build steps already marked done in the work dir: a stale one gives a stale ISO.
sudo rm -rf "$TMP_DIR"
sudo mkarchiso -v -r -w "$TMP_DIR" -o "$IMAGES_DIR" "$PROFILE_PATH"
