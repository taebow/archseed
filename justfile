build-iso:
    ./scripts/build_iso.sh

boot-iso:
    ./scripts/run_qemu.sh boot-iso

install-vm:
    ./scripts/run_qemu.sh install-vm

boot-vm:
    ./scripts/run_qemu.sh boot-vm

check-vm:
    ./scripts/check_vm.sh
