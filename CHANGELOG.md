# Changelog

## 1.6.0

### Added
- More connections, all built in, off until you switch them on in Settings > Connections, and each one asking before it changes anything:
  - Apple Reminders: read your open reminders, add new ones and tick them off
  - Apple Contacts: look up phone numbers and email addresses by name (read only)
  - Apple Notes: search and read your notes, and create new ones. Existing notes are never changed
  - A notes folder, such as an Obsidian vault or any folder of Markdown or text files: search, list and read notes, create new notes and add to the end of one. It cannot leave the folder, open hidden folders or replace a note
  - Notion: search and read the pages you shared with Satchel, add a page under one, and add text to one
  - Todoist: list your open tasks, add tasks and tick them off
  - Your own connectors: give Satchel the address and token of any web service (Home Assistant on your own network, for example). It reads freely. Sending a change is off until you allow it for that connector, and then asks every time. A path can never point at another website
- Satchel never deletes reminders, notes, pages, tasks or files with these connections
- A new working indicator: three dots turn as a triangle, slide into a line with one dot lit at a time, then fold back. It replaces the spinning wheel when Satchel is thinking, in Quick Ask and while a document is read. With Reduce Motion on it stays still. Under it, a dashed line shows Satchel is busy, and once there is more than one step, "steps" opens a list of what has been done so far in the reply
- Dictation has its own bar: a cancel button that throws away what was dictated, a row of dots that grow into bars with your voice, a stop button that keeps the words, and a send button
- If dictation stops before every word was caught, a notice says so, so you can check the message and dictate what is missing

### Changed
- Settings > Connections explains each connection in plain words, and the connection tokens are kept in a separate private file that is never part of a backup

## 1.5.0

### Added
- Bring your memories over from another assistant. In Memory, press Import and either copy the ready-made question into ChatGPT, Claude, Gemini or anything similar and paste its answer back, or choose a file (text, Markdown, JSON, PDF or Word). You see every item, can change its category and untick anything before it is saved. Items already in memory are marked and skipped. It all happens on this Mac
- Export your memories as a Markdown file, from the same screen
- Standing instructions and reply length (Settings > Chat). Tell Satchel once how you like answers, and choose Short, Balanced or Detailed. The standing instructions never override the rules about honesty or asking before actions
- Pin chats to the top of the sidebar (right-click a chat), and duplicate, copy or export a whole chat as a Markdown file from the same menu
- Regenerate the last reply, or edit and resend your last question (right-click it). Offered for plain typed questions, not for ones with attachments
- Press Command K to jump to any chat by typing part of its name or of something said in it
- Slash shortcuts in the message box: /recap, /todo, /simpler, /shorter, /longer and /continue
- A memory meter beside the message box shows how full the model's memory is for the chat you are in (it turns orange, then red, as it fills). When a chat gets long, older messages are summarised automatically, and the meter shows how much room is left
- Share a chat without any server. Right-click a chat and choose Share as web page to save it as a single file that opens in any browser, offline, with no scripts. Or choose Copy share link: the whole chat is packed into the link itself, and the viewer page on the Satchel site reads it in your browser. Nothing is uploaded anywhere. Very long chats are too big for a link, so Satchel says so and offers the web page file instead
- Back up now (Settings > Storage and privacy): copies your chats, memory and settings into a new dated folder you choose. Passwords and keys from Connections are left out

## 1.4.0

### Added
- Mail with an app-specific password (Settings > Connections > Mail). The Mail app stays the default. If you prefer, Satchel can read an inbox directly from iCloud Mail, Gmail, Yahoo Mail or any IMAP server, with step-by-step instructions for making the password. It is read-only: the inbox is opened read-only and nothing is marked as read, moved or deleted. Outlook.com and Hotmail no longer accept app passwords, so keep using the Mail app for those
- The AI now names new chats (a short title after the first answer). Chats you have renamed are never changed, and there is a switch under Settings > Chat
- Settings has separate Connections and Updates tabs

### Fixed
- Pictures from Bonsai no longer show a grid of faint lines. The picture is decoded whole, and only if the Mac runs short of memory does Satchel retry in larger overlapping tiles and say so
- What's new shows headings, bullets and `code` properly instead of raw markdown, and the window is taller
- "Back to Satchel" and other link buttons use Satchel's colour instead of system blue
- A plain request to write code no longer triggers a needless web search with sources
- Summaries no longer end with a remark about details that were or were not found
- The "Settings saved" notice in the header clears itself after a few seconds
- Chats started with `/summarize` or `/image` get a readable title
- The Connections text no longer points to "Actions (above)" and no longer repeats itself

## 1.3.0

### Added
- Built-in picture maker (experimental): Bonsai draws on your Mac with no other app. One-time resumable download of about 3.9 GB, 768 pixel pictures on 8 GB Macs and 1024 pixel pictures on 16 GB and more
- `/summarize` a link or a topic for a short, sourced summary, even when web search is off
- Connections (Settings > Connections, both off until you switch them on): GitHub, to read repositories, files, issues and pull requests, and with your token and your approval each time to create issues and comments; and Google Docs, Sheets and Slides: read files shared by link with no setup, or add a small script to your own Google account (Satchel makes it, no developer account needed) to find, read, create and edit your files live, with your approval for every change. They are built in, with no downloaded plugin code
- A disk image with a proper window: background, arrow and icon layout
- `THIRD_PARTY_NOTICES.md` and the licence texts of bundled software inside the app

### Fixed
- The Updates section was missing from Settings in 1.2.0, and the update settings and What's new were not saved. They work now
- Links and buttons use Satchel's colour instead of the system blue
- The sidebar buttons and settings categories can be clicked anywhere in their box, not only on the icon or text

## 1.2.0

- Safer saving: if the drive is unplugged while you chat, changes that could not be saved are kept and saved automatically when the same drive comes back
- If a different drive with the same name is connected, Satchel stops and asks before writing anything to it
- The engine is stopped straight away when the drive is removed
- Settings, chats and memory are saved all-or-nothing, and chats and memory keep a ".previous" copy of the last version
- The action log no longer grows without limit
- Automated tests for saving, backups and log rotation
- Satchel Light and Satchel Dark themes, plus a switch to match your Mac's light and dark appearance
- Replies now appear as they are written instead of all at once
- The chat scrolls to the newest message
- Long chats are trimmed by size, not just by message count, so the model's instructions and memory are never pushed out. When older messages are left out, the reply says so
- Memory: a large collection now sends only what is important or relevant to your message, within a size limit, and saving a memory that looks related to an existing one tells you
- Approval windows now explain in plain words what a command or script could do (deleting, overwriting, installing, connecting to the internet). Risky ones default to Deny and cannot be allowed for the whole chat
- Reading or writing password, key, history and startup files always asks first
- After Satchel reads an email, file, web page or attachment, actions that run commands, scripts, shortcuts or keystrokes are switched off for the rest of that message, so text inside the content cannot steer them
- Passwords, tokens and keys are hidden in the action log
- Labels for VoiceOver on buttons that only show an icon
- More automated tests (actions, context limits, memory)
- Updates: "Check for updates" in Settings, an optional check when Satchel opens (off by default), and one-click update that checks the download, keeps a copy of the old app in your Satchel folder and restarts
- "What's new" appears once after Satchel has been updated
- Settings > Action history: browse, search and copy what Satchel did
- When a new memory looks like an existing one, you choose whether to replace the old one or keep both
- Fixed dictation repeating text as you spoke (each sentence was added again and again)
- Downloads of models resume and retry when the connection drops
- The model is warmed up in the background so the first reply is quicker
- Large and binary files are handled safely instead of being read as text
- Dictation and Quick Ask follow the language and region of your Mac

## 1.1.0

- Danger zone in Settings: one button deletes the app and everything Satchel has stored, after a typed confirmation
- "Back to Satchel" on the setup welcome page, and Run setup again now starts from the beginning
- Reads Excel (.xlsx) and PowerPoint (.pptx) files
- Colour-highlighted code in code blocks
- Quick Ask is now separate from your chats, with Copy, Open in chat and Clear
- Voice pitch control for the natural voice
- Optional Shortcuts action: list and run your Apple Shortcuts, always with approval
- Settings reorganised into sections with a list on the left
- Orange satchel icon replaces the old letter badge

## 1.0.0

First public release.

- Chat with local models through Ollama, with Talk and Code modes
- Structured memory with categories, search and suggestions
- Attach or drag in PDFs, Word files, text, code and images
- Dictation and optional natural offline voice (Kokoro)
- Optional web search (off by default)
- Optional actions: calendar, mail drafts, files, commands, with approval prompts (off by default)
- Optional picture generation through Draw Things (off by default)
- First-run setup: choose a folder on the Mac or a USB drive, install the engine and a model
- Safe Eject for drives
- One-line installer and GitHub release builds
