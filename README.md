# Desk Calendar

English | [简体中文](README.zh-CN.md)

Desk Calendar puts your schedule on the wallpaper of your Mac. It works with the macOS Calendar, and it finds new entries by itself: it reads your mail and documents on the Mac and adds the flights, appointments, interviews, deadlines and classes that it is sure about.

![The desktop, with today and the coming days on the left and this month on the right](docs/images/desk-en.jpg)

All pictures on this page show sample data.

## What it does

**The desktop is the calendar.** It appears after login and stays behind your windows. The left side lists today and what comes next, the right side shows this month or the coming year. Double-click an event to change it or an empty day to add one. ⌃⌥D opens a large window with day, week, month and year views.

**It reads your mail and files for you.** New mail and documents (PDF, Word, Excel, text, .ics) are checked every hour.

- What you booked, what somebody arranged with you, and what your school asks you to hand in or attend goes straight into the calendar with a short name: “Fly to Taipei”, “Interview: Example Inc.”, “Due: project report”. You can open the mail that an entry came from, and undo a wrong one with one click.
- Unclear things wait for your decision, with the reason written next to them.
- Bills, advertising and mass invitations are left out. The list is for things you have to do.

**You can just say it.** ⌃⌥A opens a small assistant from anywhere.

- “Dentist tomorrow at 3pm” is added at once, and can be undone.
- “Move the team meeting to 4” or “Cancel dinner” shows the change first and waits for your OK.
- “When is the photo workshop? Check my mail” searches the connected mailboxes and answers with the mails it used.
- Paste or drop a screenshot of a ticket, poster or timetable, and it picks out the events.

| Adding from a picture, then changing something | Looking something up in the mail |
| --- | --- |
| ![The assistant has added a dentist appointment from a picture and asks before it moves a meeting](docs/images/assistant-en.png) | ![The assistant answers when the workshop is and lists the two mails it read](docs/images/assistant-mail-en.png) |

**You see at a glance what an event is.** Its colour and icon come from its title, in Chinese, Japanese or English, with nothing to set up. The dentist is green with a hospital, a flight is blue with a plane, a parcel gets a box and a haircut a pair of scissors. There are over a hundred icons.

**Public holidays** in China and Japan are marked on the date itself, in a colour that no event uses, so they never look like something you have to do. If your calendar is missing one, tell the assistant "Japan New Year holiday Dec 30 to Jan 2".

**It can look the way you like.** Light or dark, seven accent colours, transparent or frosted cards, larger or smaller text, and a Christmas theme. Text stays readable on a busy wallpaper, because its colour follows what shows through.

![The transparent look at night](docs/images/clear-en.jpg)

![The Christmas theme](docs/images/xmas-en.jpg)

**Two optional cards.** One shows how much of your Claude Code and Codex usage is left and what each session is doing; a click brings its VS Code window to the front. The other shows which apps use the most memory, and lets you quit them.

The interface is available in English and Simplified Chinese (Settings → Appearance → Language), and Chinese lunar dates can be shown or hidden. Mail and files are understood in English, Chinese and Japanese.

## Install

You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`); Xcode is not required. The app was written and tested on macOS 27. It also builds with the macOS 15 SDK, but it has not been run on older systems yet, so please report problems there.

```sh
git clone https://github.com/Marvin-Ma-698/desk-calendar.git
cd desk-calendar
./scripts/install.sh
```

The script builds the app, puts it into Applications, starts it and makes it start after every login. To update, run `git pull` and then the script again. There is no ready-made download, because the app is not notarized by Apple.

macOS asks for access to your calendars and to the Desktop, Documents and Downloads folders. After each update it asks once for the Keychain item that holds your mail passwords; choose “Always Allow”.

Mail and documents are read by Apple's on-device model. That needs macOS 26 or later with Apple Intelligence turned on, and the app has to be built with the macOS 26 SDK. Without it, only flight tickets and clearly written dates are recognized.

## Connect a mailbox

Click the mail line at the bottom left of the desktop and enter your address. The window then shows the steps for that provider.

| Mailbox | What you need |
| --- | --- |
| Gmail, Google Workspace | An app password (needs 2-Step Verification) |
| QQ Mail, 163, 126 | An authorization code from the mail website |
| Other IMAP mailboxes | The server name and a password; the server of common business mail services is found from the address |
| Outlook, Microsoft 365 | A Microsoft app ID (below), or automatic forwarding to a mailbox that is already connected |

Microsoft does not let other software read mail with a password. To read Outlook directly, register an app of your own in [Microsoft Entra](https://entra.microsoft.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade):

1. Choose “New registration”, allow accounts in any organization and personal Microsoft accounts, and leave the redirect URI empty.
2. Under “Authentication”, turn on “Allow public client flows”.
3. Copy the “Application (client) ID” into Desk Calendar. It is not a password, and no client secret is needed.

The app asks only for permission to read mail. A school or company may block app registration for its accounts; use forwarding in that case.

## Where your data goes

- **Mail** is fetched directly from your provider (IMAP or Microsoft Graph). The app only reads: it never sends, changes or deletes mail, or marks it as read.
- **Mail and files are read on your Mac.** Their contents leave it in two cases only, and both are your choice: you turn on “Use Claude to recognize events” (off by default, sends the text around dates), or you pick an online model for the assistant and ask it about your mail (sends the relevant parts of up to 8 mails).
- **The assistant** uses the model on your Mac unless you choose another. An online model receives what you write, your pictures, and your events from a week back to two months ahead.
- **Passwords and API keys** are kept in the macOS Keychain. The list of found events, and the text of the mails they came from, is in `~/Library/Application Support/DeskCalendar/state.json`, readable only by your account.
- The usage card reads the numbers that Claude Code and Codex keep in `~/.claude.json` and `~/.codex/sessions`. When they are old, it runs Claude Code's own `/usage` command. It never reads sign-in information.
- The project has no server, no analytics and no update check.

### Models for the assistant

Settings → Assistant offers this Mac (the default), your own API key (Claude, OpenAI, Gemini, DeepSeek, Qwen, Kimi, Zhipu, Doubao, SiliconFlow, OpenRouter, or any OpenAI-compatible address), a local Ollama model, or your ChatGPT subscription. The last one runs the official Codex tool installed on your Mac, which also handles the sign-in.

## Good to know

- It is light on the battery. Scanning happens in a separate process at the lowest priority, and nothing is redrawn while windows cover the desktop.
- Each scan reads at most 300 new mails per mailbox, inbox only. Attachments are listed but not read. Scanned PDFs without text are skipped.
- Only dates from today to about 400 days ahead are considered.
- Class times and term dates for Japanese university timetables are set in [Lessons.swift](Sources/Core/Lessons.swift). They differ between universities, so change them for yours.
- Desktop icons keep three columns on the right. Click one of them, and the calendar moves out of the way.

## Uninstall

Turn off “Show after login” in Settings → Appearance and quit the app from its menu bar icon. Then delete the app and `~/Library/Application Support/DeskCalendar`, and in Keychain Access the item `local.deskcalendar.app`. Your calendar entries stay.

## Development

```sh
swift run DeskCalendar --demo                     # run with sample data; your calendar and mail are not touched
swift run SelfTest                                # recognition rules, mail parsing, IMAP and Graph against local stand-ins
swift run DeskCalendar --demo --uitest wall       # click through the desktop off screen; see UITest.swift for the other parts
swift run DeskCalendar --demo --snapshot out      # draw every screen into the folder “out”; add “-language en” for English
```

- `Sources/Core` finds dates, reads mail and files, names events and talks to the models. `Sources/App` is the interface. `Sources/SelfTest` holds the tests. All sample mails and names in the tests are made up.
- The interface texts are written in Chinese in the code, and [English.swift](Sources/Core/English.swift) translates them. A test fails when a text has no English.
- [docs/details.zh-CN.md](docs/details.zh-CN.md) describes the rules and design decisions in detail (in Chinese).

## License

[MIT](LICENSE). This is an independent project. It is not affiliated with Apple, Google, Microsoft, Tencent, NetEase, Anthropic, OpenAI or any other company named here.
