#!/usr/bin/bash
# Installs the newest ISO to the test VM with no window, then boots the VM until tests/vm/check.sh prints DONE.
# Each boot gets the same SMBIOS credentials: the LUKS passphrase, the check unit, and the check script.
set -euo pipefail

# shellcheck source=scripts/run_qemu.sh
source "$(dirname "$0")/run_qemu.sh"

VM_TESTS_DIR=./tests/vm
SERIAL_LOG=$TEST_DIR/serial.log
QEMU_PID_FILE=$TEST_DIR/qemu.pid
INSTALL_LOG=$TEST_DIR/install.log
CHECK_LOG=$TEST_DIR/check.log
# The --test password of iso/install.
TEST_PASSPHRASE="test"
INSTALL_TIMEOUT_SECONDS=1800
BOOT_TIMEOUT_SECONDS=300
POLL_SECONDS=5
MAX_BOOTS=9
INSTALL_DONE_MESSAGE="==> System configuration complete!"
# Printed by iso/autorun.sh.
INSTALL_FAILED_MESSAGE="archseed: install failed"

DISPLAY_ARGS=(-display none -vga virtio)
VM_ARGS=(-serial "file:$SERIAL_LOG" -pidfile "$QEMU_PID_FILE")

binary_credential() {
    local name=$1 file=$2
    echo "type=11,value=io.systemd.credential.binary:$name=$(base64 -w0 < "$file")"
}

credential_args() {
    printf '%s\n' \
        -smbios "type=11,value=io.systemd.credential:cryptsetup.passphrase=$TEST_PASSPHRASE" \
        -smbios "$(binary_credential systemd.extra-unit.archseed-check.service "$VM_TESTS_DIR/archseed-check.service")" \
        -smbios "$(binary_credential systemd.unit-dropin.multi-user.target <(printf '[Unit]\nWants=archseed-check.service\n'))" \
        -smbios "$(binary_credential archseed.check "$VM_TESTS_DIR/check.sh")"
}

stop_vm() {
    [[ -f $QEMU_PID_FILE ]] && kill "$(cat "$QEMU_PID_FILE")" 2> /dev/null
    wait
}

is_failure_logged() { [[ -n $1 ]] && grep -qaF "$1" "$SERIAL_LOG" 2> /dev/null; }

# wait_for_vm <timeout> [failure message]: succeeds when the VM powers off before the timeout and the message.
wait_for_vm() {
    local deadline=$((SECONDS + $1)) failure_message=${2:-}
    while [[ -n $(jobs -rp) ]]; do
        if ((SECONDS > deadline)) || is_failure_logged "$failure_message"; then
            stop_vm
            return 1
        fi
        sleep "$POLL_SECONDS"
    done
}

# Serial lines without carriage returns, escape sequences and NUL bytes.
serial_text() {
    tr -d '\r\000' < "$SERIAL_LOG" | sed 's/\x1b\[[0-9;:?=]*[A-Za-z]//g'
}

install_system() {
    echo "==> Installing the ISO to $TEST_DISK..."
    install_vm "${VM_ARGS[@]}" > /dev/null &
    local is_done=true
    wait_for_vm "$INSTALL_TIMEOUT_SECONDS" "$INSTALL_FAILED_MESSAGE" || is_done=false
    serial_text > "$INSTALL_LOG"
    if [[ $is_done == false ]] || ! grep -qF "$INSTALL_DONE_MESSAGE" "$INSTALL_LOG"; then
        echo "Install failed or timed out. Last lines of $INSTALL_LOG:" >&2
        tail -n 30 "$INSTALL_LOG" >&2
        exit 1
    fi
}

# Saves the boot's LOG-BEGIN/LOG-END block to boot-<stage>.log and appends its PASS/FAIL/DONE lines to CHECK_LOG.
collect_boot_output() {
    local text stage
    text=$(serial_text)
    stage=$(sed -n 's/^STAGE \([0-9]*\)$/\1/p' <<< "$text")
    [[ -n $stage ]] || return 1
    sed -n '/^LOG-BEGIN /,/^LOG-END /{/^LOG-/d;p}' <<< "$text" > "$TEST_DIR/boot-$stage.log"
    grep -E '^(PASS|FAIL|DONE)' <<< "$text" | sed "s/^/[$stage] /" >> "$CHECK_LOG"
    echo "    stage $stage: $(grep -c '^PASS' <<< "$text") passed, $(grep -c '^FAIL' <<< "$text") failed," \
        "$(wc -l < "$TEST_DIR/boot-$stage.log") boot messages (warning or worse)"
}

boot_until_done() {
    local boot credentials
    mapfile -t credentials < <(credential_args)
    : > "$CHECK_LOG"
    for ((boot = 1; boot <= MAX_BOOTS; boot++)); do
        echo "==> Boot $boot..."
        boot_vm "${VM_ARGS[@]}" "${credentials[@]}" > /dev/null &
        # A stage with a FAIL still runs to its end and powers off, so its boot messages are saved too.
        wait_for_vm "$BOOT_TIMEOUT_SECONDS" || { echo "Boot $boot timed out." >&2; return 1; }
        collect_boot_output || { echo "Boot $boot printed no stage." >&2; return 1; }
        grep -q 'FAIL ' "$CHECK_LOG" && return 1
        grep -q 'DONE' "$CHECK_LOG" && return 0
    done
    echo "No DONE after $MAX_BOOTS boots." >&2
    return 1
}

main() {
    install_system
    local is_passed=true
    boot_until_done || is_passed=false
    echo "==> Results ($CHECK_LOG, boot messages in $TEST_DIR/boot-<stage>.log):"
    cat "$CHECK_LOG"
    [[ $is_passed == true ]] || { echo "==> FAILED" >&2; exit 1; }
    echo "==> All checks passed."
}

main
