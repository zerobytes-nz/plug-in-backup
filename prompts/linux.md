# Claude Code prompt: Linux

Run Claude Code in a copy of this repo and paste this in. Read the plan before you approve anything, and never type your passphrase into the chat.

```
Help me set up plug-in-backup from this repo on this PC.

- Read the README and every script first, and tell me in plain words what they do.
- Check my distro, desktop, terminal and connected drives. If something won't work here, tell me before changing it.
- Ask me which drive to use, and never format, erase or repartition a drive.
- Help me choose what to back up. Look for things that are not already in a Git remote or cloud service: keys, .env files, documents, unpushed work. Don't open or print the contents of secret files.
- Sort them into HISTORY (things that change, keep dated copies) and OVERWRITE (big things that rarely change, keep one copy).
- Ask if I want the passphrase in my keychain. Give me the commands to run in my own terminal. Never ask for the passphrase in this chat.

Show me the plan before changing anything. When it's set up, walk me through the first backup, then restoring one file into a new folder to prove it works.
```
