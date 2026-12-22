#!/usr/bin/bash
set -euo pipefail

# Not in /tmp: it is a RAM tmpfs with a per-user quota, and the work dir holds several GB.
WORK_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/archseed-build"
IMAGES_DIR=./images
PROFILE_DIR=./profiles
PROFILE_NAME=releng
PROFILE_PATH=$PROFILE_DIR/$PROFILE_NAME
ISO_DIR=./iso
TARGET_DIR=./target
EXECUTABLE_PERMISSIONS="0:0:755"

add_script() {
    local filename="$1"
    cp "$ISO_DIR/$filename" "$PROFILE_PATH/airootfs/root/"
    echo "file_permissions[\"/root/$filename\"]=\"$EXECUTABLE_PERMISSIONS\"" >> "$PROFILE_PATH/profiledef.sh"
}

# archiso gives every airootfs file mode 644 unless profiledef.sh lists it, so each executable is listed.
add_target_tree() {
    local executable
    cp -R "$TARGET_DIR" "$PROFILE_PATH/airootfs/root/"
    while IFS= read -r executable; do
        echo "file_permissions[\"/root/$executable\"]=\"$EXECUTABLE_PERMISSIONS\"" >> "$PROFILE_PATH/profiledef.sh"
    done < <(find "$TARGET_DIR" -type f -perm -u+x -printf 'target/%P\n')
}

rm -rf "$PROFILE_PATH"
mkdir -p "$PROFILE_DIR"
cp -R /usr/share/archiso/configs/$PROFILE_NAME "$PROFILE_DIR/"

echo 'KEYMAP=dvorak' >> "$PROFILE_PATH/airootfs/etc/vconsole.conf"
sed -i -e 's/^timeout .*/timeout 0/' -e 's/^beep on/beep off/' "$PROFILE_PATH/efiboot/loader/loader.conf"

add_script install
add_script autorun.sh
add_script configure
add_target_tree
# autorun.sh exits at once unless QEMU passes its value, so the ISO stays safe on real hardware.
echo '/root/autorun.sh' >> "$PROFILE_PATH/airootfs/root/.zlogin"

mkdir -p "$IMAGES_DIR"

# mkarchiso skips build steps already marked done in the work dir: a stale one gives a stale ISO.
# As a normal user, mkarchiso writes the work dir through a user namespace (`unshare`), so its files belong to the
# user's sub-IDs and only the same namespace can delete them.
unshare --map-auto --map-root-user rm -rf "$WORK_DIR"
mkarchiso -v -r -w "$WORK_DIR" -o "$IMAGES_DIR" "$PROFILE_PATH"
