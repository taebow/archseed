#!/usr/bin/bash
set -euo pipefail

TMP_DIR=/tmp/archiso-tmp
IMAGES_DIR=./images
PROFILE_DIR=./profiles
PROFILE_NAME=releng
PROFILE_PATH=$PROFILE_DIR/$PROFILE_NAME
ASSETS_DIR=./assets

add_script() {
    local filename="$1"
    cp "$ASSETS_DIR/$filename" "$PROFILE_PATH/airootfs/root/"
    echo "file_permissions[\"/root/$filename\"]=\"0:0:755\"" >> "$PROFILE_PATH/profiledef.sh"
}

rm -rf "$PROFILE_PATH"
mkdir -p "$PROFILE_DIR"
cp -R /usr/share/archiso/configs/$PROFILE_NAME "$PROFILE_DIR/"

echo 'KEYMAP=dvorak' >> "$PROFILE_PATH/airootfs/etc/vconsole.conf"
sed -i -e 's/^timeout .*/timeout 0/' -e 's/^beep on/beep off/' "$PROFILE_PATH/efiboot/loader/loader.conf"

add_script install
add_script autorun.sh
add_script tpm-reenroll
add_script tpm-reenroll.service
add_script packages
# autorun.sh exits at once unless QEMU passes its value, so the ISO stays safe on real hardware.
echo '/root/autorun.sh' >> "$PROFILE_PATH/airootfs/root/.zlogin"

# Created before sudo so the folder belongs to the user, not root.
mkdir -p "$IMAGES_DIR"

# mkarchiso skips build steps already marked done in the work dir: a stale one gives a stale ISO.
sudo rm -rf "$TMP_DIR"
sudo mkarchiso -v -r -w "$TMP_DIR" -o "$IMAGES_DIR" "$PROFILE_PATH"
