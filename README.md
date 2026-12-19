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

## Discord log
Uses the shared webhook system of rsg-core, channel `phone`. Set `set rsg_webhook_phone "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Bank transfers (alert level from `Config.LogTransferAlert`), call endings with duration, chirps (public text), emergency service alerts, and optionally text message metadata (`Config.LogMessages`, never the text itself). Each type has its own `Config.Log...` switch.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
