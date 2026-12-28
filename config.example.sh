# Settings for plug-in-backup. install.sh copies this to
# ~/.config/plug-in-backup/config.sh, which is the copy to edit.
# Paths are relative to your home folder. Put quotes around names with spaces.

# The drive to back up to. Find it with:  lsblk -o NAME,SIZE,LABEL,UUID
DRIVE_UUID="PASTE-YOUR-UUID"

# Backups go in this folder on the drive. Other files on the drive are left alone.
DRIVE_FOLDER="plug-in-backup"

# How many dated "history" backups to keep
KEEP=30

# Things that change. Every backup is a new dated file, and the oldest go
# once there are more than KEEP.
HISTORY=(
  Documents
  Desktop
  .ssh
  .gnupg
  .gitconfig
)

# Big things that rarely change, like images and game assets. There is one
# copy, replaced each time. Leave the list empty to skip it.
OVERWRITE=(
  Pictures
)

# Things you can rebuild or download again
EXCLUDE=(
  node_modules
  .cache
  __pycache__
)
