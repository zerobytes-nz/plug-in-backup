# plug-in-backup

Plug in your backup drive. Your PC asks if you want to back up. You say yes or no.

A few small bash scripts for Linux. No subscription, no account, no background app.

- **Asks first.** Nothing runs until you type `y`.
- **Encrypted.** AES-256 with `gpg`, so a lost drive isn't a data leak.
- **Checked.** Each backup is read back before an older one is removed.
- **Easy to look inside.** Unpacks a temporary copy, opens it in your file manager, then deletes it.
- **Not locked in.** You can restore with standard tools, without these scripts.

## Set up

You need a Linux desktop with systemd, and an external drive you can already save files to. FAT32 drives can't hold a backup file over 4 GB.

Debian or Ubuntu:

```bash
sudo apt install git gnupg zstd udisks2 libsecret-tools
```

Fedora:

```bash
sudo dnf install git gnupg2 zstd udisks2 libsecret
```

Get the scripts, and read them before you run them:

```bash
git clone https://github.com/zerobytes-nz/plug-in-backup.git && cd plug-in-backup
```

Plug in your drive, then:

```bash
./install.sh
```

It lists your drives and asks which one to use. It never formats or erases a drive. Backups go in their own `plug-in-backup` folder, so other files on the drive are left alone.

Choose what to back up:

```bash
nano ~/.config/plug-in-backup/config.sh
```

Do the first backup by hand, and pick a long passphrase:

```bash
~/.local/share/plug-in-backup/backup.sh
```

After that, plugging in the drive opens a window that asks.

## What to keep, and how many

There are two lists in the settings:

| List | Good for | What happens |
| --- | --- | --- |
| `HISTORY` | Documents, keys, settings | A new dated file each time. The newest 30 are kept. |
| `OVERWRITE` | Images, game assets, other big things that rarely change | One copy, replaced each time. |

If the overwrite backup suddenly shrinks by more than half, the old one is kept too.

## Use your keychain (optional)

Save the passphrase in GNOME Keyring or KDE Wallet so you aren't asked each time:

```bash
~/.local/share/plug-in-backup/backup.sh remember
```

Programs running under your login can read it while the keychain is unlocked. To remove it, use `backup.sh forget`.

**Always keep a copy of the passphrase somewhere other than this PC.** Without it, nobody can open the backups, including you.

## Look inside or restore

Open **View backup** from your app menu, double-click `view-backup.sh` on the drive, or run:

```bash
~/.local/share/plug-in-backup/view-backup.sh
```

If a double-click opens the script as text, your file manager is set not to run scripts. Use the command instead.

To unpack a backup into a new folder:

```bash
~/.local/share/plug-in-backup/restore.sh
```

To only list the file names:

```bash
~/.local/share/plug-in-backup/restore.sh list
```

On a new PC, open a terminal in the `plug-in-backup` folder on the drive and run `bash restore.sh`. With no scripts at all:

```bash
mkdir restored && gpg -d history-DATE.tar.zst.gpg | tar --zstd -x -C restored
```

## Prefer to use AI?

There are prompts for Claude Code on [Linux](prompts/linux.md) and [Windows](prompts/windows.md).

## Good to know

- File names on the drive show when you backed up, but not what is inside.
- This is one extra copy in one place. For anything you can't lose, keep another copy somewhere else.
- Unplug the drive when the backup is done. A drive that is always connected can be lost along with the PC.
- To remove the plug-in window: `./install.sh uninstall`. Your backups are left alone.
- Tested on Debian 13 with KDE, using a real drive. The keychain option and other desktops should work, but haven't been tried on a real setup yet.

## Licence

[MIT](LICENSE). Made by [Zero Bytes](https://zerobytes.nz).
