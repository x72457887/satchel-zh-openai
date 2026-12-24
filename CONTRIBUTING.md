# Contributing

Thanks for wanting to help.

## Reporting a problem

Open an issue and include your macOS version, your Mac's chip and memory, the model you chose, whether your Satchel Data folder is on the Mac or a drive, and what you expected to happen. Please do not paste private chat content.

## Making a change

1. Fork the repository and create a branch.
2. Build with `scripts/build_app.sh` (needs the Xcode Command Line Tools).
3. Keep changes small and explain them in the pull request.
4. The **Build** workflow must pass.

## Guidelines

- Satchel is local first. Do not add network calls, analytics or accounts without a clear opt-in and a note in `docs/privacy.md`.
- Anything that changes the user's data or controls other apps must ask for approval first.
- Keep it working on an 8 GB Mac with a small model.
- Write user-facing text in plain language.
