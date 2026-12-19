#!/usr/bin/env bash
# Run with bash scripts/setup.sh on Ubuntu 22.04 x86_64, without sudo.
set -euo pipefail
umask 077

fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ "$(uname -sm)" == "Linux x86_64" ]] || fail "Linux x86_64 required"
for tool in qemu-system-x86_64 qemu-img genisoimage python3 curl ssh ssh-keygen scp unzip sha256sum sha512sum; do
    command -v "$tool" >/dev/null || fail "Missing command: $tool"
done
python3 -c 'import venv, ensurepip' || fail "Missing package: python3-venv"

lab="$HOME/.local/share/packer-lab13"
export CHECKPOINT_DISABLE=1 PACKER_PLUGIN_PATH="$lab/plugins"
packer="$lab/bin/packer"
base=debian-12-genericcloud-amd64.qcow2
cloud=https://cloud.debian.org/images/cloud/bookworm/latest
tmp=
trap 'if [[ -n "$tmp" ]]; then rm -r -- "$tmp"; fi' EXIT

# Create a temporary directory only if something needs downloading.
download() {
    if [[ -z "$tmp" ]]; then
        tmp=$(mktemp -d "$lab/.setup-XXXXXXXX")
    fi
    curl --fail --silent --show-error --location --retry 3 --connect-timeout 30 \
        --proto '=https' "$1" -o "$tmp/$2"
}

release() {
    local pkg=$1 version=$2 sha=$3
    local zip="${pkg}_${version}_linux_amd64.zip"
    download "https://releases.hashicorp.com/$pkg/$version/$zip" "$zip"
    printf '%s  %s\n' "$sha" "$tmp/$zip" | sha256sum --check
    unzip -q "$tmp/$zip" -d "$tmp/$pkg"
}

plugin() {
    local name=$1 sha=$2 path
    local pkg="packer-plugin-$name" source="github.com/hashicorp/$name"
    for path in "$PACKER_PLUGIN_PATH/$source/${pkg}_v1.1.4_x"*_linux_amd64; do
        if [[ -x "$path" ]]; then return 0; fi
    done
    release "$pkg" 1.1.4 "$sha"
    local binaries=("$tmp/$pkg/$pkg"*)
    [[ ${#binaries[@]} == 1 && -f "${binaries[0]}" ]] || fail "Unexpected archive: $pkg"
    chmod 700 "${binaries[0]}"
    "$packer" plugins install --path "${binaries[0]}" "$source"
}

check_base() {
    local dir=$1 sum
    sum=$(awk -v file="$base" '$2 == file {print $1; exit}' "$dir/SHA512SUMS")
    [[ "$sum" =~ ^[a-fA-F0-9]{128}$ ]] || fail "No SHA512 for $base"
    (cd "$dir" && printf '%s  %s\n' "$sum" "$base" | sha512sum --check)
}

mkdir -p "$lab/bin" "$lab/base" "$PACKER_PLUGIN_PATH"
if [[ ! -x "$lab/venv/bin/python" ]]; then
    python3 -m venv "$lab/venv"
fi
if [[ ! -x "$lab/venv/bin/ansible-playbook" ]] ||
    ! "$lab/venv/bin/python" -B -c 'from importlib.metadata import version; exit(version("ansible-core") != "2.17.14")'; then
    "$lab/venv/bin/python" -m pip install --disable-pip-version-check ansible-core==2.17.14
fi

if [[ ! -x "$packer" ]] || ! "$packer" version | grep -Eq '^Packer v1\.11\.2$'; then
    release packer 1.11.2 ced13efc257d0255932d14b8ae8f38863265133739a007c430cae106afcfc45a
    install -m 700 "$tmp/packer/packer" "$packer"
fi
plugin qemu 9e9a6528b130841fe2d95f87548efec1db9e7f3048be90b6da0a8ffcf1ba72ab
plugin ansible 89081ecf732e0ae7d0b95793a9b06fab8890e33a11014633d42d37577abec44c

if [[ -s "$lab/base/$base" && -s "$lab/base/SHA512SUMS" ]]; then
    check_base "$lab/base"
else
    download "$cloud/SHA512SUMS" SHA512SUMS
    download "$cloud/$base" "$base"
    check_base "$tmp"
    mv "$tmp/$base" "$tmp/SHA512SUMS" "$lab/base/"
fi
echo "Ready. Run: source scripts/env.sh"
