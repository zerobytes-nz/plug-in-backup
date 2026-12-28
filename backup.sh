#!/usr/bin/env bash
# Encrypted backup to one external drive.
#
#   backup.sh            back up now
#   backup.sh window     what the plug-in window runs: ask first, then back up
#   backup.sh remember   save the passphrase in your desktop's keychain
#   backup.sh forget     remove it from the keychain
#   backup.sh help       show this
#
# Settings: ~/.config/plug-in-backup/config.sh
# Restore without these scripts:  gpg -d FILE | tar --zstd -x -C SOME_FOLDER
set -euo pipefail
shopt -s nullglob
umask 077

HERE=$(dirname "$(realpath "$0")")
CONFIG=${PLUG_IN_BACKUP_CONFIG:-$HOME/.config/plug-in-backup/config.sh}
KEYCHAIN=(service plug-in-backup)

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARNING: $*" >&2; }

STAGE=
PARTIAL=
cleanup() {
  [ -z "$STAGE" ] || rm -rf "$STAGE"
  [ -z "$PARTIAL" ] || rm -f "$PARTIAL"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

load_config() {
  [ -f "$CONFIG" ] || die "no settings found at $CONFIG. Run install.sh first"
  cd "$HOME"                       # so wildcards in the settings match there
  KEEP=30 DRIVE_FOLDER=plug-in-backup HISTORY=() OVERWRITE=() EXCLUDE=()
  # Check it on its own first, so a typo gives a clear message
  bash -eu "$CONFIG" >/dev/null || die "there is a mistake in your settings (the line number is above).
Every note needs a # in front, and every list needs its closing bracket.
To fix it:  nano $CONFIG"
  # shellcheck source=config.example.sh
  source "$CONFIG"
  [ "${DRIVE_UUID:-PASTE-YOUR-UUID}" != PASTE-YOUR-UUID ] || die "set DRIVE_UUID in $CONFIG"
  [[ $DRIVE_FOLDER =~ ^[A-Za-z0-9_-]+$ ]] || die "DRIVE_FOLDER must be one folder name: letters, numbers, - and _"
  [[ $KEEP =~ ^[1-9][0-9]*$ ]] || die "KEEP must be a whole number, 1 or more"
}

find_drive() {
  local dev=/dev/disk/by-uuid/$DRIVE_UUID
  if ! findmnt -S "UUID=$DRIVE_UUID" >/dev/null; then
    [ -e "$dev" ] || die "the backup drive is not plugged in"
    udisksctl mount -b "$dev" >/dev/null
  fi
  DEST=$(findmnt -nfo TARGET -S "UUID=$DRIVE_UUID")
  [ -n "$DEST" ] || die "could not mount the backup drive"
  DEST=$DEST/$DRIVE_FOLDER
  mkdir -p "$DEST" 2>/dev/null && [ -w "$DEST" ] || die "you do not have permission to write to $DEST"
}

# The passphrase goes through a pipe, so it never shows in the process list
encrypt() {
  gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 \
      --symmetric --cipher-algo AES256 --s2k-digest-algo SHA512 --s2k-count 65011712 \
      --compress-algo none -o "$1" 3< <(printf '%s' "$PASS")
}
decrypt() {
  gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 -d "$1" \
      3< <(printf '%s' "$PASS")
}

# A small encrypted file on the drive tells us at once if the passphrase is
# right, so a typo can't lock you out of a new backup.
get_passphrase() {
  local check=$DEST/passphrase-check.gpg again
  if [ ! -e "$check" ]; then
    echo "First backup on this drive. Choose a long passphrase, and keep a copy"
    echo "somewhere other than this PC. Without it the backups can't be opened."
    while :; do
      read -rsp "New passphrase: " PASS || die "no passphrase given"; echo
      read -rsp "Type it again:  " again || die "no passphrase given"; echo
      [ -n "$PASS" ] && [ "$PASS" = "$again" ] && break
      echo "Those were empty or did not match. Try again."
    done
    echo ok | encrypt "$check"
    return
  fi
  if [ "${1:-}" != typed ] && PASS=$(secret-tool lookup "${KEYCHAIN[@]}" 2>/dev/null) && [ -n "$PASS" ]; then
    if decrypt "$check" >/dev/null 2>&1; then echo "Using the passphrase from your keychain."; return; fi
    echo "The passphrase in your keychain does not match this drive."
  fi
  for _ in 1 2 3; do
    read -rsp "Backup passphrase: " PASS || die "no passphrase given"; echo
    if [ -n "$PASS" ] && decrypt "$check" >/dev/null 2>&1; then return; fi
    echo "That is not the passphrase used on this drive."
  done
  die "three wrong passphrases"
}

# make_backup LABEL FILE ITEM...
make_backup() {
  local label=$1 file=$2 item items=() excludes=() need free rc
  shift 2
  for item in "$@"; do
    if [ -e "$item" ]; then items+=("./$item"); else echo "   skipping $item (not found)"; fi
  done
  [ "${#items[@]}" -gt 0 ] || { warn "$label: nothing to back up"; return 0; }
  for item in "${EXCLUDE[@]}"; do excludes+=(--exclude="$item"); done

  need=$(du -scB1 "${excludes[@]}" -- "${items[@]}" 2>/dev/null | tail -1 | cut -f1) || true
  free=$(df --output=avail -B1 "$DEST" | tail -1)
  echo "== $label: $(numfmt --to=iec "$need") to read, $(numfmt --to=iec "$free") free"
  [ "$need" -lt "$free" ] || die "$label: not enough space on the drive"

  PARTIAL=$file.partial
  # tar exits 1 if a file changed while it was being read. Higher is a real failure.
  { rc=0
    tar -c --warning=no-file-ignored "${excludes[@]}" -- "${items[@]}" || rc=$?
    [ "$rc" -le 1 ] || exit "$rc"
    [ "$rc" -eq 0 ] || warn "$label: some files changed while they were being copied"
  } | zstd -q -T0 -3 | encrypt "$PARTIAL"
  sync "$PARTIAL"

  # Read it all back before trusting it or removing anything older
  decrypt "$PARTIAL" | zstd -dqc | tar -t > "$STAGE/contents" || die "$label: the backup could not be read back"

  # If it shrank by more than half, files may have gone missing. Keep the old one.
  if [ -e "$file" ] && [ $(($(stat -c %s "$PARTIAL") * 2)) -lt "$(stat -c %s "$file")" ]; then
    warn "$label is less than half its previous size. Old copy kept as previous-${file##*/}"
    mv "$file" "$DEST/previous-${file##*/}"
  fi
  mv "$PARTIAL" "$file"; PARTIAL=
  echo "   checked: $(wc -l < "$STAGE/contents") entries, $(du -h "$file" | cut -f1)"
}

prune_history() {
  local old=("$DEST"/history-*.tar.zst.gpg)      # sorted by date, oldest first
  while [ "${#old[@]}" -gt "$KEEP" ]; do
    echo "   removing old backup: ${old[0]##*/}"
    rm -f -- "${old[0]}"; old=("${old[@]:1}")
  done
}

case ${1:-} in
  '') ;;
  help|-h|--help) sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p}' "$0"; exit ;;
  window)
    echo "Your backup drive is plugged in."
    read -rp "Back up now? [y/N] " answer || exit 0
    [[ $answer =~ ^[Yy]([Ee][Ss])?$ ]] || exit 0
    echo
    if bash "$0"; then echo; echo "Backup finished. Safely remove the drive before unplugging it."
    else echo; echo "THE BACKUP DID NOT FINISH. See the message above."; fi
    read -rp "Press Enter to close this window. " _ || true
    exit ;;
  remember)
    command -v secret-tool >/dev/null || die "the keychain tool is not installed. To install it:
  Debian or Ubuntu:  sudo apt install libsecret-tools
  Fedora:            sudo dnf install libsecret"
    load_config; find_drive
    [ -e "$DEST/passphrase-check.gpg" ] || die "do a backup first, so there is a passphrase to check against"
    get_passphrase typed
    printf '%s' "$PASS" | secret-tool store --label="Backup drive" "${KEYCHAIN[@]}" || die "could not save to the keychain"
    [ "$(secret-tool lookup "${KEYCHAIN[@]}")" = "$PASS" ] || die "the keychain did not save it"
    echo "Saved. Keep a copy off this PC too, for the day this PC is gone."
    exit ;;
  forget) secret-tool clear "${KEYCHAIN[@]}"; echo "Removed from your keychain."; exit ;;
  *) die "unknown option '$1'. Try: backup.sh help" ;;
esac

for t in gpg tar zstd findmnt udisksctl; do command -v "$t" >/dev/null || die "please install $t first"; done
load_config
exec 9> "${XDG_RUNTIME_DIR:-/tmp}/plug-in-backup-$UID.lock"
flock -n 9 || die "another backup is already running"
find_drive
get_passphrase
STAGE=$(mktemp -d)

make_backup history "$DEST/history-$(date +%Y%m%d-%H%M%S).tar.zst.gpg" "${HISTORY[@]}"
prune_history
[ "${#OVERWRITE[@]}" -eq 0 ] || make_backup overwrite "$DEST/overwrite.tar.zst.gpg" "${OVERWRITE[@]}"

# Put the restore scripts on the drive, so it can be opened on a new PC
for f in restore.sh view-backup.sh; do [ ! -e "$HERE/$f" ] || cp "$HERE/$f" "$DEST/$f"; done
sync -f "$DEST"
echo "Done. Backups are in $DEST"
