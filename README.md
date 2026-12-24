<div align="center">

<img src="docs/assets/banner.svg" width="100%" alt="Satchel. An AI that stays in your bag. Private, on your Mac, free and open source.">

<br>

[![Build](https://github.com/art-ship-it/satchel/actions/workflows/build.yml/badge.svg)](https://github.com/art-ship-it/satchel/actions/workflows/build.yml)
[![Tests](https://github.com/art-ship-it/satchel/actions/workflows/tests.yml/badge.svg)](https://github.com/art-ship-it/satchel/actions/workflows/tests.yml)
[![Latest release](https://img.shields.io/github/v/release/art-ship-it/satchel?color=F26A1B&label=release)](https://github.com/art-ship-it/satchel/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-2B1B13)](#get-satchel)
[![Apple silicon](https://img.shields.io/badge/Apple%20silicon-M1%20and%20newer-2B1B13)](#get-satchel)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-F26A1B)](LICENSE)

**[Website](https://art-ship-it.github.io/satchel/)** &nbsp;|&nbsp; **[Get Satchel](#get-satchel)** &nbsp;|&nbsp; [Features](#what-it-does) &nbsp;|&nbsp; [Safety](#safe-by-design) &nbsp;|&nbsp; [Privacy](#privacy) &nbsp;|&nbsp; [Help](#troubleshooting)

<br>

<img src="docs/screenshots/chat.png" width="860" alt="The Satchel chat window: a list of saved chats on the left and a conversation on the right.">

</div>

<br>

<table>
  <tr>
    <td width="33%" valign="top">
      <h3>Private</h3>
      The model runs on your Mac. There is no account, no tracking and no cloud AI. Your chats never leave your computer.
    </td>
    <td width="33%" valign="top">
      <h3>Portable</h3>
      Keep everything on your Mac, or on a USB drive you carry with you. Plug it into another Apple silicon Mac and carry on.
    </td>
    <td width="33%" valign="top">
      <h3>Free</h3>
      Open source under the MIT licence. It runs well on an 8 GB MacBook Air with a small model and uses bigger ones if you have the memory.
    </td>
  </tr>
</table>

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## Get Satchel

You need a Mac with **Apple silicon** (M1 or newer) and **macOS 14 (Sonoma) or newer**. Pick one of the two ways below.

### Option 1: one line in Terminal (easiest)

1. Press **Cmd + Space**, type **Terminal** and press **Enter**.
2. Paste this line and press **Enter**:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/art-ship-it/satchel/main/install.sh)"
```

Satchel is downloaded, checked, placed in `~/Applications` (the Applications folder inside your home folder) and opened. It **does not ask for an administrator password**, and it avoids the macOS "unverified developer" warning.

<details>
<summary><b>Want it on a USB drive instead?</b></summary>

<br>

Add the drive after the line, like this:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/art-ship-it/satchel/main/install.sh)" -- --to "/Volumes/YourDrive"
```

</details>

### Option 2: download it yourself

1. Open the **[latest release](https://github.com/art-ship-it/satchel/releases/latest)**.
2. Under **Assets**, download **`Satchel-arm64.zip`**.
3. Double-click the zip, then drag **Satchel.app** wherever you like: Applications, a folder, or a USB drive.
4. Open it. If macOS blocks it, use the one command in [the first-launch warning](#macos-says-it-cannot-be-opened).

> [!TIP]
> **Which file do I need?** Only `Satchel-arm64.zip` (or the `.dmg` if you like drag-to-Applications disk images). Ignore the others: the `.sha256` file is a safety check used by the installer, and "Source code" is for developers.

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## First-time setup

The first time you open Satchel, a short setup guides you. It needs the internet **once**, to download the engine and a model.

<table align="center">
  <tr>
    <td align="center" width="50%"><img src="docs/screenshots/setup.png" alt="The Welcome page of the first-run setup"><br><sub>A short guided setup, with no administrator password.</sub></td>
    <td valign="top" width="50%">

| Step | What happens |
|---|---|
| **1. Welcome** | A quick hello. |
| **2. Where to keep your data** | A folder on this Mac, or a USB or external drive. Satchel creates a **Satchel Data** folder there. |
| **3. Engine** | Satchel downloads the Ollama engine into your folder and checks it is genuine. |
| **4. Model** | Pick a chat model. Satchel suggests one that fits your Mac's memory. |
| **5. Make it yours** | Your name, anything it should always remember, and an optional offline voice. |
| **6. Done** | Press Start and say hello. |

</td>
  </tr>
</table>

Downloads that are interrupted by a dropped connection are retried and carry on from where they stopped.

### Mac or USB drive?

| | Folder on the Mac | Folder on a USB or external drive |
|---|---|---|
| Speed | Fastest | Depends on the drive. An SSD is best. |
| Portable | No | Yes. Plug into another Apple silicon Mac. |
| Storage used | Your Mac's disk | The drive. Models are several GB. |
| Where your data lives | On the Mac | On the drive only |

For a drive, use **APFS** or **Mac OS Extended**. exFAT and FAT drives can lose file permissions and are slower. The drive must not be read-only. Use **Safe Eject** in the sidebar so everything is saved before you unplug it.

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## What it does

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>💬 Chat</h3>
      Saved, searchable, renamable conversations. <b>Talk</b> mode for everyday questions and <b>Code</b> mode with a code panel and colour-highlighted code. Replies appear <b>word by word</b> as they are written, and long chats are trimmed sensibly to fit the model.
    </td>
    <td width="50%" valign="top">
      <h3>🧠 Memory</h3>
      Things you want Satchel to always remember, with categories, search and editing. It picks the memories that matter for each question, so it stays quick and on topic. You decide what is kept.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <h3>📎 Documents and pictures</h3>
      Attach or drag in PDF, Word, <b>Excel</b> and <b>PowerPoint</b> files, text, code and images. Very large and non-text files are handled safely. Pictures are read by a vision model.
    </td>
    <td valign="top">
      <h3>🎙 Voice</h3>
      Dictate in your own language with the microphone. Have replies read aloud with the standard Mac voice or an optional natural offline voice (Kokoro) with speed and pitch controls.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <h3>⚡ Quick Ask</h3>
      Press <b>Control + Option + Space</b> anywhere for a small question bar. It is separate from your chats and is not saved.
    </td>
    <td valign="top">
      <h3>🎨 Light and Dark</h3>
      <b>Satchel Light</b> and <b>Satchel Dark</b>, more colour presets, and a switch to follow your Mac's appearance automatically.
    </td>
  </tr>
</table>

### Optional extras (all off until you switch them on)

| | |
|---|---|
| 🔎 **Web search** | Searches DuckDuckGo and Wikipedia with no account. Only your search words leave the Mac. |
| 🛠 **Actions** | Add calendar events, draft emails, work with files in your folder, run commands and run your own Shortcuts. It **always shows what it will do and asks first**. See [Safe by design](#safe-by-design). |
| 🔌 **Connections** | Optional, built-in links to GitHub, Google Docs, Sheets and Slides, Reminders, Contacts, Notes, a notes folder, Notion, Todoist and your own web services. See [Connections](#connections). |
| 📰 **Summaries** | `/summarize` a link or a topic and get a short, sourced summary. See [Summaries](#summaries). |
| 🖼 **Pictures from text** | A built-in picture maker (Bonsai, **experimental**) that runs on your Mac with no other app, or the free [Draw Things](https://drawthings.ai) app. See [Image generation](#image-generation). |

### Look and feel

<div align="center">
<img src="docs/screenshots/themes.png" width="860" alt="Satchel Light on the left and Satchel Dark on the right, showing the same chat.">
<br><sub>Satchel Light and Satchel Dark. Turn on "Match macOS appearance" and it switches with your Mac.</sub>
</div>

<br>

<table align="center">
  <tr>
    <td align="center" width="50%"><img src="docs/screenshots/memory.png" alt="The Memory screen"><br><sub>Memory you control</sub></td>
    <td align="center" width="50%"><img src="docs/screenshots/settings.png" alt="The Settings screen"><br><sub>Themes, colours and every setting in one place</sub></td>
  </tr>
</table>

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## Safe by design

An assistant that can touch your files and run commands has to earn trust. Satchel is built so it cannot surprise you.

<table>
  <tr>
    <td width="42%" valign="top"><img src="docs/screenshots/approval.png" alt="An approval window showing a command, a warning and Deny selected by default"></td>
    <td width="58%" valign="top">

- **It asks before it acts.** Every action is shown in plain words first. Nothing runs until you say so.
- **Risky actions start on Deny.** A command that deletes things or touches files outside your Satchel folder shows a clear warning, defaults to **Deny** and cannot be set to "always allow".
- **Sensitive places get an extra warning.** Reading or changing things like your SSH keys, saved passwords, browser data, shell startup files or system folders shows why it matters and starts on **Deny**.
- **Outside text cannot take control.** After Satchel reads something from outside (an email, a web page, a file), the riskiest actions are switched off for that turn, so a hidden instruction in that text cannot make it run a command.
- **Secrets stay out of logs.** Passwords and keys that appear in a command are hidden in the action log.
- **Everything has a time limit and a Stop button.**

</td>
  </tr>
</table>

**Your files are protected too.** Saves are written atomically, and a recent backup copy is kept next to each important file. If you pull the drive out by accident, Satchel notices, stops writing, and tells you instead of quietly saving somewhere else. Use **Safe Eject** and everything is saved first.

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## Updating

Open **Settings > Storage and privacy > Updates** and press **Check for updates**. If there is a newer version, Satchel shows what changed and offers **Update now**. It downloads the new version, checks it against the checksum published with the release, keeps a copy of the old app in your Satchel Data folder under *Backups*, swaps the app and opens it again. Your chats, memory and settings are not touched.

- Satchel never checks by itself unless you switch on **Check for updates when Satchel opens**.
- After an update, a **What's new** window appears once. You can open it again from the same settings page.
- Updates need the app to sit in a folder you can write to (such as Applications in your home folder). If it cannot replace itself, it says so and you can download the release by hand or run the one-line installer again.
- Updates are not notarised by Apple, the same as the first download. The check against the published checksum is what protects you from a damaged download.

## Privacy

- Chats, memory, documents and models are stored **only** in the Satchel Data folder you chose.
- Satchel has **no account, no tracking and no cloud AI**. The model runs on your Mac.
- The internet is used only to download the engine and models during setup (from GitHub and the Ollama model library), to install the optional voice, to run web search **if you switch it on**, and to look for updates **if you press Check for updates or switch the automatic check on** (off by default; it contacts github.com and sends nothing about you).
- The engine Satchel starts can be reached from **this Mac only**.
- macOS keeps some records of its own, such as recent items, permission choices and system logs. Satchel cannot remove those, so no Mac app can honestly promise to leave *no* trace.

More detail: [docs/privacy.md](docs/privacy.md).

## Image generation

Ask for a picture with `/image a lighthouse at sunset` or by saying "draw a picture of…". It is **off by default** because image models are heavy.

Turn it on in **Settings → AI models → Picture maker**:

- **Built-in: Bonsai** (experimental): no other app is needed. Press **Download the picture model** once (about 3.9 GB from Hugging Face, kept in your Satchel Data folder, resumable if the connection drops). A small helper program inside Satchel then draws on your Mac. On an 8 GB Mac it frees the chat model first, makes pictures up to 768 × 768 and unloads everything afterwards. With 16 GB or more it keeps the model ready and goes up to 1024 × 1024. The model is [Bonsai Image 4B](https://huggingface.co/prism-ml/bonsai-image-ternary-4B-mlx-2bit) (Apache 2.0) and needs an Apple silicon Mac with macOS 15 or newer. It is new code that has been compiled but not yet tried on every Mac, so tell me what you see in [Issues](../../issues).
- **Draw Things app**: install the free Draw Things app, download a small image model inside it, open its settings and switch on the API server (port 7860). Satchel pauses its chat model to free memory, asks Draw Things for the picture and saves it in your **Generated** folder. Draw Things keeps its own settings and models in your Mac's Library folder, outside your Satchel folder.
- **Ollama image model** (experimental): for Macs with plenty of memory, if your Ollama build offers image models.

## Connections

Satchel has no plugin store and never runs code it downloaded: every connection is built in, off by default, and switched on in **Settings → Connections**. **Actions** must also be on, because Satchel uses connections the same way it uses your calendar, and shows what it will do first.

**GitHub.** Ask things like "what issues are open in art-ship-it/satchel?", "read README.md in that repository" or "summarise pull request 12". Public repositories work without a token. To reach private repositories, or to let Satchel create an issue or comment, paste a [GitHub token](https://github.com/settings/tokens) in Settings. A fine-grained token limited to the repositories you choose is safest. The token is kept in one small file in your Satchel folder, readable only by your Mac account, and is hidden in the action log. Satchel **always shows the exact issue or comment and asks before posting**, and posting is switched off for the rest of a message once it has read outside text, so a malicious issue cannot steer it into posting.

**Google Docs, Sheets and Slides.** Two levels, and neither needs a Google developer account.

- *No setup:* paste a link, or point Satchel at a `.gdoc`, `.gsheet` or `.gslides` file in your synced Google Drive folder, and it reads the text of any file shared as "Anyone with the link can view".
- *Full access, to read private files and edit live:* Satchel makes a small script for you. You paste it into [Google Apps Script](https://script.google.com) in your own Google account and deploy it as a web app, which takes about two minutes and is explained step by step in **Settings → Connections**. Satchel can then find, read, create and edit your Docs, Sheets and Slides, and you see each change appear live if the file is open. Every change is shown to you first and needs your approval. You can add text to a doc, find and replace in a doc or in slides, write or append rows in a sheet, add a slide, and create new files. Google keeps a version history, so a change can be undone.

How it stays safe: the script lives in your account and you can read all of it. It has no code to delete files, share them, email anything or contact other websites. It ignores any request that does not carry the 40-character secret key Satchel put in it. The key and the script's address are stored in one small file in your Satchel folder, readable only by your Mac account. Satchel never signs in to Google and never holds your Google password. "Anyone can open" is a Google setting that only means the web address does not ask for a sign-in. Use a personal Google account, because some school and work accounts do not allow it. To switch it off, press Remove full access in Settings and archive the deployment in Apps Script.

**Reminders, Contacts and Notes.** Switch on any of these in Settings and Satchel can read your open reminders, add one or tick one off, look up a phone number or email address, and search, read and create notes. macOS asks for permission the first time. It never edits or deletes an existing note, reminder or contact.

**A notes folder.** Choose any folder of Markdown or text notes, such as an Obsidian vault. Satchel can search, list and read the notes, create new notes and add to the end of one. It cannot leave the folder, open hidden folders like `.obsidian`, follow a link out of the folder, or replace a note.

**Notion and Todoist.** Paste a token and Satchel can search and read the Notion pages you shared with its integration, add a page or text, and list, add and tick off Todoist tasks. Each token lives in one small file in your Satchel folder, readable only by your Mac account, and is never put in a backup or the action log.

**Your own connectors.** Add the address and token of any web service. Satchel reads from it when you ask. Sending a change (POST, PUT, PATCH or DELETE) is off until you allow it for that connector, and then Satchel shows the exact request and asks every time. Plain `http` is only accepted for services on your own computer or network, and a request can never be pointed at another website. Only add services you trust, because what they answer is read by the model.

**Mail.** By default Satchel reads mail through the Mail app on this Mac, which covers every account added there. As an option, **Settings → Connections → Mail** can read an inbox directly with an **app-specific password** from iCloud Mail, Gmail, Yahoo Mail or any IMAP server. Satchel shows the steps for making the password for your provider. It connects over an encrypted connection, opens the inbox read-only and never marks mail as read, moved or deleted. Be aware that an app-specific password cannot be limited to reading: whoever holds it could also send and delete mail on that account. Satchel keeps it in one small file in your Satchel folder, readable only by your Mac account, and you can cancel it any time on the provider's page. Outlook.com and Hotmail no longer accept app passwords, so use the Mail app for those. Drafts open in your default mail app and are never sent by Satchel.

It is new and has not been tried against every kind of document, repository or mailbox, so tell me what you see in [Issues](../../issues).

## More ways to work

- **Bring your memories over.** In **Memory**, press **Import…**. Copy the ready-made question into ChatGPT, Claude, Gemini or another assistant, paste its answer back (or choose a file), and tick what you want to keep. Nothing is saved until you press Import, and nothing leaves your Mac. **Export…** saves your memories as a Markdown file.
- **Standing instructions.** In **Settings → Chat**, tell Satchel how you like answers once, and choose Short, Balanced or Detailed replies.
- **Pin, duplicate, copy and export chats.** Right-click a chat in the sidebar.
- **Regenerate or edit.** Right-click the last reply to regenerate it, or your last question to edit and resend it.
- **Command K** opens a quick switcher for your chats.
- **Slash shortcuts.** Type `/recap`, `/todo`, `/simpler`, `/shorter`, `/longer` or `/continue` and press Return.
- **Memory meter.** The small gauge beside the message box shows how much of the model's memory the current chat uses.
- **Share a chat.** Right-click a chat and choose **Share as web page…** to save a single `.html` file anyone can open in a browser (it works offline and contains no scripts), or **Copy share link** for a link that opens the chat in the [viewer page](https://art-ship-it.github.io/satchel/chat.html). Satchel does not run a server: the chat is carried inside the link after the `#`, which browsers never send to the website, and the viewer page is not allowed to make network connections. Be aware that the link *is* the chat, so anyone you give it to can read it, and the app you paste it into (a messaging app, say) will see it. Long chats are too big for a link; use the web page file for those. If you would rather not share the whole chat, use **Copy chat** and paste only what you want.
- **Back up** your chats, memory and settings to a folder you choose from **Settings → Storage and privacy**.

## Summaries

Type `/summarize https://example.com/article` for a short summary of a page, or `/summarize solar panels in the UK` to summarise what the web says about a topic. You can also paste a link and say "summarise this". It works even when web search is off, because you asked for it: only that link or those search words leave your Mac. The summary lists its sources so you can check them. The same works from a Satchel folder on a drive or on the Mac itself.

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## Troubleshooting

### macOS says it cannot be opened

Satchel is not notarised by Apple, so a browser download is marked "from the internet". There are three ways past it:

**A. Use Option 1 above.** The one-line install never gets the mark, so there is no warning.

**B. Remove the mark with one command.** Open Terminal, type this, then drag **Satchel.app** from Finder into the Terminal window so its path fills in, and press Enter:

```bash
xattr -dr com.apple.quarantine /path/to/Satchel.app
```

For example, if Satchel is in your Applications folder: `xattr -dr com.apple.quarantine /Applications/Satchel.app`. It prints nothing when it works, needs no password, and you only do it once per download.

**C. Use the settings screen.**
1. Try to open Satchel once, then click **Done** (not Move to Bin).
2. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Satchel.
3. Confirm. You only do this once.

### Other common problems

- **Setup cannot use my drive**: make sure it is unlocked, mounted and not read-only. Use APFS or Mac OS Extended, or try a folder on the Mac.
- **Downloads fail**: check your internet. School and work networks sometimes block GitHub. Try another network, then press Download again to carry on.
- **It is slow**: choose a smaller model in Settings, quit heavy apps, and keep the folder on an SSD.
- **Dictation does not work**: allow Microphone and Speech Recognition for Satchel in System Settings → Privacy & Security. Your language must support on-device recognition.

More help: [docs/troubleshooting.md](docs/troubleshooting.md). Still stuck? [Open an issue](https://github.com/art-ship-it/satchel/issues/new/choose).

## Questions

<details>
<summary><b>Is it free?</b></summary>

Yes. Satchel is free and open source under the MIT licence. The models it downloads have their own licences.
</details>

<details>
<summary><b>Does it need the internet?</b></summary>

Only for setup, the optional features above (including the one-time picture model download), `/summarize`, GitHub and Google files if you switch those on and ask, and update checks if you switch them on. Day to day it works offline.
</details>

<details>
<summary><b>Does it work on Intel Macs or Windows?</b></summary>

No. It needs Apple silicon and macOS 14 or newer.
</details>

<details>
<summary><b>Can I move my data?</b></summary>

Yes. Quit Satchel and copy the **Satchel Data** folder. To use it from another Mac, put the folder on a drive and open Satchel from that drive.
</details>

<details>
<summary><b>How do I remove it completely?</b></summary>

Open **Settings → Danger zone**, type `DELETE` and press **Delete Satchel and all its files**. That permanently removes your Satchel folder (chats, memory, models, engine, voice), the app itself, and its settings, caches and permission records on your Mac. There is no undo.

Or do it by hand: quit Satchel and delete **Satchel.app** and your **Satchel Data** folder (on the Mac default it is `~/Library/Application Support/Satchel`).
</details>

<details>
<summary><b>Does it work with VoiceOver?</b></summary>

Icon-only buttons have spoken labels, so VoiceOver reads what each one does. If something is missing, please [open an issue](https://github.com/art-ship-it/satchel/issues/new/choose).
</details>

<img src="docs/assets/stitch.svg" width="100%" height="8" alt="">

## For developers

You need a Mac with the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/art-ship-it/satchel.git
cd satchel
bash scripts/build_app.sh
open build/Satchel.app
```

`bash scripts/build_app.sh --package` also makes the zip, checksum and disk image used for releases. The project is also a Swift package, so you can open the folder in Xcode.

Run the tests with:

```bash
swift test
```

The tests cover the parts that must never go wrong: safe saving, the action-safety rules, and memory and context trimming. They also run on every push through the **Tests** workflow.

The source is a SwiftUI app in `Sources/Satchel`, split by area: chat (`AppModel`, `ChatScreen`), safety (`StorageSafety`, `ActionSafety`), memory and context (`Recall`), voice (`KokoroServer`), setup (`Setup`, `SetupView`) and more. See [docs/how-it-works.md](docs/how-it-works.md).

**Publishing a release:** push a tag such as `v1.1.0`. The **Release** workflow builds the app on GitHub's Macs and attaches `Satchel-arm64.zip`, its checksum and the `.dmg`.

**Screenshots:** the README and the website both read from [`docs/screenshots/`](docs/screenshots). Replace a file there, keeping its name, and both update. See [docs/screenshots/README.md](docs/screenshots/README.md).

Contributions are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). Security issues: [SECURITY.md](SECURITY.md). What changed: [CHANGELOG.md](CHANGELOG.md).

## Credits

Built on [Ollama](https://ollama.com) for running models, with optional [Kokoro](https://github.com/hexgrad/kokoro) for natural speech, [Bonsai](https://huggingface.co/prism-ml/bonsai-image-ternary-4B-mlx-2bit) or [Draw Things](https://drawthings.ai) for pictures. The picture helper uses [MLX](https://github.com/ml-explore/mlx-swift) and code from [flux-2-swift-mlx](https://github.com/VincentGourbin/flux-2-swift-mlx). Licences of everything bundled are in `THIRD_PARTY_NOTICES.md` and inside the app.

## Licence

[MIT](LICENSE)
