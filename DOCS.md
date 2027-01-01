# rsg-phone documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
A phone with eight apps, plus one each for rsg-taxi, rsg-mechanic and rsg-housing. All data is read and written on the server; the NUI only displays it. Everything typed is shown as plain text.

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
| Mechanic | Only shown while rsg-mechanic is running. Closes the phone and opens its window to call a mechanic (`exports['rsg-mechanic']:Open()`) |
| Doorbell | Only shown while rsg-housing is running. Closes the phone and opens the doorbells of your homes (`exports['rsg-housing']:Open('bell')`) |
| Homes | Only shown while rsg-housing is running. Closes the phone and opens the page with homes (`exports['rsg-housing']:Open()`) |
| Goods | Only shown while rsg-importexport is running. Closes the phone and opens the page to order goods (`exports['rsg-importexport']:Open()`) |
| Cameras | Only shown while rsg-cctv is running. Closes the phone and opens the page of your security cameras (`exports['rsg-cctv']:Open('mine')`) |
| Races | Only shown while rsg-races is running. Closes the phone and opens the page with races (`exports['rsg-races']:Open()`) |
| Find Friends | Shows friends who agreed to it on a map, with requests and switches for who may see you |

## Requirements
rsg-core, rsg-inventory, oxmysql. rsg-voice is needed for calls (the phone works without it, but calls are silent). rsg-screenshot is optional and adds the Camera and Gallery apps.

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
| `HandleCooldown` | Milliseconds between two changes of the Chirp name |
| `TransferMax`, `TransferCooldown` | Bank transfer limits |
| `TransactionKeepDays`, `TransactionLimit` | Transfer history kept and shown |
| `MessageKeepDays`, `ChirpKeepDays` | Texts and chirps older than this are deleted on start (0 keeps them forever) |
| `Services`, `AlertLength`, `AlertCooldown` | Job names (from rsg-core `Config.Jobs`) that can be alerted |
| `Backgrounds` | CSS backgrounds in Settings |
| `FindFriends` | Find Friends: limits, refresh time, request cooldowns, blip and Discord log |

## Server exports
| Export | Purpose |
|---|---|
| `GetPhoneNumber(src)` | The player's number, or nil |
| `GetSourceByNumber(number)` | The online player with that number, or nil |
| `SendMail(target, sender, subject, body)` | `target` is a server id or a citizenid. Stored even when offline. Returns true or false |

## Client exports
`OpenPhone()`, `ClosePhone()`, `IsPhoneOpen()`.

## Commands and keys
`/phone` (F1), `/answercall` (Page Up), `/hangupcall` (Page Down). Players can rebind these in the FiveM key settings. The phone does not open over another script's page.

## Database
Created automatically (`sql/rsg-phone.sql` for a manual install): `rsg_phone_profiles` (number and settings per character), `rsg_phone_handles` (Chirp names, unique), `rsg_phone_contacts`, `rsg_phone_messages`, `rsg_phone_mails`, `rsg_phone_chirps`, `rsg_phone_chirp_photos`, `rsg_phone_calls`, `rsg_phone_transactions`, `rsg_phone_notes`, `rsg_phone_events`, `rsg_phone_invoices`, `rsg_phone_news`, `rsg_phone_feather`, `rsg_phone_feather_likes`, `rsg_phone_groups`, `rsg_phone_group_members`, `rsg_phone_group_messages`, `rsg_phone_photos`, `rsg_phone_friends`. Numbers belong to the character, so they survive logouts and restarts. Call history older than `CallKeepDays` and transfers older than `TransactionKeepDays` are deleted on start.

## How calls work
The server owns the call. A caller can only reach an online player with a phone who is alive, not in airplane mode and not already on a call. When the callee answers, the server puts both in the same rsg-voice call. A call ends on hang up, decline, no answer after `RingSeconds`, logout or leaving the server. Do not disturb silences ringing and message sounds but still shows the notification.

## Security
Callbacks are rate limited by rsg-core. The server checks the phone item, the player's state, numbers, text length and cooldowns for every action; the client cannot choose who it calls as, who a message is from or whose chirp it deletes.

## Languages
en, de, el, es, fr, ja, nl, pl, pt-br, ro

## Known limitations
- Not tested on a live Enhanced server. The phone prop, animation and ringtone sounds in particular need checking in game.
- Bank transfers need the recipient online (their money lives in the character data that rsg-core saves).
- Chirp has no moderation tools yet.
- Voice has no phone audio filter (rsg-voice has none).
- No garages or houses apps yet; rsg-framework has no resources for them.

## Discord log
Uses the shared webhook system of rsg-core, channel `phone`. Set `set rsg_webhook_phone "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Bank transfers (alert level from `Config.LogTransferAlert`), call endings with duration, chirps (public text, and whether there was a photo), emergency service alerts, and optionally text message metadata (`Config.LogMessages`, never the text itself). Each type has its own `Config.Log...` switch.
Entries are embeds with the player, character, job, Discord mention, license and position. Use `/webhooktest phone` to check it. See the rsg-core DOCS.md for every option.


## Phone system and everyday apps (1.4.0)
Added while bringing rsg-phone closer to sky_phone (written from scratch, no code copied; sky_phone is GPL-3.0).
- **Lock screen:** a 4 digit passcode, set in Settings. The server stores a salted hash (`set rsg_phone_pepper "random text"` in server.cfg adds a server wide secret), checks every attempt and locks for `Config.Passcode.waitSeconds` after `maxTries` wrong tries. The lock only guards the phone screen; it does not stop the server answering a client that skips the screen.
- **Notifications:** tap the clock at the top to see the latest 30 (messages, mail, missed calls, transfers, alerts). They are kept while the game runs.
- **Light mode:** a toggle in Settings.
- **Notes:** up to `Config.Notes.max` notes per character, saved in `rsg_phone_notes`.
- **Calendar:** month view with events (title and optional time) saved in `rsg_phone_events`, up to `Config.Events.max`. Dates are real world dates.
- **Calculator:** plain arithmetic, no scripts evaluated.
- **Clock:** game time, a stopwatch and a timer (the timer notifies you even when the phone is closed).
- **Weather:** the current weather and time from rsg-weather (the app says so when rsg-weather is not running).
- Code layout: `server/apps.lua`, `client/apps.lua` and `html/apps.js` hold these features and use the helpers shared by `main.lua` and `app.js`.
- Not tested in game. Still to come from the sky_phone list: social apps, city and business apps, group chats and voice messages, payphones and company calls, games, radio and DarkChat.

## City apps (1.5.0)
- **Bills:** staff of `Config.Billing.jobs` (the job being worked) send an invoice to a phone number. The payer pays it from the bank (bank to bank, so it is a neutral `transfer` in rsg-economy; paying needs the biller online) or declines it. Limits: `max` amount, `openPerPlayer` open bills to one person, cooldown. Table `rsg_phone_invoices`, old bills are removed after `keepDays`. Logged to the `phone` Discord channel (`Config.LogBilling`).
- **Weazel News:** everyone reads; jobs in `Config.News.jobs` and staff with ACE `rsg.admin` publish and delete. The newest `Config.News.keep` articles are kept in `rsg_phone_news`.
- **DarkChat:** anonymous rooms (`#name`). Each player gets a random alias per room. Messages live only in server memory (last `history` per room, forgotten after `roomIdleMinutes`). Posts are not logged unless `Config.LogDarkChat` is on, and the players are not told, so decide before turning it on.
- **Maps:** tap a place from `Config.Places` to set a waypoint. The coordinates are guesses: check them in game.
- The old Camera and Gallery were removed in 1.5.0 (the `rsg_phone_media` table is no longer used and can be dropped); a new pair built on rsg-screenshot came in 1.8.0.

## Social apps (1.6.0)
- **Feather:** a text feed separate from Chirp. Posts (`Config.Feather.length` characters), likes (toggle) and replies one level deep, under the player's phone handle. Deleting your own post removes its replies and likes. Posts older than `keepDays` are removed on start. Tables `rsg_phone_feather` and `rsg_phone_feather_likes`. Posts are logged to the `phone` Discord channel (`Config.LogFeather`).
- **Groups:** chats for several phone numbers (`Config.Groups.maxMembers`, `maxPerPlayer`). Create a group from numbers, add members by number, leave. The last `keep` messages per group are stored, a group with no members is deleted. Online members get a notification (respecting Do Not Disturb and airplane mode). Message text is never logged; only creating a group is. Tables `rsg_phone_groups`, `rsg_phone_group_members`, `rsg_phone_group_messages`.
- **No video or voice messages:** the phone records no video or sound, so the video feeds and voice messages of other phones are not included.

## Linked apps (1.7.0)
Read-only views of other resources. An app is hidden when its resource is not started. Nothing here changes money, cars or reputation.
- **Vehicles** (rsg-dealership): your cars with owned or financed status, where each one is (garage, home, dealership, impound lot or out), locked state, fuel and condition, the hire purchase balance, time to the next payment and missed payments. Every car has a button that marks it, or the garage it is in, on the map (the server gives the position only for your own cars).
- **Dealership** (rsg-dealership): every model with its current price and stock.
- **Reputation** (rsg-reputation): your level and points on each track and the perks you qualify for (`Config.Linked.tracks`, `Config.Linked.perks`).
- **Economy** (rsg-economy): sales tax, income tax, transfer and withdrawal fees, the price multiplier and the treasury.
- **Casino** (rsg-casino): your chips and their value, and the shared tables with bet limits.
- Skills is not included: this framework has no rsg-skills resource.
- Needs the new read-only exports `GetCars` and `GetCatalogue` (rsg-dealership 1.7.0) and `GetChipInfo` and `GetTables` (rsg-casino 1.19.0). Update those resources together with the phone.

## Camera and Gallery (1.8.0)
- **Needs rsg-screenshot.** Both apps are hidden unless it is started (start it with the rest; the txAdminRecipe does). Nothing here has been tested in game yet.
- **Camera:** the shutter hides the phone for a moment, then asks the server for a picture. The server has rsg-screenshot take it from that player's game (the picture shows the game screen, not the phone) and saves it. The picture is small on purpose (`Config.Camera`: 640x360, JPEG quality 0.7, about 25 to 60 KB).
- **Gallery:** newest first, `Config.Camera.page` photos a page. Tap a photo to see it larger or delete it (press delete twice). Photos are private to the character and removed when the character is deleted.
- **Limits:** `maxPerPlayer` photos (a full gallery must be cleared first), `cooldown` between shots, `maxKB` for one picture, `keepDays` (0 keeps them forever). Table `rsg_phone_photos` holds the pictures as text, so keep the numbers small.
- **Discord:** photos are private. `Config.LogPhotos` (off by default) logs who took one and when, never the picture, to the `phone` channel.
- The camera shows what the game is drawing: it does not move the game camera or add a selfie view. Photos can be posted on Chirp (1.23.0), but not yet sent in a message or posted to Feather.

## Icons (1.7.1)
The app tiles and buttons use a built-in outline icon set (`html/icons.js`, SVG drawn on a 24 grid and coloured with the text colour) instead of emoji, so they look the same on every machine. Each app has a solid tile colour (`TILE` in the same file) with a white icon. To add an icon, add its path data to `ICONS`, and for an app a colour to `TILE`. In code, `svgIcon(name, size)` returns the icon, and a button takes `icon: 'name'`.

## Changes in 1.2.0
- `Config.CallCooldown` (3000 ms) slows repeated calling. Deleting a character removes its phone data (profile, contacts, mail, chirps, transactions, calls, messages). The phone keeps push-to-talk working while open.

## Colour blindness
The green and red buttons use a bluish green (`#007a5a`) and a vermillion (`#b84800`) that stay apart for red-green colour blindness and give white text at least 4.5:1 contrast. Answer and decline/hang up also carry a check or cross symbol and a text label, unread rows carry a dot, and the call button has an accessible name, so nothing depends on colour alone.

## Notifications (1.9.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.9.1: fixes

- Bank history and missed calls use teal and orange instead of green and red.
- The back, add contact and new message buttons have labels.

## 1.9.2: fixes

- Unused code removed.

## 1.10.0: unique Chirp names
- A Chirp name (also used on Feather) belongs to one character. Capitals make no difference: `Bob` and `bob` are the same name.
- On the first start, names that several characters have are sorted out. The character whose own name it is keeps it, otherwise the one with the oldest phone. The others get a number behind it (`bob_2`) and a mail in the phone, and can choose another name in Settings.
- Changing your name also changes it on your earlier posts.
- New table `rsg_phone_handles`. It is created on start; with `Config.AutoDatabase = false`, import `sql/rsg-phone.sql` before starting this version.

## 1.10.1: fixes

- Closing the phone right after opening it no longer leaves it in the character's hand.
- Old bills are deleted once an hour instead of every time somebody opens the Bills app.

## 1.11.0: Mechanic app
New app **Mechanic**, shown while rsg-mechanic is running. It closes the phone and opens the window to call a mechanic.

## 1.12.0: Homes app
New app **Homes**, shown while rsg-housing is running. It closes the phone and opens the page with homes for sale and your own homes.

## 1.12.1: economy
Money given back after a failed transfer or bill uses `transfer:phone_back` and `transfer:invoice_back`, because the payment before it was neutral too.

## 1.13.0: Goods app
New app **Goods**, shown while rsg-importexport is running. It closes the phone and opens the page to order goods from the import and export company.

## 1.14.0: where your cars are
The Vehicles app names the garage, home, dealership or impound lot each car is at, with a button that sets the route. Needs rsg-dealership 1.12.0; with an older version it shows Parked or Out as before.

## 1.15.0: Cameras app
New app **Cameras**, shown while rsg-cctv is running. It closes the phone and opens the page with your own security cameras and those you may watch (`exports['rsg-cctv']:Open('mine')`). The app that takes pictures is still called Camera.

## 1.16.0: fire department
The Services app can call the fire department (job `fire`, rsg-firefighter). New server event for the resource of a job: `rsg-phone:server:alert (src, job, text, coords)`, sent after an alert reached somebody.

## 1.17.0: Races app
New app **Races**, shown while rsg-races is running. It closes the phone and opens the page with routes, open races and leaderboards (`exports['rsg-races']:Open()`).

## 1.18.0: Find Friends app
New app **Find Friends**: players who both agreed see each other on the map.
- **Asking:** press + and choose a contact or type a number. The other player gets a notification and accepts or declines in the app. Nobody is visible before they accept. After a decline the same player cannot ask again for `askAgainMinutes`. Requests to players who are offline wait for them.
- **Map in the phone:** drag to move, mouse wheel or the buttons to zoom. Tap a friend for the street, the distance, a waypoint, a call or a message. Places are renewed every `refreshSeconds`.
- **Friends on the game map:** friends are also blips on the pause map (`blip.minimap = true` adds the minimap). Each player can turn this off in the app.
- **Privacy:** a switch hides the player from everybody, and every friend has their own switch. Airplane mode, no phone item and being offline hide the player too. Friends only read "No location", never the reason. Removing a friend ends it for both.
- **Inside a building:** homes, labs and other rooms are in their own world or far below the map (`lowest`), so friends see the last place outside, marked "last seen", with the time. Deep under water works the same way.
- **Cayo Perico** is not on the map picture: those friends stand at its edge. The game map and the waypoint are right.
- **Settings:** `Config.FindFriends`. **Discord:** requests, accepted requests and removed friends go to the `phone` channel (`log`), never where somebody is.
- New table `rsg_phone_friends`, created on start. With `Config.AutoDatabase = false`, import `sql/rsg-phone.sql` before starting this version.
- The picture `html/map.webp` is the game's own map artwork, which belongs to Rockstar Games. To use another one, change `MAP` in `html/apps6.js` (size, and where 0, 0 is on it).
- Tested with stubbed scripts and in a browser, not in game yet.
- **How it works:** `server/friends.lua` keeps every pair in memory (one row per two characters, with a share switch for each side) and reads the positions of players who have friends every `refreshSeconds` on the server. A client only receives places it may see, and never a citizenid. Callbacks: `friends`, `friendAdd`, `friendAnswer`, `friendRemove`, `friendShare`, `friendSet`. The switches of the player are `findHide` and `findMap` in the profile settings.

## 1.19.0: Camera fixed for GTA V Enhanced
- **Needs rsg-screenshot 1.2.0**, which now takes the picture in a way made for Enhanced. Update both together.
- **Aiming:** hold the right mouse button in the Camera app to look around. Before, the view was locked while the phone was open.
- **When a photo fails** the app says why: a black picture (turn off DLSS and frame generation) or a FiveM version that gives no picture of the game. The server console gets the reason too.
- Tested in a browser with a stand-in for the game picture, not in game yet.

## 1.20.0: Live view in the Camera app
- The box in the Camera app shows the game live, in the shape of the game screen, so you see what will be in the photo.
- It reads the game picture itself (`html/gameview.js`), only while the Camera app is open, about 30 times a second.
- When FiveM gives no picture of the game, the box says why: a black picture (turn off DLSS and frame generation), or a FiveM version that gives none. Photos need the same picture, so they fail for the same reason.
- Tested in a browser with a stand-in for the game picture, not in game yet.
- **Shutter fixed:** no photo was ever taken, because rsg-screenshot refused the phone's request without saying so, and the phone stayed hidden. Needs **rsg-screenshot 1.2.1**. The phone now also comes back after 2.5 seconds at most, whatever happens.

## 1.21.0: Photos through the phone's lens
- While the Camera app is open the player looks through the phone (`client/lens.lua`), so the live view and the photo show what is in front of them and not their own back. Leaving the app or closing the phone brings the normal view back.
- Hold the right mouse button and drag to aim: the player turns along. The mouse wheel zooms. Works in a vehicle too.
- The own body and phone are hidden on the player's own screen only; everybody else still sees the player.
- The lens stays at the player's eyes and stops at walls, so it cannot look around corners. It does not start while another script's camera is on the screen (drone, security camera, shop).
- Settings: `Config.Lens` (`enabled = false` gives the old behaviour).
- Taking photos is confirmed in game; the lens itself was only tested outside the game.

## 1.22.0: Selfie camera
- The round button next to the shutter flips the camera. The selfie lens stands at arm's length in front of the player and looks back at them; the player looks into it.
- Dragging moves the lens around the face. Past `selfieSide` degrees the player turns along (not in a vehicle). The camera starts with the normal lens each time.
- Settings: the `selfie...` values in `Config.Lens`.
- Tested outside the game only.

## 1.23.0: Photos on Chirp
- **Add photo** in Chirp opens the player's own gallery; the chosen photo goes with the text. A photo in the Gallery also has a **Post on Chirp** button. Text is optional when there is a photo.
- Only photos taken with the phone's camera can be posted, no links to pictures on the internet: a link would show every player's IP address to whoever runs that site, and could show anything.
- Tap a photo in the feed to see it large beside the phone. Photos are asked for only when they scroll into view.
- A chirp keeps its own copy of the photo (table `rsg_phone_chirp_photos`), so deleting it from the gallery leaves the chirp alone. The copy goes when the chirp is deleted, gets older than `Config.ChirpKeepDays`, or the character is deleted.
- The server checks that the photo is in the player's own gallery. `Config.ChirpCooldown` counts for photos too.
- `Config.ChirpPhotos = false` turns new photos off. The Add photo button is also hidden when rsg-screenshot is not running.
- The Discord log says whether a chirp had a photo, never shows the picture.
- With `Config.AutoDatabase = false`, import `sql/rsg-phone.sql` again before updating.
- Code: `html/chirp.js`. Tested outside the game only.

## 1.23.1: fixes
- A bill that is paid just as one of the two players leaves the server still reaches the right character. Needs rsg-core 2.24.0.
- Unused code in Find Friends is gone.

## 1.24.0: Doorbell app
- New app **Doorbell**, shown while rsg-housing is running. It closes the phone and opens the doorbell page of your homes (`exports['rsg-housing']:Open('bell')`): live view and last visitors. Needs rsg-housing 1.4.0.
- Server export `Reachable(src)`: `{ silent }` when the player carries a phone that is on, or nil. The doorbells ring through it.
- A phone call that nobody answered no longer ends another voice call, like a talk through a doorbell.
