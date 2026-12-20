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
