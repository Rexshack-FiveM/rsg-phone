local core = exports['rsg-core']
local profiles, byNumber = {}, {} -- src -> { citizenid, number, settings }; number -> src (cleared on logout: Enhanced reuses server IDs)
local calls, callOf, stamps, nextCall = {}, {}, {}, 0

local setupMedia
local function fail(err) return { ok = false, err = err } end
local function player(src) return core:GetPlayerData(src) end

-- Runs sql/rsg-phone.sql so there is one copy of the tables.
local function ensureTables()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'sql/rsg-phone.sql') or ''
    raw = raw:gsub('%-%-[^\n]*', '')
    for statement in raw:gmatch('[^;]+') do
        if statement:find('%S') then MySQL.query.await(statement) end
    end
    MySQL.update('DELETE FROM rsg_phone_calls WHERE created < ?', { os.time() - Config.CallKeepDays * 86400 })
    MySQL.update('DELETE FROM rsg_phone_transactions WHERE created < ?', { os.time() - Config.TransactionKeepDays * 86400 })
    if Config.MessageKeepDays > 0 then MySQL.update('DELETE FROM rsg_phone_messages WHERE sent < ?', { os.time() - Config.MessageKeepDays * 86400 }) end
    if Config.ChirpKeepDays > 0 then MySQL.update('DELETE FROM rsg_phone_chirps WHERE created < ?', { os.time() - Config.ChirpKeepDays * 86400 }) end
end

local function ready(src, key, ms)
    stamps[src] = stamps[src] or {}
    local now = GetGameTimer()
    if stamps[src][key] and now - stamps[src][key] < ms then return false end
    stamps[src][key] = now
    return true
end

local function cleanNumber(n)
    local s = tostring(n or ''):gsub('%D', '')
    if #s < 3 or #s > 15 then return nil end
    return s
end

local function cleanText(s, max)
    if type(s) ~= 'string' then return nil end
    s = (s:gsub('%c', ' ')):match('^%s*(.-)%s*$')
    if s == '' or (utf8.len(s) or #s) > max then return nil end
    return s
end

local function hasPhone(src)
    if not Config.RequireItem then return true end
    local ok, count = pcall(function() return exports['rsg-inventory']:GetItemCount(src, Config.Item) end)
    return ok and (count or 0) > 0
end

-- Returns the profile, or nil and an error key. Callers that need the character record read it themselves with player(src):
-- it is a copy of the whole record, so the checks here use the cheap IsDead export instead.
local function ctx(src)
    local p, dead = profiles[src], core:IsDead(src)
    if not p or dead == nil then return nil, 'err_invalid' end
    if dead then return nil, 'err_dead' end
    if not hasPhone(src) then return nil, 'no_phone' end
    return p
end

local function defaultHandle(d, number)
    local ci = d.charinfo or {}
    local h = ((ci.firstname or '') .. '_' .. (ci.lastname or '')):lower():gsub('[^%w_]', '')
    if #h < 3 then h = 'user' .. number:sub(-4) end
    return h:sub(1, 20)
end

local function contactName(cid, number)
    return MySQL.scalar.await('SELECT name FROM rsg_phone_contacts WHERE citizenid = ? AND number = ?', { cid, number })
end

local function findByCid(cid)
    for src, p in pairs(profiles) do if p.citizenid == cid then return src end end
end

local function addMail(cid, sender, subject, body)
    sender, subject = tostring(sender):sub(1, 40), tostring(subject):sub(1, 80)
    local id = MySQL.insert.await('INSERT INTO rsg_phone_mails (citizenid, sender, subject, body, sent) VALUES (?, ?, ?, ?, ?)',
        { cid, sender, subject, tostring(body), os.time() })
    local src = findByCid(cid)
    if src then TriggerClientEvent('rsg-phone:client:mail', src, { id = id, sender = sender, silent = profiles[src].settings.dnd }) end
    return id
end

local function newNumber()
    for _ = 1, 20 do
        local n = Config.NumberPrefix
        for _ = 1, Config.NumberDigits do n = n .. math.random(0, 9) end
        if not MySQL.scalar.await('SELECT 1 FROM rsg_phone_profiles WHERE phone = ?', { n }) then return n end
    end
end

local function loadProfile(src)
    local d = player(src)
    if not d or profiles[src] then return end
    local cid = d.citizenid
    local row = MySQL.single.await('SELECT phone, settings FROM rsg_phone_profiles WHERE citizenid = ?', { cid })
    local number, settings, created
    if row then
        number, settings = row.phone, json.decode(row.settings or '{}') or {}
    else
        number, settings, created = newNumber(), { background = 1, dnd = false, airplane = false }, true
        if not number then return print('^1[rsg-phone] could not find a free phone number^0') end
        MySQL.insert.await('INSERT INTO rsg_phone_profiles (citizenid, phone, settings, created) VALUES (?, ?, ?, ?)',
            { cid, number, json.encode(settings), os.time() })
    end
    -- The player may have left during the queries.
    local now = player(src)
    if not now or now.citizenid ~= cid then return end
    profiles[src] = { citizenid = cid, number = number, settings = settings }
    byNumber[number] = src
    if created then addMail(cid, L('welcome_sender'), L('welcome_subject'), L('welcome_body', number)) end
end

local function voice(src, id)
    pcall(function() exports['rsg-voice']:SetCall(src, id) end)
end

local function finish(id, reason)
    local c = calls[id]
    if not c then return end
    calls[id] = nil
    local length = c.answered and os.time() - c.answered or 0
    if Config.LogCalls then
        exports['rsg-core']:Log('phone', 'call', { src = c.a, target = c.b, title = 'Phone call ended', fields = {
            { name = 'From', value = c.aNum }, { name = 'To', value = c.bNum }, { name = 'Result', value = c.answered and 'answered' or tostring(reason) },
            { name = 'Duration', value = length .. 's' } } })
    end
    MySQL.insert('INSERT INTO rsg_phone_calls (citizenid, number, kind, duration, created) VALUES (?, ?, ?, ?, ?)',
        { c.aCid, c.bNum, 'out', length, os.time() })
    MySQL.insert('INSERT INTO rsg_phone_calls (citizenid, number, kind, duration, created) VALUES (?, ?, ?, ?, ?)',
        { c.bCid, c.aNum, c.answered and 'in' or 'missed', length, os.time() })
    for _, src in ipairs({ c.a, c.b }) do
        if callOf[src] == id then callOf[src] = nil end
        voice(src, 0)
        TriggerClientEvent('rsg-phone:client:callEnded', src, id, reason, src == c.b)
    end
end

local function cleanup(src)
    if callOf[src] then finish(callOf[src], 'dropped') end
    local p = profiles[src]
    if p and byNumber[p.number] == src then byNumber[p.number] = nil end
    profiles[src], stamps[src] = nil, nil
end

AddEventHandler('rsg-core:server:playerLoaded', function(src) loadProfile(src) end)

-- A deleted character gives its number back and leaves nothing behind.
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    local number = MySQL.scalar.await('SELECT phone FROM rsg_phone_profiles WHERE citizenid = ?', { cid })
    if number then MySQL.update('DELETE FROM rsg_phone_messages WHERE sender = ? OR receiver = ?', { number, number }) end
    for _, t in ipairs({ 'profiles', 'contacts', 'mails', 'chirps', 'transactions', 'calls' }) do
        MySQL.update('DELETE FROM rsg_phone_' .. t .. ' WHERE citizenid = ?', { cid })
    end
end)
AddEventHandler('rsg-core:server:playerUnloaded', cleanup)
AddEventHandler('playerDropped', function() cleanup(source) end)

MySQL.ready(function()
    if Config.AutoDatabase then ensureTables() end
    if setupMedia then setupMedia() end
    for _, id in ipairs(GetPlayers()) do loadProfile(tonumber(id)) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(calls) do finish(id, 'hangup') end
end)

---------------------------------------------------------------- session
Callback.register('init', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d then return fail('err_invalid') end
    local contacts = MySQL.query.await('SELECT id, name, number FROM rsg_phone_contacts WHERE citizenid = ? ORDER BY name', { p.citizenid })
    local settings = p.settings
    return {
        ok = true, number = p.number, handle = settings.handle or defaultHandle(d, p.number),
        settings = { background = settings.background or 1, dnd = settings.dnd == true, airplane = settings.airplane == true, theme = settings.theme },
        locked = settings.lock ~= nil,
        contacts = contacts,
        unreadMessages = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_messages WHERE receiver = ? AND is_read = 0', { p.number }) or 0,
        unreadMail = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_mails WHERE citizenid = ? AND is_read = 0', { p.citizenid }) or 0,
        call = callOf[src] and true or false,
    }
end)

Callback.register('saveSettings', function(src, s)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d or type(s) ~= 'table' then return fail('err_invalid') end
    local bg = math.tointeger(s.background)
    if not bg or bg < 1 or bg > #Config.Backgrounds then bg = p.settings.background or 1 end
    local handle
    if type(s.handle) == 'string' and s.handle ~= '' then
        if not s.handle:match('^[%w_]+$') or #s.handle < 3 or #s.handle > 20 then return fail('err_invalid') end
        handle = s.handle
    end
    local theme = s.theme == 'light' and 'light' or nil
    p.settings = { background = bg, handle = handle, dnd = s.dnd == true, airplane = s.airplane == true, theme = theme, lock = p.settings.lock }
    MySQL.update('UPDATE rsg_phone_profiles SET settings = ? WHERE citizenid = ?', { json.encode(p.settings), p.citizenid })
    if p.settings.airplane and callOf[src] then finish(callOf[src], 'hangup') end
    return { ok = true, handle = handle or defaultHandle(d, p.number) }
end)

---------------------------------------------------------------- contacts
Callback.register('contactAdd', function(src, name, number)
    local p, d = ctx(src)
    if not p then return fail(d) end
    name, number = cleanText(name, 24), cleanNumber(number)
    if not name or not number then return fail('err_invalid') end
    if MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_contacts WHERE citizenid = ?', { p.citizenid }) >= Config.MaxContacts then return fail('err_invalid') end
    -- One entry per number: saving it again renames the contact.
    MySQL.query.await('INSERT INTO rsg_phone_contacts (citizenid, name, number) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name)',
        { p.citizenid, name, number })
    return { ok = true, contacts = MySQL.query.await('SELECT id, name, number FROM rsg_phone_contacts WHERE citizenid = ? ORDER BY name', { p.citizenid }) }
end)

Callback.register('contactDelete', function(src, id)
    local p, d = ctx(src)
    if not p then return fail(d) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_contacts WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    return { ok = true, contacts = MySQL.query.await('SELECT id, name, number FROM rsg_phone_contacts WHERE citizenid = ? ORDER BY name', { p.citizenid }) }
end)

---------------------------------------------------------------- calls
Callback.register('history', function(src)
    local p, d = ctx(src)
    if not p then return fail(d) end
    return { ok = true, list = MySQL.query.await('SELECT number, kind, duration, created FROM rsg_phone_calls WHERE citizenid = ? ORDER BY id DESC LIMIT ?',
        { p.citizenid, Config.HistoryLimit }) }
end)

Callback.register('call', function(src, number)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if p.settings.airplane then return fail('err_airplane') end
    number = cleanNumber(number)
    if not number then return fail('err_invalid') end
    if number == p.number then return fail('err_self') end
    if callOf[src] then return fail('err_busy') end
    -- Every call writes two history rows and rings someone, so repeated calling is slowed down.
    if not ready(src, 'call', Config.CallCooldown) then return fail('err_cooldown') end
    local target = byNumber[number]
    local tp = target and profiles[target]
    local tdead = tp and core:IsDead(target)
    if not tp or tdead ~= false or tp.settings.airplane or not hasPhone(target) then return fail('call_unavailable') end
    if callOf[target] then return fail('call_busy') end
    nextCall = nextCall + 1
    local id = nextCall
    calls[id] = { id = id, a = src, b = target, aCid = p.citizenid, bCid = tp.citizenid, aNum = p.number, bNum = number }
    callOf[src], callOf[target] = id, id
    TriggerClientEvent('rsg-phone:client:incoming', target, {
        id = id, number = p.number, name = contactName(tp.citizenid, p.number), silent = tp.settings.dnd == true,
    })
    SetTimeout(Config.RingSeconds * 1000, function()
        local c = calls[id]
        if c and not c.answered then finish(id, 'no_answer') end
    end)
    return { ok = true, id = id, number = number, name = contactName(p.citizenid, number) }
end)

Callback.register('answer', function(src)
    local id = callOf[src]
    local c = id and calls[id]
    if not c or c.b ~= src or c.answered then return fail('err_invalid') end
    c.answered = os.time()
    voice(c.a, id)
    voice(c.b, id)
    TriggerClientEvent('rsg-phone:client:callActive', c.a, id)
    TriggerClientEvent('rsg-phone:client:callActive', c.b, id)
    return { ok = true }
end)

Callback.register('hangup', function(src)
    local id = callOf[src]
    local c = id and calls[id]
    if not c then return fail('err_invalid') end
    finish(id, c.answered and 'hangup' or (c.a == src and 'cancelled' or 'declined'))
    return { ok = true }
end)

---------------------------------------------------------------- messages
Callback.register('conversations', function(src)
    local p, d = ctx(src)
    if not p then return fail(d) end
    local n = p.number
    local rows = MySQL.query.await([[
        SELECT m.body, m.sent, m.sender, x.other,
               (SELECT COUNT(*) FROM rsg_phone_messages u WHERE u.receiver = ? AND u.sender = x.other AND u.is_read = 0) AS unread
        FROM rsg_phone_messages m
        JOIN (SELECT IF(sender = ?, receiver, sender) AS other, MAX(id) AS last_id
              FROM rsg_phone_messages WHERE sender = ? OR receiver = ? GROUP BY other) x ON m.id = x.last_id
        ORDER BY m.id DESC LIMIT 50]], { n, n, n, n })
    return { ok = true, list = rows }
end)

Callback.register('thread', function(src, other)
    local p, d = ctx(src)
    if not p then return fail(d) end
    other = cleanNumber(other)
    if not other then return fail('err_invalid') end
    MySQL.update.await('UPDATE rsg_phone_messages SET is_read = 1 WHERE receiver = ? AND sender = ? AND is_read = 0', { p.number, other })
    local rows = MySQL.query.await([[
        SELECT * FROM (SELECT body, sent, (sender = ?) AS mine, id FROM rsg_phone_messages
        WHERE (sender = ? AND receiver = ?) OR (sender = ? AND receiver = ?) ORDER BY id DESC LIMIT 100) t ORDER BY id]],
        { p.number, p.number, other, other, p.number })
    return { ok = true, list = rows }
end)

Callback.register('send', function(src, number, body)
    local p, d = ctx(src)
    if not p then return fail(d) end
    if p.settings.airplane then return fail('err_airplane') end
    number, body = cleanNumber(number), cleanText(body, Config.MaxMessage)
    if not number or not body then return fail('err_invalid') end
    if number == p.number then return fail('err_self') end
    if not ready(src, 'message', Config.MessageCooldown) then return fail('err_cooldown') end
    local target = byNumber[number]
    if not target and not MySQL.scalar.await('SELECT 1 FROM rsg_phone_profiles WHERE phone = ?', { number }) then return fail('err_not_found') end
    local now = os.time()
    MySQL.insert.await('INSERT INTO rsg_phone_messages (sender, receiver, body, sent) VALUES (?, ?, ?, ?)', { p.number, number, body, now })
    if Config.LogMessages then
        exports['rsg-core']:Log('phone', 'message', { src = src, target = target, title = 'Text message sent', fields = {
            { name = 'From', value = p.number }, { name = 'To', value = number }, { name = 'Length', value = #body .. ' characters' } } })
    end
    local tp = target and profiles[target]
    if tp and not tp.settings.airplane and hasPhone(target) then
        TriggerClientEvent('rsg-phone:client:message', target, {
            from = p.number, name = contactName(tp.citizenid, p.number), body = body, sent = now, silent = tp.settings.dnd == true,
        })
    end
    return { ok = true, sent = now }
end)

---------------------------------------------------------------- mail
Callback.register('mails', function(src)
    local p, d = ctx(src)
    if not p then return fail(d) end
    return { ok = true, list = MySQL.query.await('SELECT id, sender, subject, sent, is_read FROM rsg_phone_mails WHERE citizenid = ? ORDER BY id DESC LIMIT ?',
        { p.citizenid, Config.MailLimit }) }
end)

Callback.register('mailRead', function(src, id)
    local p, d = ctx(src)
    if not p then return fail(d) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    local row = MySQL.single.await('SELECT id, sender, subject, body, sent FROM rsg_phone_mails WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    if not row then return fail('err_not_found') end
    MySQL.update('UPDATE rsg_phone_mails SET is_read = 1 WHERE id = ?', { id })
    return { ok = true, mail = row }
end)

Callback.register('mailDelete', function(src, id)
    local p, d = ctx(src)
    if not p then return fail(d) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_mails WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    return { ok = true }
end)

---------------------------------------------------------------- bank
Callback.register('transfer', function(src, number, amount)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d then return fail('err_invalid') end
    if p.settings.airplane then return fail('err_airplane') end
    number, amount = cleanNumber(number), math.tointeger(tonumber(amount))
    if not number or not amount or amount < 1 or amount > Config.TransferMax then return fail('err_invalid') end
    if number == p.number then return fail('err_self') end
    local target = byNumber[number]
    if not target or not profiles[target] then return fail('err_offline') end
    if not ready(src, 'transfer', Config.TransferCooldown) then return fail('err_cooldown') end
    -- A transfer fee (Economy fee 'transfer') is taken on top of the amount and goes to the treasury.
    local fee = Economy.Fee('transfer', amount)
    if d.money.bank < amount + fee then return fail('err_insufficient') end
    if not core:RemoveMoney(src, 'bank', amount, 'transfer:phone_out') then return fail('err_insufficient') end
    if not core:AddMoney(target, 'bank', amount, 'transfer:phone_in') then
        core:AddMoney(src, 'bank', amount, 'refund:phone') -- give it back
        return fail('err_offline')
    end
    if fee > 0 and core:RemoveMoney(src, 'bank', fee, 'fee:transfer') then Economy.Deposit(fee, 'transfer fee') else fee = 0 end
    local now = os.time()
    MySQL.insert('INSERT INTO rsg_phone_transactions (citizenid, kind, amount, number, created) VALUES (?, ?, ?, ?, ?)', { p.citizenid, 'out', amount, number, now })
    MySQL.insert('INSERT INTO rsg_phone_transactions (citizenid, kind, amount, number, created) VALUES (?, ?, ?, ?, ?)', { profiles[target].citizenid, 'in', amount, p.number, now })
    TriggerClientEvent('rsg-phone:client:transfer', target, { amount = amount, from = p.number, name = contactName(profiles[target].citizenid, p.number) })
    if Config.LogTransfers then
        exports['rsg-core']:Log('phone', 'transfer', { src = src, target = target, title = 'Bank transfer', level = amount >= Config.LogTransferAlert and 'alert' or 'info', fields = {
            { name = 'Amount', value = '$' .. amount }, { name = 'Fee', value = '$' .. fee }, { name = 'From number', value = p.number }, { name = 'To number', value = number } } })
    end
    return { ok = true }
end)

Callback.register('transactions', function(src)
    local p, d = ctx(src)
    if not p then return fail(d) end
    return { ok = true, list = MySQL.query.await('SELECT kind, amount, number, created FROM rsg_phone_transactions WHERE citizenid = ? ORDER BY id DESC LIMIT ?',
        { p.citizenid, Config.TransactionLimit }) }
end)

---------------------------------------------------------------- chirp
Callback.register('chirps', function(src)
    local p, d = ctx(src)
    if not p then return fail(d) end
    return { ok = true, list = MySQL.query.await('SELECT id, handle, body, created, (citizenid = ?) AS mine FROM rsg_phone_chirps ORDER BY id DESC LIMIT ?',
        { p.citizenid, Config.ChirpFeed }) }
end)

Callback.register('chirpPost', function(src, body)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if p.settings.airplane then return fail('err_airplane') end
    body = cleanText(body, Config.ChirpLength)
    if not body then return fail('err_invalid') end
    if not ready(src, 'chirp', Config.ChirpCooldown) then return fail('err_cooldown') end
    local d = player(src)
    if not d then return fail('err_invalid') end
    local handle, now = p.settings.handle or defaultHandle(d, p.number), os.time()
    local id = MySQL.insert.await('INSERT INTO rsg_phone_chirps (citizenid, handle, body, created) VALUES (?, ?, ?, ?)', { p.citizenid, handle, body, now })
    for other, op in pairs(profiles) do
        if not op.settings.airplane then
            TriggerClientEvent('rsg-phone:client:chirp', other, { id = id, handle = handle, body = body, created = now, mine = other == src })
        end
    end
    if Config.LogChirps then
        exports['rsg-core']:Log('phone', 'chirp', { src = src, title = 'Chirp posted', text = body, fields = { { name = 'Handle', value = handle } } })
    end
    return { ok = true }
end)

Callback.register('chirpDelete', function(src, id)
    local p, d = ctx(src)
    if not p then return fail(d) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_chirps WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    return { ok = true }
end)

---------------------------------------------------------------- services
local function onJob(job)
    local list = {}
    for src in pairs(profiles) do
        local j = core:GetJob(src)
        if j and j.name == job and core:IsDead(src) == false and hasPhone(src) then list[#list + 1] = src end
    end
    return list
end

Callback.register('services', function(src)
    local p, d = ctx(src)
    if not p then return fail(d) end
    local list = {}
    for _, s in ipairs(Config.Services) do list[#list + 1] = { job = s.job, label = s.label, count = #onJob(s.job) } end
    return { ok = true, list = list }
end)

Callback.register('alert', function(src, job, text)
    local p, d = ctx(src)
    if not p then return fail(d) end
    if p.settings.airplane then return fail('err_airplane') end
    local known = false
    for _, s in ipairs(Config.Services) do if s.job == job then known = true end end
    text = cleanText(text, Config.AlertLength)
    if not known or not text then return fail('err_invalid') end
    if not ready(src, 'alert', Config.AlertCooldown) then return fail('err_cooldown') end
    local c = GetEntityCoords(GetPlayerPed(src))
    local sent = 0
    for _, target in ipairs(onJob(job)) do
        if target ~= src then
            sent = sent + 1
            TriggerClientEvent('rsg-phone:client:alert', target, { from = p.number, text = text, x = c.x, y = c.y })
        end
    end
    if sent == 0 then return fail('err_nobody') end
    if Config.LogAlerts then
        exports['rsg-core']:Log('phone', 'alert', { src = src, title = 'Emergency service alert', level = 'warn', text = text, fields = {
            { name = 'Service', value = job }, { name = 'Sent to', value = sent .. ' on duty' } } })
    end
    return { ok = true }
end)

---------------------------------------------------------------- exports
exports('GetPhoneNumber', function(src) return profiles[src] and profiles[src].number end)
exports('GetSourceByNumber', function(number) return byNumber[tostring(number)] end)
-- target: a server id or a citizenid. The mail is stored even when the player is offline.
exports('SendMail', function(target, sender, subject, body)
    local cid = type(target) == 'number' and (profiles[target] and profiles[target].citizenid) or (type(target) == 'string' and target) or nil
    if not cid or type(sender) ~= 'string' or type(subject) ~= 'string' or type(body) ~= 'string' then return false end
    return addMail(cid, sender, subject, body) ~= nil
end)

---------------------------------------------------------------- camera and gallery
-- Photos and videos are files in Config.Media.folder, named with a random token and served by this resource over HTTP.
-- The database only holds who owns which file.
local mediaDir
local captures, busy = {}, {} -- src -> { id } of an active video; src -> true while a capture is in progress (cleared on logout: Enhanced reuses IDs)

local function mediaNotify(src, key, ...) TriggerClientEvent('rsg-core:client:notify', src, L(key, ...)) end

setupMedia = function()
    local m = Config.Media
    if not m.enabled then return end
    local dir = m.folder
    if not dir:match('^/') and not dir:match('^%a:') then dir = GetResourcePath(GetCurrentResourceName()) .. '/' .. dir end
    dir = dir:gsub('\\', '/'):gsub('/+$', '')
    local probe = io.open(dir .. '/.probe', 'wb')
    if not probe then
        return print(('^1[rsg-phone] cannot write to the media folder %s: the camera is off. Create the folder and give the server write access.^0'):format(dir))
    end
    probe:close()
    os.remove(dir .. '/.probe')
    mediaDir = dir
    if m.keepDays > 0 then
        local old = MySQL.query.await('SELECT id, file FROM rsg_phone_media WHERE created < ?', { os.time() - m.keepDays * 86400 })
        for _, r in ipairs(old) do os.remove(mediaDir .. '/' .. r.file) MySQL.update('DELETE FROM rsg_phone_media WHERE id = ?', { r.id }) end
    end
end

local lookup = {}
do
    local chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
    for i = 1, #chars do lookup[chars:byte(i)] = i - 1 end
end

local function b64decode(s)
    s = (s:gsub('^data:[^,]*,', ''):gsub('[^%w%+/]', ''))
    local out, n = {}, 0
    for i = 1, #s, 4 do
        local a, b, c, d = lookup[s:byte(i)], lookup[s:byte(i + 1)], lookup[s:byte(i + 2)], lookup[s:byte(i + 3)]
        if not (a and b) then break end
        local v = a * 262144 + b * 4096 + (c or 0) * 64 + (d or 0)
        n = n + 1
        if c and d then out[n] = string.char(v >> 16, (v >> 8) & 255, v & 255)
        elseif c then out[n] = string.char(v >> 16, (v >> 8) & 255)
        else out[n] = string.char(v >> 16) end
    end
    return table.concat(out)
end

local function newToken()
    local t = {}
    for i = 1, 3 do t[i] = ('%08x'):format(math.random(0, 0x7FFFFFFF) ~ (GetGameTimer() * 2654435761 + i) % 0x7FFFFFFF) end
    return table.concat(t)
end

local function saveMedia(src, p, kind, ext, bin)
    local file = newToken() .. '.' .. ext
    local f = io.open(mediaDir .. '/' .. file, 'wb')
    if not f then return mediaNotify(src, 'err_media_failed') end
    f:write(bin)
    f:close()
    local id = MySQL.insert.await('INSERT INTO rsg_phone_media (citizenid, file, kind, bytes, created) VALUES (?, ?, ?, ?, ?)',
        { p.citizenid, file, kind, #bin, os.time() })
    if not id then os.remove(mediaDir .. '/' .. file) return mediaNotify(src, 'err_media_failed') end
    if profiles[src] == p then TriggerClientEvent('rsg-phone:client:mediaSaved', src, { id = id, file = file, kind = kind }) end
    if Config.LogMedia then
        exports['rsg-core']:Log('phone', 'media', { src = src, title = kind == 'photo' and 'Photo taken' or 'Video recorded',
            fields = { { name = 'Size', value = ('%d KB'):format(#bin // 1024) } } })
    end
end

local function mediaCount(cid)
    return MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_media WHERE citizenid = ?', { cid }) or 0
end

RegisterNetEvent('rsg-phone:server:capture', function(kind)
    local src = source
    if kind ~= 'photo' and kind ~= 'video' then return end
    if not mediaDir then return mediaNotify(src, 'err_media_off') end
    local p, err = ctx(src)
    if not p then return mediaNotify(src, err) end
    if busy[src] or not ready(src, 'media', Config.Media.cooldown) then return mediaNotify(src, 'err_cooldown') end
    if GetResourceState('screencapture') ~= 'started' then return mediaNotify(src, 'err_media_off') end
    if mediaCount(p.citizenid) >= Config.Media.maxPerPlayer then return mediaNotify(src, 'err_media_full') end
    if profiles[src] ~= p then return end
    local m = Config.Media
    busy[src] = true
    local mine = {}
    busy[src] = mine
    -- Never leave a player blocked if the client never answers.
    SetTimeout((kind == 'video' and m.videoSeconds + 30 or 20) * 1000, function() if busy[src] == mine then busy[src] = nil captures[src] = nil end end)

    if kind == 'photo' then
        exports.screencapture:serverCapture(src, { encoding = 'webp', maxWidth = m.maxWidth, maxHeight = m.maxHeight }, function(data)
            if busy[src] ~= mine then return end
            busy[src] = nil
            if profiles[src] ~= p then return end
            if type(data) ~= 'string' then return mediaNotify(src, 'err_media_failed') end
            local bin = b64decode(data)
            if #bin < 200 or #bin > m.maxPhotoKB * 1024 then return mediaNotify(src, 'err_media_failed') end
            saveMedia(src, p, 'photo', 'webp', bin)
        end, 'base64')
    else
        local id = exports.screencapture:startVideoCapture(src, { duration = m.videoSeconds, maxWidth = m.maxWidth, maxHeight = m.maxHeight }, function(result)
            local path = type(result) == 'table' and result.filePath
            local same = busy[src] == mine
            if same then busy[src], captures[src] = nil, nil end
            TriggerClientEvent('rsg-phone:client:recording', src, false)
            local bin
            if path then
                local f = io.open(path, 'rb')
                if f then bin = f:read('a') f:close() end
                os.remove(path)
            end
            if not same or profiles[src] ~= p then return end
            if result.status ~= 'success' or not bin or #bin < 1000 or #bin > m.maxVideoMB * 1048576 then return mediaNotify(src, 'err_media_failed') end
            saveMedia(src, p, 'video', 'webm', bin)
        end)
        if not id then busy[src] = nil return mediaNotify(src, 'err_media_failed') end
        captures[src] = id
        TriggerClientEvent('rsg-phone:client:recording', src, true, m.videoSeconds)
    end
end)

RegisterNetEvent('rsg-phone:server:stopVideo', function()
    local src = source
    if captures[src] then
        local ok, err = pcall(function() exports.screencapture:stopVideoCapture(captures[src]) end)
        if not ok then print(('^1[rsg-phone] could not stop the video capture: %s^0'):format(err)) end
    else
        -- nothing is recording: let the player's camera leave the recording state
        TriggerClientEvent('rsg-phone:client:recording', src, false)
    end
end)

local function mediaLeave(src)
    if captures[src] then pcall(function() exports.screencapture:stopVideoCapture(captures[src]) end) end
    captures[src], busy[src] = nil, nil
end
AddEventHandler('playerDropped', function() mediaLeave(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', mediaLeave)

Callback.register('gallery', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    return { ok = true, list = MySQL.query.await('SELECT id, file, kind, created FROM rsg_phone_media WHERE citizenid = ? ORDER BY id DESC LIMIT ?',
        { p.citizenid, Config.Media.maxPerPlayer }), limit = Config.Media.maxPerPlayer }
end)

Callback.register('mediaDelete', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    local row = MySQL.single.await('SELECT file FROM rsg_phone_media WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    if not row then return fail('err_not_found') end
    MySQL.update.await('DELETE FROM rsg_phone_media WHERE id = ?', { id })
    if mediaDir then os.remove(mediaDir .. '/' .. row.file) end
    return { ok = true }
end)

-- A deleted character leaves no files behind.
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    local rows = MySQL.query.await('SELECT file FROM rsg_phone_media WHERE citizenid = ?', { cid })
    if mediaDir then for _, r in ipairs(rows or {}) do os.remove(mediaDir .. '/' .. r.file) end end
    MySQL.update('DELETE FROM rsg_phone_media WHERE citizenid = ?', { cid })
end)

-- The phone page cannot load files over http from the game server (the page is https and the browser upgrades the request),
-- so the Gallery fetches each file from here in chunks and builds the picture or video in the page.
local function b64encode(str)
    local chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
    local out, n = {}, 0
    for k = 1, #str, 3 do
        local a, b, c = str:byte(k, k + 2)
        local v = (a << 16) | ((b or 0) << 8) | (c or 0)
        local c1, c2, c3, c4 = (v >> 18) + 1, ((v >> 12) & 63) + 1, ((v >> 6) & 63) + 1, (v & 63) + 1
        n = n + 1
        out[n] = chars:sub(c1, c1) .. chars:sub(c2, c2) .. (b and chars:sub(c3, c3) or '=') .. (c and chars:sub(c4, c4) or '=')
    end
    return table.concat(out)
end

Callback.register('mediaChunk', function(src, id, index)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id, index = math.tointeger(id), math.tointeger(index)
    if not id or not index or index < 0 or not mediaDir then return fail('err_invalid') end
    local row = MySQL.single.await('SELECT file, bytes FROM rsg_phone_media WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    if not row then return fail('err_not_found') end
    local size = Config.Media.chunkKB * 1024
    local count = math.max(1, math.ceil(row.bytes / size))
    if index >= count then return fail('err_invalid') end
    local f = io.open(mediaDir .. '/' .. row.file, 'rb')
    if not f then return fail('err_not_found') end
    f:seek('set', index * size)
    local data = f:read(size)
    f:close()
    if not data then return fail('err_not_found') end
    return { ok = true, data = b64encode(data), n = count }
end)


-- Shared with server/apps.lua (loaded after this file).
PhoneAPI = { ctx = ctx, fail = fail, ready = ready, cleanText = cleanText, profiles = profiles }
