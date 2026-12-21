build:
    ./scripts/build_iso.sh

run:
    ./scripts/run_qemu.sh live

test:
    ./scripts/run_qemu.sh install
    ./scripts/run_qemu.sh disk

boot:
    ./scripts/run_qemu.sh disk
