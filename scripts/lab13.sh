#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
mode=${1:-shots}
case "$mode" in
  shots|run|resume|start|stop|check|tools) ;;
  *) echo "Usage: lab13.cmd [shots|run|resume|start|stop|check|tools]" >&2; exit 2;;
esac
if [[ "$mode" == shots || "$mode" == run || "$mode" == tools ]]; then
  bash scripts/setup.sh
fi
source scripts/env.sh
[[ $EUID != 0 ]] || { echo "Run as a regular Linux user." >&2; exit 1; }
mkdir -p "$LAB_HOME" evidence/screenshots
exec 9>"$LAB_HOME/lock"
flock -n 9 || { echo "Another lab13 session is active." >&2; exit 1; }

interactive=false
if [[ $mode == shots || $mode == resume ]]; then interactive=true; fi
screen() {
  if $interactive && [[ -t 1 ]]; then printf '\033[2J\033[H'; fi
  printf '\n%s\n\n' "$1"
}
photo() {
  if $interactive; then
    printf '\n[%s.png]  Screenshot, then Enter > ' "$1"
    read -r
  fi
}
versions() {
  packer version
  packer plugins installed
  ansible-playbook --version | sed -n '1p'
  qemu-system-x86_64 --version | sed -n '1p'
  echo "Accelerator: $LAB_ACCEL"
}
if [[ $mode == tools ]]; then versions; exit; fi
is_running() {
  local pid
  [[ -n ${LAB_RUN:-} && -f $LAB_RUN/vm/qemu.pid ]] || return 1
  pid=$(cat "$LAB_RUN/vm/qemu.pid")
  [[ $pid =~ ^[0-9]+$ && -r /proc/$pid/cmdline ]] || return 1
  grep -Fzxq "file=$LAB_RUN/vm/disk.qcow2,format=qcow2,if=virtio" "/proc/$pid/cmdline"
}
play() {
  printf '\n$ ansible-playbook -i ansible/inventory.ini ansible/%s.yml\n' "$1"
  ansible-playbook -i ansible/inventory.ini "ansible/$1.yml" 9>&-
}
stop_vm() {
  if is_running; then
    play stop
    for i in {1..60}; do is_running || return 0; sleep 1; done
    echo "Guest has not powered off yet." >&2
    return 1
  fi
  echo "The current lab13 VM is already off."
}
http_test() {
  curl --noproxy '*' --max-time 12 -fsSi http://127.0.0.1:13080/
  curl --noproxy '*' --max-time 12 -fsSi http://127.0.0.1:13080/health
}
if [[ $mode == stop ]]; then stop_vm; exit; fi
if [[ $mode == shots || $mode == run ]]; then
  if is_running; then echo "Use lab13.cmd resume or lab13.cmd stop first." >&2; exit 1; fi
  python3 - <<'PY'
import socket
for port in (13222, 13080):
    with socket.socket() as s:
        if s.connect_ex(('127.0.0.1', port)) == 0:
            raise SystemExit(f'Port {port} is busy. No VM created.')
PY
  source scripts/new-run.sh
fi
: "${LAB_RUN:?Start with lab13.cmd shots}"
[[ "$LAB_RUN" == "$LAB_HOME"/runs/* && -d $LAB_RUN ]] || exit 1
export ANSIBLE_SSH_CONTROL_PATH_DIR="$LAB_RUN/cp"
if [[ $mode == start || $mode == check ]]; then
  play deploy
  http_test
  if [[ $mode == check ]]; then play reboot; play deploy; http_test; fi
  exit
fi
if [[ $mode != resume ]]; then
  screen "01   Packer and Ansible   |   packer init .   |   packer validate ."
  versions
  packer init .
  packer validate .
  for file in bake deploy reboot stop; do
    ansible-playbook -i ansible/inventory.ini --syntax-check "ansible/$file.yml"
  done
  photo 01-validate
fi
if [[ ! -s $LAB_RUN/image/SHA256SUMS ]]; then
  if [[ -e $LAB_RUN/image ]]; then
    echo "Build incomplete. Keep this run and start a fresh one with lab13.cmd shots." >&2
    exit 1
  fi
  [[ $mode != resume ]] || { packer init .; packer validate .; }
  screen 'packer build -color=false .'
  packer build -color=false . 2>&1 | tee "$LAB_RUN/build.log"
  (cd "$LAB_RUN/image"; sha256sum lab13.qcow2 > SHA256SUMS)
  chmod 400 "$LAB_RUN/image/lab13.qcow2"
fi
cd "$LAB_RUN"
screen '02   packer build .   |   Ansible provisioner   |   ansible/bake.yml'
grep -E "Provisioning with Ansible|PLAY |TASK |ok=" build.log
photo 02-provision
screen '03   packer build .   |   qemu-img check lab13.qcow2   |   sha256sum -c SHA256SUMS'
tail -n 8 build.log
(cd image; qemu-img check lab13.qcow2; sha256sum -c SHA256SUMS; cat SHA256SUMS)
photo 03-image
cd - >/dev/null

log=deploy
if [[ -f $LAB_RUN/deploy.log ]] && grep -q 'PLAY RECAP' "$LAB_RUN/deploy.log"; then log=resume; fi
play deploy 2>&1 | tee "$LAB_RUN/$log.log"
is_running
screen "04   ansible-playbook -i ansible/inventory.ini ansible/deploy.yml   |   $log.log"
tail -n 17 "$LAB_RUN/$log.log"
photo 04-deploy
screen '05   qemu-img info -U vm/disk.qcow2   |   ps -C qemu-system-x86_64 -o pid,etime,comm'
(cd "$LAB_RUN"; qemu-img info -U vm/disk.qcow2)
ps -C qemu-system-x86_64 -o pid,etime,comm
photo 05-disk
screen '06   curl -i http://127.0.0.1:13080/    +    curl -i http://127.0.0.1:13080/health'
http_test | tee "$LAB_RUN/http.log"
photo 06-http

play reboot 2>&1 | tee "$LAB_RUN/reboot.log"
screen '07   ansible-playbook -i ansible/inventory.ini ansible/reboot.yml'
tail -n 19 "$LAB_RUN/reboot.log"
photo 07-reboot

pid_before=$(cat "$LAB_RUN/vm/qemu.pid")
play deploy 2>&1 | tee "$LAB_RUN/repeat.log"
is_running
test "$(cat "$LAB_RUN/vm/qemu.pid")" = "$pid_before"
test "$(grep -Ec '^(lab13|localhost) +: ok=[0-9]+ +changed=0 +unreachable=0 +failed=0' "$LAB_RUN/repeat.log")" = 2
screen "08   QEMU PID from $log.log   |   ansible-playbook -i ansible/inventory.ini ansible/deploy.yml"
grep 'QEMU PID=' "$LAB_RUN/$log.log"
tail -n 16 "$LAB_RUN/repeat.log"
curl --noproxy '*' --max-time 12 -fsSi http://127.0.0.1:13080/health
photo 08-repeat
stop_vm
echo "Image: $LAB_RUN/image/lab13.qcow2"
