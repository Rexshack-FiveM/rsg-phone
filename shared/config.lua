Config = {}
Config.AutoDatabase = true -- false: import sql/rsg-phone.sql yourself
Config.Item = 'phone' -- inventory item that must be carried
Config.RequireItem = true -- false: everyone has a phone
Config.Keys = { open = 'F1', answer = 'PAGEUP', hangup = 'PAGEDOWN' } -- defaults; players can rebind them in the FiveM key settings
Config.Animations = true -- hold the phone (prop and animation) while it is open or in a call
Config.PhoneProp = { model = 'prop_npc_phone_02', bone = 28422 }

-- Numbers are digits only: prefix plus random digits (NumberDigits is the total count after the prefix).
Config.NumberPrefix = '555'
Config.NumberDigits = 7

Config.RingSeconds = 25 -- unanswered calls end after this
Config.CallCooldown = 3000 -- ms before the same player may place another call (stops call spam)
Config.CallKeepDays = 30 -- call history older than this is deleted on start
Config.HistoryLimit = 30
Config.MaxContacts = 100

Config.MaxMessage = 300 -- characters
Config.MessageCooldown = 1000 -- ms
Config.MailLimit = 50 -- mails shown

Config.ChirpLength = 200
Config.ChirpCooldown = 15000
Config.ChirpFeed = 40

Config.TransferMax = 50000
Config.TransferCooldown = 5000
Config.MessageKeepDays = 90 -- text messages older than this are deleted on start (0 keeps them forever)
Config.ChirpKeepDays = 30 -- chirps older than this are deleted on start (0 keeps them forever)
Config.TransactionKeepDays = 60 -- transfer history older than this is deleted on start
Config.TransactionLimit = 20 -- shown in the Bank app

-- Players with these jobs (rsg-core Config.Jobs names) can be sent an alert with your position.
Config.Services = {
    { job = 'police', label = 'Police' },
    { job = 'ambulance', label = 'EMS' },
}
Config.AlertLength = 140
Config.AlertCooldown = 30000

-- CSS backgrounds the player can choose from in Settings.
Config.Backgrounds = {
    'linear-gradient(160deg,#1e3a8a,#0f172a)',
    'linear-gradient(160deg,#7c2d12,#1c1917)',
    'linear-gradient(160deg,#14532d,#052e16)',
    'linear-gradient(160deg,#581c87,#1e1b4b)',
    'linear-gradient(160deg,#334155,#0f172a)',
}

-- Discord log (rsg-core webhook channel "phone").
Config.LogTransfers = true
Config.LogTransferAlert = 25000 -- transfers of this much or more get the alert level
Config.LogCalls = true -- one entry when a call ends (who, how long, how it ended)
Config.LogChirps = true -- chirps are public, so their text is logged
Config.LogMessages = false -- text messages are private: when on, only who wrote to whom and how long it was is logged, never the text
Config.LogAlerts = true -- emergency service alerts

-- Camera and Gallery: photos and videos are saved as files on your own server and sent to the Gallery through the game. Needs the screencapture resource started before rsg-phone.
Config.Media = {
    enabled = true,
    folder = 'media',           -- relative to this resource, or an absolute path (the folder must already exist and be writable)
    chunkKB = 150,              -- the Gallery fetches files from the server in pieces of this size
    maxPerPlayer = 60,          -- photos and videos each character may keep
    cooldown = 2500,            -- ms between captures
    maxWidth = 1280, maxHeight = 720,
    maxPhotoKB = 3000,
    videoSeconds = 15,          -- longest video; the player can stop earlier
    maxVideoMB = 25,
    keepDays = 0,               -- delete media older than this many days on start (0 keeps it forever)
}
Config.LogMedia = true -- Discord log: who took a photo or video (never the picture itself)

-- Notes and Calendar
Config.Notes = { max = 50, titleLength = 60, bodyLength = 2000 }
Config.Events = { max = 100, titleLength = 60 }
-- Passcode: 4 digits, stored as a salted hash (add "set rsg_phone_pepper <random text>" to server.cfg for a server wide secret).
Config.Passcode = { maxTries = 5, waitSeconds = 30 }
