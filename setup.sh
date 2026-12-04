#!/bin/sh
set -e

program="$0"

build=n
branch=""
load=y
sudo=sudo
cache_dir=""

while [ $# -gt 0 ]
do
    case "$1" in
        -b|--build) build=y;;
        --branch)
            if [ $# -lt 2 ]
            then
                echo "Missing argument for --branch, exiting..." >&2
                exit 1
            fi
            branch="$2"
            shift;;
        --no-load) load=n;;
        --no-sudo) sudo="";;
        --cache-dir)
            if [ $# -lt 2 ]
            then
                echo "Missing argument for --cache-dir, exiting..." >&2
                exit 1
            fi
            cache_dir="$2"
            shift;;
        -h|--help)
            echo "Usage: $(basename "$0") [-b|--build] [--branch <branch>] [--no-load] [--no-sudo] [--cache-dir <dir>] [-h|--help]"
            exit 0;;
        *)
            echo "Unknown option '$1', exiting..." >&2
            exit 1;;
    esac
    shift
done

if [ -z "$cache_dir" ]
then
    cache_dir="$(dirname "$program")/cache"
fi

if [ -z "$branch" ]
then
    kernel_version="$(uname -r | cut -d "-" -f 1)"
    branch="linux-msft-wsl-$kernel_version"
    echo "Using automatically detected kernel version: $kernel_version"
fi

arch="$(uname -m)"
case "$arch" in
    x86_64) config_suffix="";;
    aarch64) config_suffix="-arm64";;
    *) echo "Unknown architecture $arch, exiting..." >&2; exit 1;;
esac

module_dir="$cache_dir/$arch/$branch"

if [ "$build" != "y" ] && [ ! -f "$module_dir/minix.ko" ]
then
    echo "File $module_dir/minix.ko not found, assuming --build"
    build=y
fi

if [ "$build" = "y" ]
then
    kernel_dir="$cache_dir/wsl2-linux-kernel"

    cleanup() {
        trap - EXIT INT TERM HUP

        echo "Cleaning up..." || true

        rm -rf "$kernel_dir"

        echo "Finished cleaning up" || true
    }

    trap cleanup EXIT
    for sig in INT TERM HUP
    do
        # shellcheck disable=SC2064
        trap "cleanup; kill -s $sig \$\$" "$sig"
    done

    rm -rf "$kernel_dir"

    echo "Cloning branch $branch..."
    git clone --depth 1 --single-branch --branch "$branch" https://github.com/microsoft/wsl2-linux-kernel "$kernel_dir"

    echo "Building..."

    cp "$kernel_dir/Microsoft/config-wsl$config_suffix" "$kernel_dir/.config"

    (cd "$kernel_dir" && ./scripts/config -m CONFIG_MINIX_FS --refresh)

    nproc="$(nproc)"

    make modules_prepare -j"$nproc" -C "$kernel_dir"

    make M=fs/minix KBUILD_MODPOST_WARN=1 -j"$nproc" -C "$kernel_dir"

    mkdir -p "$module_dir"
    cp -f "$kernel_dir/fs/minix/minix.ko" "$module_dir/"

    cleanup

    echo "Build finished"
fi

if [ "$load" != "y" ]
then
    echo "Skipping module load"
    exit 0
fi

if $sudo "$(command -v rmmod)" -f minix >/dev/null 2>&1
then
    echo "Unloaded module minix"
fi

echo "Loading module minix..."

$sudo "$(command -v insmod)" "$module_dir/minix.ko"

echo "Loaded module minix"
