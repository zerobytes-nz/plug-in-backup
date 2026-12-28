# Claude Code prompt: Windows

The scripts in this repo are for Linux. This prompt asks Claude Code to build the same idea for Windows. It has not been tested yet, so read the plan carefully, and please open an issue to say how it went.

Never type your passphrase into the chat.

```
Set up an encrypted backup to my external drive that asks me whether to run each time I plug that drive in.

- First check my Windows edition and connected drives. Then ask me which drive and which folders to use.
- Never format, erase or repartition a drive, and don't turn on BitLocker without asking me.
- Use restic for the encrypted backups, with a PowerShell script. Identify the drive by its volume ID, not its drive letter, because the letter can change.
- Use Task Scheduler to start the script when the drive is connected, in a visible window that asks before doing anything. If a reliable plug-in trigger isn't available, tell me and suggest the simplest alternative.
- Help me choose what to back up. Look for things that are not already in a Git remote or cloud service. Don't open or print the contents of secret files.
- Ask if I want the passphrase saved in Windows Credential Manager. If I do, have me type it into a hidden prompt in my own terminal. Never ask me to type it in this chat, and never save it as plain text.
- Check each new backup before removing older ones. Keep the last 30.
- Give me a simple way to look inside a backup and copy files out.
- If anything fails, show a clear error and keep the old backups.

Show me the plan before changing anything. When it's done, restore one file into a new folder to prove it works, and give me the restore steps for a different computer.
```
