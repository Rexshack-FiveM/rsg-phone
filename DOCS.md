# rsg-phone documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
A phone with eight apps (nine with rsg-taxi). All data is read and written on the server; the NUI only displays it. Everything typed is shown as plain text.

| App | What it does |
|---|---|
| Phone | Dial pad, recent calls, calls through rsg-voice |
| Contacts | Save numbers (saving a number again renames it) |
| Messages | Text conversations with any number that exists, online or not |
| Mail | Inbox; other resources can send mail with `SendMail` |
| Bank | Shows cash and bank; transfers bank money to an online player's number; lists recent transfers |
| Chirp | Public feed; posts are sent live to everyone with a phone |
| Services | Counts players per job and sends them an alert with your position (sets a waypoint for them) |
| Settings | Background, Chirp handle, do not disturb, airplane mode |
| Taxi | Only shown while rsg-taxi is running. Closes the phone and opens the rsg-taxi booking screen (`exports['rsg-taxi']:Open()`) |

## Requirements
rsg-core, rsg-inventory, oxmysql. rsg-voice is needed for calls (the phone works without it, but calls are silent).

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `AutoDatabase` | Create the tables on start |
| `Item`, `RequireItem` | The inventory item that is needed (checked on the server for every action) |
| `Keys` | Default keys: open, answer, hang up |
| `Animations`, `PhoneProp` | Phone prop and animation while open or in a call |
| `NumberPrefix`, `NumberDigits` | Phone number format (digits only) |
| `RingSeconds` | Unanswered calls end after this |
| `CallKeepDays`, `HistoryLimit` | Call history kept and shown |
| `MaxContacts`, `MaxMessage`, `MessageCooldown`, `MailLimit` | Limits |
| `ChirpLength`, `ChirpCooldown`, `ChirpFeed` | Chirp limits |
| `TransferMax`, `TransferCooldown` | Bank transfer limits |
| `TransactionKeepDays`, `TransactionLimit` | Transfer history kept and shown |
| `MessageKeepDays`, `ChirpKeepDays` | Texts and chirps older than this are deleted on start (0 keeps them forever) |
| `Services`, `AlertLength`, `AlertCooldown` | Job names (from rsg-core `Config.Jobs`) that can be alerted |
| `Backgrounds` | CSS backgrounds in Settings |

## Server exports
| Export | Purpose |
|---|---|
| `GetPhoneNumber(src)` | The player's number, or nil |
| `GetSourceByNumber(number)` | The online player with that number, or nil |
| `SendMail(target, sender, subject, body)` | `target` is a server id or a citizenid. Stored even when offline. Returns true or false |

## Client exports
`OpenPhone()`, `ClosePhone()`, `IsPhoneOpen()`.

## Commands and keys
`/phone` (F1), `/answercall` (Page Up), `/hangupcall` (Page Down). Players can rebind these in the FiveM key settings.

## Database
Created automatically (`sql/rsg-phone.sql` for a manual install): `rsg_phone_profiles` (number and settings per character), `rsg_phone_contacts`, `rsg_phone_messages`, `rsg_phone_mails`, `rsg_phone_chirps`, `rsg_phone_calls`, `rsg_phone_transactions`. Numbers belong to the character, so they survive logouts and restarts. Call history older than `CallKeepDays` and transfers older than `TransactionKeepDays` are deleted on start.

## How calls work
The server owns the call. A caller can only reach an online player with a phone who is alive, not in airplane mode and not already on a call. When the callee answers, the server puts both in the same rsg-voice call. A call ends on hang up, decline, no answer after `RingSeconds`, logout or leaving the server. Do not disturb silences ringing and message sounds but still shows the notification.

## Security
Callbacks are rate limited by rsg-core. The server checks the phone item, the player's state, numbers, text length and cooldowns for every action; the client cannot choose who it calls as, who a message is from or whose chirp it deletes.

## Languages
en, de, el, es, fr, ja, nl, pl, pt-br, ro

## Known limitations
- Not tested on a live Enhanced server. The phone prop, animation and ringtone sounds in particular need checking in game.
- Bank transfers need the recipient online (their money lives in the character data that rsg-core saves).
- Chirp has no moderation tools yet, and handles are not unique.
- Voice has no phone audio filter (rsg-voice has none).
- No garages, houses, camera or gallery apps; rsg-framework has no resources for them yet.

## Discord log
Uses the shared webhook system of rsg-core, channel `phone`. Set `set rsg_webhook_phone "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Bank transfers (alert level from `Config.LogTransferAlert`), call endings with duration, chirps (public text), emergency service alerts, and optionally text message metadata (`Config.LogMessages`, never the text itself). Each type has its own `Config.Log...` switch.
Entries are embeds with the player, character, job, Discord mention, license and position. Use `/webhooktest phone` to check it. See the rsg-core DOCS.md for every option.

## Changes in 1.2.0
- `Config.CallCooldown` (3000 ms) slows repeated calling. Deleting a character removes its phone data (profile, contacts, mail, chirps, transactions, calls, messages). The phone keeps push-to-talk working while open.

## Colour blindness
The green and red buttons use a bluish green (`#007a5a`) and a vermillion (`#b84800`) that stay apart for red-green colour blindness and give white text at least 4.5:1 contrast. Answer and decline/hang up also carry a check or cross symbol and a text label, unread rows carry a dot, and the call button has an accessible name, so nothing depends on colour alone.
