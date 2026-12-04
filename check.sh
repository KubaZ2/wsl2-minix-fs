#!/bin/sh
set -e

sudo=sudo

while [ $# -gt 0 ]
do
    case "$1" in
        --no-sudo) sudo="";;
        -h|--help)
            echo "Usage: $(basename "$0") [--no-sudo] [-h|--help]"
            exit 0;;
        *)
            echo "Unknown option '$1', exiting..." >&2
            exit 1;;
    esac
    shift
done

exit_code=0

if $sudo "$(command -v losetup)" -f >/dev/null 2>&1
then
    echo "PASS: /dev/loop devices are available"
else
    echo "FAIL: /dev/loop devices are not available" >&2
    exit_code=1
fi

check_dir="/tmp/minix-fs-check"

cleanup() {
    trap - EXIT INT TERM HUP

    echo "Cleaning up..." || true

    $sudo "$(command -v umount)" "$check_dir/mnt" || true
    rm -rf "$check_dir"

    echo "Finished cleaning up" || true
}

trap cleanup EXIT
for sig in INT TERM HUP
do
    # shellcheck disable=SC2064
    trap "cleanup; kill -s $sig \$\$" "$sig"
done

mkdir -p "$check_dir"
dd if=/dev/zero of="$check_dir/minix.img" bs=1M count=1 >/dev/null 2>&1
mkfs.minix "$check_dir/minix.img" >/dev/null 2>&1

mkdir -p "$check_dir/mnt"

if $sudo "$(command -v mount)" -o loop "$check_dir/minix.img" "$check_dir/mnt"
then
    echo "PASS: Mounted Minix filesystem image"
else
    echo "FAIL: Could not mount Minix filesystem image" >&2
    exit_code=1
fi

sleep 1

cleanup

if [ "$exit_code" -eq 0 ]
then
    echo "All checks passed"
else
    echo "Some checks failed" >&2
fi

exit "$exit_code"
