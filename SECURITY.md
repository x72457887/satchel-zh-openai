# Security

If you find a security problem, please do not open a public issue. Use GitHub's private vulnerability reporting (the **Security** tab of this repository, then **Report a vulnerability**).

Useful things to include: what you found, how to reproduce it, and which version you used.

## What to know

- Satchel runs the language model locally and does not send chats anywhere.
- The release app is signed ad hoc and is **not notarised** by Apple.
- The Actions feature can run commands and edit files. It is off by default and asks for approval, but you should only turn it on if you accept that a model can make mistakes.

## How actions are protected

Actions are off by default. When they are on:

- Every command, script, file write, shortcut, keystroke and mail or calendar change asks first, and the window shows exactly what will happen.
- Risky commands and scripts get a plain-language warning, default to Deny and cannot be allowed for the whole chat.
- Reading or writing password, key, command-history and startup files always asks.
- Commands that would wipe a disk or a whole home folder are refused. This list is a safety net and cannot catch every way of deleting files. The approval window is the real safeguard, so read it.
- After Satchel reads an email, a file, a web page or an attachment, running commands, scripts, shortcuts and typing are switched off for the rest of that message. Text inside such content could contain instructions meant to trick a model.
- The local engine listens only on this Mac (127.0.0.1). Other programs on your Mac can still talk to it.
- The action log hides values that look like passwords, tokens or keys. It still records what was run, so do not put secrets in commands.

## Known limits

- Not notarised, so macOS warns the first time. See the README for the safe ways to open it.
- If the drive is unplugged and you quit before plugging it back in, changes made while it was away are lost. Satchel will not save them to your Mac without asking.
- The download checksum comes from the same place as the download, so it detects damage but not tampering.

