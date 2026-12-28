#!/usr/bin/env bash
# Open or restore a backup. Never writes over existing files.
#
#   restore.sh         unpack a backup into a new folder
#   restore.sh view    look inside: unpack a temporary copy, open it in the
#                      file manager, and delete it when you are done
#   restore.sh list    show the file names without unpacking anything
#
# backup.sh keeps a copy of this on the drive, so on a new PC you can open a
# terminal in that folder and run:  bash restore.sh
# Needs: gpg, tar, zstd
set -euo pipefail
shopt -s nullglob
umask 077

die() { echo "ERROR: $*" >&2; exit 1; }
MODE=${1:-restore}
case $MODE in
  restore|view|list) ;;
  help|-h|--help) sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p}' "$0"; exit ;;
  *) die "usage: restore.sh [view|list]" ;;
esac

# Double-clicked in a file manager? Then there is no terminal, so open one.
if [ ! -t 0 ] && [ ! -t 1 ] && [ ! -t 2 ] && [ ! -p /dev/stdin ]; then
  run=(bash "$(realpath "$0")" "$MODE")
  # "view" already waits before it closes. The others need a pause at the end.
  [ "$MODE" = view ] || run=(bash -c '"$@"; read -rp "Press Enter to close this window. " _' _ "${run[@]}")
  if   command -v konsole        >/dev/null; then exec konsole -e "${run[@]}"
  elif command -v gnome-terminal >/dev/null; then exec gnome-terminal -- "${run[@]}"
  elif command -v xterm          >/dev/null; then exec xterm -e "${run[@]}"
  fi
  die "please run this in a terminal"
fi

VIEW=
cleanup() {
  local rc=$?
  trap '' HUP INT TERM
  if [ -n "$VIEW" ]; then
    chmod -R u+rwX "$VIEW" 2>/dev/null || true
    rm -rf "$VIEW" && echo "Temporary copy deleted."
  fi
  [ "$MODE" != view ] || [ "$rc" -eq 0 ] || [ ! -t 0 ] || read -rp "Press Enter to close this window. " _ || true
}
trap cleanup EXIT
trap 'exit 129' HUP INT TERM

for t in gpg tar zstd; do command -v "$t" >/dev/null || die "please install $t first"; done

# Use this script's own folder if it holds backups, otherwise find the drive
DIR=$(dirname "$(realpath "$0")")
files=("$DIR"/*.tar.zst.gpg)
if [ "${#files[@]}" -eq 0 ]; then
  CONFIG=${PLUG_IN_BACKUP_CONFIG:-$HOME/.config/plug-in-backup/config.sh}
  [ -f "$CONFIG" ] || die "no backups here. Run the copy of restore.sh that is on the backup drive"
  DRIVE_UUID=$(cd "$HOME"; source "$CONFIG"; printf '%s' "$DRIVE_UUID")
  DRIVE_FOLDER=$(cd "$HOME"; DRIVE_FOLDER=plug-in-backup; source "$CONFIG"; printf '%s' "$DRIVE_FOLDER")
  if ! findmnt -S "UUID=$DRIVE_UUID" >/dev/null; then
    [ -e "/dev/disk/by-uuid/$DRIVE_UUID" ] || die "the backup drive is not plugged in"
    udisksctl mount -b "/dev/disk/by-uuid/$DRIVE_UUID" >/dev/null
  fi
  DIR=$(findmnt -nfo TARGET -S "UUID=$DRIVE_UUID")/$DRIVE_FOLDER
  files=("$DIR"/*.tar.zst.gpg)
fi
[ "${#files[@]}" -gt 0 ] || die "no backups found in $DIR"

echo "Backups in $DIR:"
for i in "${!files[@]}"; do
  printf '%3d) %-34s %6s   %s\n' $((i + 1)) "$(basename "${files[i]}" .tar.zst.gpg)" \
    "$(du -h "${files[i]}" | cut -f1)" "$(date -r "${files[i]}" '+%d %b %Y %H:%M')"
done
read -rp "Which one? [1-${#files[@]}] " n || die "nothing chosen"
[[ $n =~ ^[0-9]{1,4}$ ]] && ((10#$n >= 1 && 10#$n <= ${#files[@]})) || die "not a number from the list"
file=${files[10#$n - 1]}
name=$(basename "$file" .tar.zst.gpg)

only=
if [ "$MODE" != list ]; then
  echo
  echo "Unpack everything, or just one file or folder? For example: Documents/taxes"
  read -rp "Path inside your home folder (Enter for everything): " only
  only=${only#"$HOME"/}; only=${only#\~/}; only=${only#./}; only=${only%/}
fi

if [ "$MODE" = restore ]; then
  default=$HOME/restored-$name
  read -rp "Restore into (Enter for $default): " target
  target=${target:-$default}; target=${target/#\~\//$HOME/}
  [ ! -e "$target" ] || [ -d "$target" ] || die "$target is a file"
  [ -z "$(ls -A "$target" 2>/dev/null)" ] || die "$target is not empty, choose a new folder"
fi

decrypt() {
  gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 -d "$1" 3< <(printf '%s' "$PASS")
}
check=$DIR/passphrase-check.gpg
if [ -e "$check" ] && PASS=$(secret-tool lookup service plug-in-backup 2>/dev/null) &&
   [ -n "$PASS" ] && decrypt "$check" >/dev/null 2>&1; then
  echo "Using the passphrase from your keychain."
else
  for try in 1 2 3; do
    read -rsp "Backup passphrase: " PASS || die "no passphrase given"; echo
    [ -e "$check" ] || break
    decrypt "$check" >/dev/null 2>&1 && break
    echo "That is not the passphrase used on this drive."
    [ "$try" -lt 3 ] || die "three wrong passphrases"
  done
fi

if [ "$MODE" = list ]; then
  decrypt "$file" | tar --zstd -t
  exit
fi

if [ "$MODE" = view ]; then
  # Clear copies left by a crash (the number in the name is the process that made it)
  for d in /dev/shm/backup-view.* "$HOME"/.cache/backup-view.*; do
    pid=${d#*/backup-view.}; pid=${pid%%.*}
    [ ! -O "$d" ] || kill -0 "$pid" 2>/dev/null || { chmod -R u+rwX "$d"; rm -rf "$d"; }
  done
  # Keep the copy in memory when there is plenty, so it never touches the disk
  size=$(stat -c %s "$file")
  mem=$(awk '/^MemAvailable/ {print $2 * 1024}' /proc/meminfo)
  shm=$(df --output=avail -B1 /dev/shm 2>/dev/null | tail -1)
  if [ $((size * 4)) -lt "$mem" ] && [ $((size * 3)) -lt "${shm:-0}" ]; then base=/dev/shm
  else base=$HOME/.cache; mkdir -p "$base"; fi
  VIEW=$(mktemp -d "$base/backup-view.$$.XXXXXX")
  target=$VIEW
fi

mkdir -p "$target"
echo "Unpacking, please wait..."
if ! decrypt "$file" | tar --zstd -xp -C "$target" ${only:+-- "./$only"}; then
  [ "$MODE" = view ] || rmdir "$target" 2>/dev/null || echo "Anything already unpacked is in $target" >&2
  die "that did not finish${only:+. Check that '$only' is in this backup}"
fi

if [ "$MODE" = view ]; then
  ${BACKUP_VIEWER:-xdg-open} "$target" >/dev/null 2>&1 &
  echo "Opened in your file manager. Turn on hidden files there (Ctrl+H) to see ones like .ssh."
  echo "This is a temporary copy. Copy out anything you want to keep."
  echo
  read -rp "Press Enter here when you are done, and the copy will be deleted. " _ || true
  exit 0
fi
echo "Done. Your files are in $target"
echo "They are no longer encrypted, so delete that folder when you have what you need."
