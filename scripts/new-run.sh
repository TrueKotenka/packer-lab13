set -eu
umask 077
mkdir -p "$LAB_HOME/runs"
LAB_RUN="$(mktemp -d "$LAB_HOME/runs/$(date +%Y%m%d-%H%M%S)-XXXX")"
export LAB_RUN
ssh-keygen -q -t ed25519 -C lab13-build -N "" -f "$LAB_RUN/build_key"
ssh-keygen -q -t ed25519 -C lab13-guest -N "" -f "$LAB_RUN/vm_key"
printf '%s\n' "$LAB_RUN" > "$LAB_HOME/current"
echo "LAB_RUN=$LAB_RUN"
echo "Accelerator: $LAB_ACCEL"
