# Source this file from the repository root.
export LAB_HOME="$HOME/.local/share/packer-lab13"
export PATH="$LAB_HOME/bin:$LAB_HOME/venv/bin:$PATH"
export CHECKPOINT_DISABLE=1 PACKER_PLUGIN_PATH="$LAB_HOME/plugins"
export PACKER_CACHE_DIR="$LAB_HOME/cache"
export LAB_BASE="$LAB_HOME/base/debian-12-genericcloud-amd64.qcow2"
export LAB_SUM="$(awk '$2=="debian-12-genericcloud-amd64.qcow2" {print $1}' "$LAB_HOME/base/SHA512SUMS")"
export LAB_ACCEL=tcg
if [[ -r /dev/kvm && -w /dev/kvm ]]; then export LAB_ACCEL=kvm; fi
export ANSIBLE_NOCOLOR=True ANSIBLE_PIPELINING=True
export ANSIBLE_SSH_CONTROL_PATH_DIR="$LAB_HOME/cp"
export ANSIBLE_RETRY_FILES_ENABLED=False
if [[ -f "$LAB_HOME/current" ]]; then
    export LAB_RUN="$(cat "$LAB_HOME/current")"
fi
