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
Config.ChirpPhotos = true -- players may add a photo from their gallery to a chirp (needs rsg-screenshot for the Camera app)
Config.HandleCooldown = 10000 -- ms between two changes of the Chirp name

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
    { job = 'fire', label = 'Fire Department' }, -- rsg-firefighter makes it a call for its crew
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
Config.LogChirps = true -- chirps are public, so their text is logged (and whether there was a photo, never the picture)
Config.LogMessages = false -- text messages are private: when on, only who wrote to whom and how long it was is logged, never the text
Config.LogAlerts = true -- emergency service alerts


-- Notes and Calendar
Config.Notes = { max = 50, titleLength = 60, bodyLength = 2000 }
Config.Events = { max = 100, titleLength = 60 }
-- Passcode: 4 digits, stored as a salted hash (add "set rsg_phone_pepper <random text>" to server.cfg for a server wide secret).
Config.Passcode = { maxTries = 5, waitSeconds = 30 }

-- Billing: these jobs (the job being worked) may send invoices to a player who has a phone number. Money moves bank to bank.
Config.Billing = { jobs = { 'police', 'ambulance' }, max = 25000, reasonLength = 80, cooldown = 3000, keepDays = 30, openPerPlayer = 3 }
Config.LogBilling = true
-- Weazel News: these jobs may publish articles (staff with ACE rsg.admin always may). Everyone can read.
Config.News = { jobs = { 'reporter' }, keep = 30, cooldown = 30000, titleLength = 80, bodyLength = 1500 }
-- DarkChat: anonymous rooms kept in memory only (nothing is saved, rooms are forgotten after RoomIdleMinutes without a post).
Config.DarkChat = { history = 50, length = 200, cooldown = 1000, roomIdleMinutes = 60 }
Config.LogDarkChat = false -- when on, every DarkChat post is logged with the player (staff moderation); players are not told, so decide before enabling
-- Maps: places the player can set a waypoint to. Coordinates are guesses: check them in game.
Config.Places = {
    { name = 'Legion Square', x = 195.0, y = -934.0 },
    { name = 'Mission Row Police', x = 441.0, y = -981.0 },
    { name = 'Pillbox Medical Center', x = 298.5, y = -584.5 },
    { name = 'Los Santos Airport', x = -1037.0, y = -2737.0 },
    { name = 'Diamond Casino', x = 935.9, y = 47.0 },
    { name = 'Sandy Shores', x = 1850.0, y = 3690.0 },
    { name = 'Paleto Bay', x = -100.0, y = 6420.0 },
}

-- Feather: a text social feed with likes and replies (separate from Chirp).
Config.Feather = { length = 200, cooldown = 8000, feed = 40, keepDays = 30 }
Config.LogFeather = true
-- Groups: chats for several phone numbers. Message text is never logged (private); only creating a group is.
Config.Groups = { maxPerPlayer = 15, maxMembers = 12, nameLength = 30, length = 300, keep = 100, history = 50, cooldown = 800 }

-- Linked apps read other resources through their read-only exports and are hidden when that resource is not started.
-- perks: the rsg-reputation perk names to show in the Reputation app.
Config.Linked = { perks = { 'blackmarket', 'trader', 'hero', 'deputy' }, tracks = { 'citizen', 'business', 'street', 'law' } }

-- Camera and Gallery (needs rsg-screenshot; the apps are hidden when it is not running). Photos are small pictures kept in the database.
Config.Camera = { encoding = 'jpg', quality = 0.7, maxWidth = 640, maxHeight = 360, maxKB = 400, maxPerPlayer = 60, cooldown = 4000, page = 6, keepDays = 0 } -- keepDays 0 = keep forever
-- The view through the phone while the Camera app is open. height: eyes above the middle of the body; reach: how far in front of them the lens is (metres).
-- selfieReach: distance of the selfie lens from the face (selfieCar: in a vehicle); selfieSide and selfiePitch: how far it goes around it, in degrees.
-- fov: view angle without zoom, minFov: fully zoomed in; turnSpeed: degrees for a drag across the whole screen. enabled = false: photos show the normal game view.
Config.Lens = { enabled = true, height = 0.65, reach = 0.35, fov = 55.0, minFov = 12.0, zoomStep = 4.0, turnSpeed = 140.0, minPitch = -75.0, maxPitch = 75.0,
    selfieReach = 0.8, selfieCar = 0.55, selfieSide = 50.0, selfiePitch = 35.0 }
Config.LogPhotos = false -- when on, each photo taken is logged (who and when, never the picture)

-- Find Friends: players who both agreed see each other on the map in the phone and on the game's own map.
Config.FindFriends = {
    max = 30, -- friends and open requests per character
    refreshSeconds = 5, -- how often places are read and sent
    cooldown = 3000, -- ms between two requests of the same player
    askAgainMinutes = 10, -- after a request was declined, the same player cannot ask the same person again for this long
    lowest = -45.0, -- below this height a player is in an underground room or deep under water: friends see the last place above it
    blip = { sprite = 480, colour = 3, scale = 0.9, minimap = false }, -- minimap true: also on the minimap, not only on the big map
    log = true, -- Discord log of requests, accepted requests and removed friends (never of places)
}
