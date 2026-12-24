# How Satchel works

Satchel is one SwiftUI app that talks to a local copy of [Ollama](https://ollama.com).

```
Satchel.app  ──►  Ollama engine (127.0.0.1, this Mac only)  ──►  model files
     │                                                              │
     └──────────────►  Satchel Data folder  ◄───────────────────────┘
```

## The Satchel Data folder

Everything lives in one folder, on the Mac or on a drive:

| Folder | Contents |
|---|---|
| `Conversations` | Your chats |
| `Memory` | What Satchel remembers about you and your instructions |
| `Documents` | Files you attached or that Satchel saved |
| `Generated` | Pictures created from text |
| `Models` | Language models downloaded through Ollama |
| `Engine` | The Ollama program, and the optional Kokoro voice |
| `Configuration` | Settings and the setup marker |
| `Backups` | Automatic backups of chats and memory |
| `Logs` | Engine log |

If the app itself sits on a writable drive (for example `/Volumes/MyDrive/Satchel.app`), that drive's **Satchel Data** folder is used automatically. Otherwise Satchel remembers the folder you chose.

## The engine

Satchel starts its own Ollama process with these settings, so it never uses or changes another Ollama installation:

- `OLLAMA_MODELS` points at your `Models` folder
- `OLLAMA_HOST` is `127.0.0.1` on a private port, so nothing else on the network can reach it
- only one model is loaded at a time, which keeps memory use low on 8 GB Macs

The engine is stopped when Satchel quits.

## Answering

For each message Satchel builds a prompt from your memory items, the recent conversation, any attached documents and, if switched on, web results. The model streams its reply back. In Code mode a code model is used if you installed one, and when you attach a picture the vision model reads it.

## Actions

When Actions is on (Settings), the model may request a tool such as "add a calendar event" or "write a file". Satchel shows what it wants to do and waits for your approval. **Changes** mode asks before anything that modifies something; **All** asks before everything.

## Setup

`Setup.swift` holds the folder logic, the engine download with checksum verification, and the helpers. `SetupView.swift` is the first-run wizard. The voice installer is a shell script embedded in `KokoroServer.swift`.
