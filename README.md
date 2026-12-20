# rsg-phone

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

A phone for the RSG framework, inspired by the app set of qb-phone (the code is original). Phone, Contacts, Messages, Mail, Bank, Chirp, Services and Settings, plus a Taxi app when rsg-taxi is installed.

- Every character gets a phone number the first time they use the framework with this resource running.
- Calls use rsg-voice (`SetCall`), so both callers hear each other wherever they are.
- Needs the `phone` item in rsg-inventory (set `Config.RequireItem = false` to skip that).

## Install
1. Requires rsg-core, rsg-inventory, rsg-voice (for calls) and oxmysql. Add `ensure rsg-phone` to server.cfg after them.
2. Tables are created automatically. `sql/rsg-phone.sql` is the manual option (set `Config.AutoDatabase = false`).
3. In `rsg-inventory/shared/items.lua` the phone item must open the phone (already done in this framework):
   `phone = { label = 'Phone', weight = 300, stack = 1, use = { consume = 0, event = 'rsg-phone:client:open' }, close = true }`

## Use
- Open with **F1** (rebindable), or use the item from the inventory. `/phone` also works.
- Answer with **Page Up**, hang up with **Page Down** (rebindable), or use the phone screen. Commands: `/answercall`, `/hangupcall`.

Settings: `shared/config.lua`. Language: `setr rsg_locale "en"`.

See DOCS.md for the exports and details.

## Camera and Gallery (1.3.0)
Two apps. **Camera** puts the phone camera up (Enter takes a photo, Left/Right switches to video mode, Enter starts and stops a video, Up flips the camera, Backspace closes). The camera is a scripted camera at the character's head, so the picture is exactly what is on screen: the mouse looks around, the mouse wheel zooms, Up flips to a selfie view. **Gallery** shows the character's photos and videos, with a viewer and delete (press delete twice).
- **Storage on your own server:** files are saved in `Config.Media.folder` (default `media/` inside this resource, or an absolute path; the folder must exist and be writable) under random names, and sent to the Gallery through the game in chunks (`Config.Media.chunkKB`), because the phone page cannot load files over `http://` from the game server. Back the folder up. The database table `rsg_phone_media` only records the owner, file name, kind and size. Deleting a photo or a character deletes the file.
- **Needs** the `screencapture` resource started before rsg-phone (it is in the txAdminRecipe). Without it, or if the folder cannot be written, the camera and gallery apps stay off (a message is printed on start).
- **Server decides:** the server takes the screenshot or recording itself (the client only asks), checks the phone item, a cooldown (`Config.Media.cooldown`), the limit per character (`maxPerPlayer`), the size limits and the file type. The Gallery can only fetch files that belong to the character asking, checked on the server. There is no web address for the files.
- **Settings:** `Config.Media` (`enabled`, `folder`, `maxPerPlayer`, `cooldown`, `maxWidth`, `maxHeight`, `maxPhotoKB`, `videoSeconds`, `maxVideoMB`, `chunkKB`, `keepDays`).
- **Discord log:** `media` event (who took a photo or video and its size, never the picture) with `Config.LogMedia`.
- **Limits:** video recording in screencapture is experimental and untested on FiveM Enhanced. screencapture itself uploads to the server over `http://` from its hidden page; if that fails with 'Failed to fetch', set `protocol 'nui'` in screencapture's `fxmanifest.lua`. Nothing here has been tested in game.

## Discord log
Uses the shared webhook system of rsg-core, channel `phone`. Set `set rsg_webhook_phone "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Bank transfers (alert level from `Config.LogTransferAlert`), call endings with duration, chirps (public text), emergency service alerts, and photos and videos taken (`Config.LogMedia`, no picture), and optionally text message metadata (`Config.LogMessages`, never the text itself). Each type has its own `Config.Log...` switch.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
