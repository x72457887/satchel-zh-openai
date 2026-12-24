# Privacy

**Short version:** your conversations never leave your Mac.

## What stays on your Mac

- Chats, memory, documents and generated pictures, in the Satchel Data folder you chose
- The language model and the engine that runs it
- Voice dictation, handled by macOS speech recognition

## When Satchel uses the internet

| When | What is contacted | What is sent |
|---|---|---|
| Setup: engine | GitHub (the Ollama releases) | A normal download request |
| Setup: model | The Ollama model library | A normal download request |
| Optional voice install | GitHub and Hugging Face (through the installer script) | Normal download requests |
| Web search, **only if you turn it on** | DuckDuckGo and Wikipedia | Your search words |
| Pictures with Bonsai, **only when you press Download** | Hugging Face | A normal download request for the model files (about 3.9 GB, once). Drawing itself happens on your Mac and your prompts stay on it |
| Pictures with Draw Things, **only if you choose it** | Draw Things on this Mac (`127.0.0.1:7860`) | Your picture prompt, never leaving the Mac |
| Summaries, **only when you type /summarize** | The link you gave, or DuckDuckGo and Wikipedia for a topic | The page request, or your topic words |
| Notion, Todoist and your own connectors, **only if you switch one on, add its token and ask for it** | api.notion.com, api.todoist.com, and the address you gave for each of your own connectors | The search words, page, task or request you asked about, and the token for that service. Nothing is added or changed without showing you first |
| Reminders, Contacts, Notes and the notes folder, **only if you switch them on** | Nothing leaves your Mac | They are read through macOS or from your own folder. The results go only to the model on your Mac |
| GitHub connection, **only if you switch it on and ask for it** | api.github.com | The repository, file or issue you asked about, and your token if you saved one. Satchel never posts without showing you the exact text first |
| Google files shared by link, **only if you switch it on and give a link** | docs.google.com | The link's file ID. No sign-in and no cookies are sent |
| Google full access, **only if you deploy your own script and ask for a file** | script.google.com (your own script, in your own Google account) | What you asked for (a file ID, the text to add or change) and your secret key. Satchel never sees your Google password |
| Mail with an app-specific password, **only if you choose it and ask Satchel to read mail** | Your mail provider's IMAP server (for example imap.mail.me.com or imap.gmail.com), over an encrypted connection | Your username and app password, then requests to list and read messages. The inbox is opened read-only. Mail is read on this Mac and not sent anywhere else, except to the model on this Mac |
| Opening a share link, **only when someone opens a link you copied** | art-ship-it.github.io (the Satchel site) | A normal request for the viewer page. The chat is in the part of the link after the `#`, which the browser keeps to itself, and the page is blocked from making any network connection. Whoever you give the link to can read the chat, and so can the app you paste it into |
| Updates, **only if you press Check or switch the check on** | GitHub | A request for the latest release. Nothing about you |

With Web access set to **Off** (the default) Satchel does not search the web by itself. The one exception is a `/summarize` you type yourself.

## What Satchel does not do

- No account, no sign-in, no analytics, no crash reporting
- No cloud AI service
- No data collected by the project

## What macOS still keeps

macOS has its own records: recently used files, privacy permission choices, notifications and system logs. If you use dictation, Apple's speech recognition may be involved depending on your Mac's settings. Draw Things stores its own settings and models in your Mac's Library folder. Satchel cannot remove any of this, so describing any Mac app as leaving "no trace" would be overstating.

## Removing everything

Quit Satchel, delete **Satchel.app** and your **Satchel Data** folder. If you used the Mac default folder, it is `~/Library/Application Support/Satchel`.
