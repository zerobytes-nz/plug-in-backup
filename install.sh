#!/usr/bin/env bash
# Set up plug-in-backup for your user. Does not need sudo, and never formats
# or changes a drive. Safe to run again: it keeps your settings.
#
#   install.sh             set up
#   install.sh uninstall   remove the plug-in window (keeps settings and backups)
set -euo pipefail
die() { echo "ERROR: $*" >&2; exit 1; }

HERE=$(dirname "$(realpath "$0")")
APP=$HOME/.local/share/plug-in-backup
CONFIG=$HOME/.config/plug-in-backup/config.sh
UNITS=$HOME/.config/systemd/user
MENU=$HOME/.local/share/applications/plug-in-backup-view.desktop

if [ "${1:-}" = uninstall ]; then
  systemctl --user disable plug-in-backup.service 2>/dev/null || true
  rm -f "$UNITS/plug-in-backup.service" "$MENU"
  systemctl --user daemon-reload
  echo "Removed. Your backups and settings were left alone. The scripts are still in $APP"
  exit
fi
[ $# -eq 0 ] || die "usage: install.sh [uninstall]"

missing=()
for t in gpg tar zstd findmnt udisksctl flock lsblk systemctl; do command -v "$t" >/dev/null || missing+=("$t"); done
[ "${#missing[@]}" -eq 0 ] || die "please install these first (see the README): ${missing[*]}"

# Which terminal window should ask the question?
if   command -v konsole        >/dev/null; then TERMINAL="$(command -v konsole) --nofork -e"
elif command -v gnome-terminal >/dev/null; then TERMINAL="$(command -v gnome-terminal) --wait --"
elif command -v xterm          >/dev/null; then TERMINAL="$(command -v xterm) -e"
else TERMINAL=; fi
TERMINAL=${BACKUP_TERMINAL:-$TERMINAL}
[ -n "$TERMINAL" ] || die "no known terminal found. Set one, for example: BACKUP_TERMINAL='/usr/bin/xterm -e' ./install.sh"

if [ -f "$CONFIG" ]; then
  echo "Keeping your settings in $CONFIG"
else
  echo "Plug in your backup drive. These are the drives this PC can see:"
  echo
  lsblk -o NAME,SIZE,FSTYPE,LABEL,UUID,TRAN,MOUNTPOINT -e 7
  echo
  read -rp "Paste the UUID of your backup drive: " uuid || die "no UUID given"
  [[ $uuid =~ ^[0-9A-Za-z-]+$ ]] || die "that does not look like a UUID"
  [ -e "/dev/disk/by-uuid/$uuid" ] || die "no connected drive has that UUID"
  for m in / /home /boot /boot/efi; do
    [ "$(findmnt -no UUID "$m" 2>/dev/null)" != "$uuid" ] || die "that is this PC's own drive ($m), not an external one"
  done
  if [ "$(lsblk -dno FSTYPE "/dev/disk/by-uuid/$uuid")" = vfat ]; then
    echo "Note: this drive is FAT32, which can't hold a backup file over 4 GB."
  fi
  mkdir -p "$(dirname "$CONFIG")"
  sed "s/PASTE-YOUR-UUID/$uuid/" "$HERE/config.example.sh" > "$CONFIG"
  chmod 600 "$CONFIG"
fi
uuid=$(cd "$HOME"; source "$CONFIG"; printf '%s' "$DRIVE_UUID")
device=$(systemd-escape -p --suffix=device "/dev/disk/by-uuid/$uuid")

mkdir -p "$APP" "$UNITS" "$(dirname "$MENU")"
for f in backup.sh restore.sh view-backup.sh; do install -m 700 "$HERE/$f" "$APP/$f"; done

systemctl --user disable plug-in-backup.service 2>/dev/null || true   # in case the drive changed
cat > "$UNITS/plug-in-backup.service" <<END
[Unit]
Description=Ask to back up when the backup drive is plugged in

[Service]
Type=exec
# At login the desktop may not be ready yet
ExecStartPre=/bin/sh -c 'for i in \$(seq 60); do systemctl --user -q is-active graphical-session.target && exit 0; sleep 1; done; exit 1'
ExecStart=$TERMINAL "$APP/backup.sh" window

[Install]
WantedBy=$device
END
cat > "$MENU" <<END
[Desktop Entry]
Type=Application
Name=View backup
Comment=Look inside a backup, then delete the temporary copy
Exec="$APP/view-backup.sh"
Icon=drive-harddisk
Terminal=true
Categories=Utility;
END
systemctl --user daemon-reload
systemctl --user enable plug-in-backup.service

echo
echo "Ready. Next:"
echo "  1. Choose what to back up:   nano $CONFIG"
echo "  2. Do the first backup:      $APP/backup.sh"
echo "  3. Optional, use keychain:   $APP/backup.sh remember"
echo "  4. Unplug the drive, plug it back in, and the window should open."
