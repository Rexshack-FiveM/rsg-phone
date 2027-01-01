local core = exports['rsg-core']
local profiles, byNumber = {}, {} -- src -> { citizenid, number, settings }; number -> src (cleared on logout: Enhanced reuses server IDs)
local calls, callOf, stamps, nextCall = {}, {}, {}, 0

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
    MySQL.update('DELETE ph FROM rsg_phone_chirp_photos ph LEFT JOIN rsg_phone_chirps c ON c.id = ph.chirp_id WHERE c.id IS NULL')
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

---------------------------------------------------------------- handles
-- The name on Chirp and Feather. rsg_phone_handles holds everybody's in lower case with a unique key, so two characters can
-- never have the same one, whatever the capitals. The spelling the player chose is kept in the profile.
local handlesReady = false

-- True when the name now belongs to this character. Safe when two players ask for the same name at once: the key decides.
local function claimHandle(cid, handle)
    local key = handle:lower()
    local owner = MySQL.scalar.await('SELECT citizenid FROM rsg_phone_handles WHERE handle = ?', { key })
    if owner then return owner == cid end
    if MySQL.update.await('INSERT IGNORE INTO rsg_phone_handles (citizenid, handle) VALUES (?, ?)', { cid, key }) ~= 1 then
        MySQL.update.await('UPDATE IGNORE rsg_phone_handles SET handle = ? WHERE citizenid = ?', { key, cid })
    end
    return MySQL.scalar.await('SELECT citizenid FROM rsg_phone_handles WHERE handle = ?', { key }) == cid
end

-- The first free one of name, name_2, name_3 and so on. take(name) says whether it could be had.
local function freeHandle(base, number, take)
    if take(base) then return base end
    for i = 2, 99 do
        local name = base:sub(1, 17) .. '_' .. i
        if take(name) then return name end
    end
    local name = 'user' .. number -- phone numbers are unique
    return take(name) and name or nil
end

-- Posts always carry the name their writer has now, so a name that was given up does not stay on somebody else's posts.
local function renamePosts(cid, handle)
    for _, t in ipairs({ 'chirps', 'feather' }) do
        MySQL.update.await('UPDATE rsg_phone_' .. t .. ' SET handle = ? WHERE citizenid = ?', { handle, cid })
    end
end

-- Phones from before names were unique. When several characters have the same one, it stays with whoever's own character name
-- it is, and otherwise with the oldest phone. The others get a number behind it and a mail.
local function adoptHandles()
    local taken, has, names, pending, current = {}, {}, {}, {}, {}
    for _, r in ipairs(MySQL.query.await('SELECT citizenid, handle FROM rsg_phone_handles') or {}) do taken[r.handle], has[r.citizenid] = true, true end
    for _, r in ipairs(MySQL.query.await('SELECT citizenid, phone, settings, created FROM rsg_phone_profiles') or {}) do
        if not has[r.citizenid] then pending[#pending + 1] = r end
    end
    if #pending == 0 then return end
    for _, r in ipairs(MySQL.query.await("SELECT citizenid, JSON_UNQUOTE(JSON_EXTRACT(data, '$.charinfo.firstname')) AS firstname, JSON_UNQUOTE(JSON_EXTRACT(data, '$.charinfo.lastname')) AS lastname FROM rsg_characters") or {}) do
        names[r.citizenid] = r
    end
    for _, r in ipairs(pending) do
        local own = defaultHandle({ charinfo = names[r.citizenid] }, r.phone)
        r.settings = json.decode(r.settings or '{}') or {}
        r.handle = r.settings.handle or own
        r.own = r.handle:lower() == own
    end
    table.sort(pending, function(a, b)
        if a.own ~= b.own then return a.own end
        if a.created ~= b.created then return a.created < b.created end
        return a.citizenid < b.citizenid
    end)
    -- Names nobody has to give up go first, so a numbered name never takes one that somebody already has.
    local again, rows, changed = {}, {}, 0
    for _, r in ipairs(pending) do
        local key = r.handle:lower()
        if taken[key] then again[#again + 1] = r
        else
            taken[key], current[r.citizenid] = true, r.handle
            rows[#rows + 1] = { r.citizenid, key }
        end
    end
    for _, r in ipairs(again) do
        local new = freeHandle(r.handle, r.phone, function(name)
            if taken[name:lower()] then return false end
            taken[name:lower()] = true
            return true
        end)
        if new then
            r.settings.handle, current[r.citizenid], changed = new, new, changed + 1
            MySQL.update.await('UPDATE rsg_phone_profiles SET settings = ? WHERE citizenid = ?', { json.encode(r.settings), r.citizenid })
            addMail(r.citizenid, L('welcome_sender'), L('handle_changed_subject'), L('handle_changed_body', r.handle, new))
            rows[#rows + 1] = { r.citizenid, new:lower() }
        end
    end
    for _, t in ipairs({ 'chirps', 'feather' }) do
        for _, p in ipairs(MySQL.query.await('SELECT DISTINCT citizenid, handle FROM rsg_phone_' .. t) or {}) do
            local name = current[p.citizenid]
            if name and name ~= p.handle then renamePosts(p.citizenid, name) end
        end
    end
    for i = 1, #rows, 100 do
        local marks, values = {}, {}
        for j = i, math.min(i + 99, #rows) do
            marks[#marks + 1] = '(?, ?)'
            values[#values + 1] = rows[j][1]
            values[#values + 1] = rows[j][2]
        end
        MySQL.update.await('INSERT IGNORE INTO rsg_phone_handles (citizenid, handle) VALUES ' .. table.concat(marks, ', '), values)
    end
    print(('[rsg-phone] Chirp names are unique now: %d characters checked, %d got a new name.'):format(#pending, changed))
end

local function newNumber()
    for _ = 1, 20 do
        local n = Config.NumberPrefix
        for _ = 1, Config.NumberDigits do n = n .. math.random(0, 9) end
        if not MySQL.scalar.await('SELECT 1 FROM rsg_phone_profiles WHERE phone = ?', { n }) then return n end
    end
end

local function loadProfile(src)
    while not handlesReady do Wait(200) end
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
    local wanted = settings.handle or defaultHandle(d, number)
    local handle = freeHandle(wanted, number, function(name) return claimHandle(cid, name) end) or 'user' .. number
    if handle ~= wanted then
        settings.handle = handle
        MySQL.update.await('UPDATE rsg_phone_profiles SET settings = ? WHERE citizenid = ?', { json.encode(settings), cid })
        renamePosts(cid, handle)
    end
    -- The player may have left during the queries.
    local now = player(src)
    if not now or now.citizenid ~= cid then return end
    profiles[src] = { citizenid = cid, number = number, settings = settings, handle = handle }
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
        if c.answered then voice(src, 0) end -- unanswered: they may be talking through a doorbell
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
    MySQL.update.await('DELETE ph FROM rsg_phone_chirp_photos ph JOIN rsg_phone_chirps c ON c.id = ph.chirp_id WHERE c.citizenid = ?', { cid })
    for _, t in ipairs({ 'profiles', 'contacts', 'mails', 'chirps', 'transactions', 'calls', 'handles' }) do
        MySQL.update('DELETE FROM rsg_phone_' .. t .. ' WHERE citizenid = ?', { cid })
    end
end)
AddEventHandler('rsg-core:server:playerUnloaded', cleanup)
AddEventHandler('playerDropped', function() cleanup(source) end)

MySQL.ready(function()
    if Config.AutoDatabase then ensureTables() end
    PhoneTablesReady = true -- server/friends.lua waits for it
    local ok, err = pcall(adoptHandles)
    if not ok then print(('^1[rsg-phone] Chirp names: %s^0'):format(tostring(err))) end
    handlesReady = true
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
    local contacts = MySQL.query.await('SELECT id, name, number FROM rsg_phone_contacts WHERE citizenid = ? ORDER BY name', { p.citizenid })
    local settings = p.settings
    return {
        ok = true, number = p.number, handle = p.handle,
        settings = { background = settings.background or 1, dnd = settings.dnd == true, airplane = settings.airplane == true, theme = settings.theme },
        locked = settings.lock ~= nil,
        contacts = contacts,
        unreadMessages = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_messages WHERE receiver = ? AND is_read = 0', { p.number }) or 0,
        unreadMail = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_mails WHERE citizenid = ? AND is_read = 0', { p.citizenid }) or 0,
        call = callOf[src] and true or false,
        chirpPhotos = Config.ChirpPhotos == true,
        linked = PhoneAPI and PhoneAPI.linked and PhoneAPI.linked() or {},
    }
end)

Callback.register('saveSettings', function(src, s)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d or type(s) ~= 'table' then return fail('err_invalid') end
    local bg = math.tointeger(s.background)
    if not bg or bg < 1 or bg > #Config.Backgrounds then bg = p.settings.background or 1 end
    -- An empty name gives the one of the character back.
    local handle = p.handle
    if s.handle == '' then handle = defaultHandle(d, p.number)
    elseif type(s.handle) == 'string' then
        if not s.handle:match('^[%w_]+$') or #s.handle < 3 or #s.handle > 20 then return fail('err_invalid') end
        handle = s.handle
    end
    if handle ~= p.handle then
        if not ready(src, 'handle', Config.HandleCooldown) then return fail('err_cooldown') end
        if s.handle == '' then handle = freeHandle(handle, p.number, function(name) return claimHandle(p.citizenid, name) end) or p.handle
        elseif not claimHandle(p.citizenid, handle) then return fail('err_handle_taken') end
        p.handle = handle
        renamePosts(p.citizenid, handle)
    end
    local theme = s.theme == 'light' and 'light' or nil
    p.settings = { background = bg, handle = handle, dnd = s.dnd == true, airplane = s.airplane == true, theme = theme, lock = p.settings.lock,
        findHide = p.settings.findHide, findMap = p.settings.findMap } -- the last two belong to server/friends.lua
    MySQL.update('UPDATE rsg_phone_profiles SET settings = ? WHERE citizenid = ?', { json.encode(p.settings), p.citizenid })
    if p.settings.airplane and callOf[src] then finish(callOf[src], 'hangup') end
    return { ok = true, handle = handle }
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
    p.names = nil -- read again by server/friends.lua
    return { ok = true, contacts = MySQL.query.await('SELECT id, name, number FROM rsg_phone_contacts WHERE citizenid = ? ORDER BY name', { p.citizenid }) }
end)

Callback.register('contactDelete', function(src, id)
    local p, d = ctx(src)
    if not p then return fail(d) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_contacts WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    p.names = nil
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
        core:AddMoney(src, 'bank', amount, 'transfer:phone_back') -- give it back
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
    return { ok = true, list = MySQL.query.await([[SELECT c.id, c.handle, c.body, c.created, (c.citizenid = ?) AS mine, (ph.chirp_id IS NOT NULL) AS photo
        FROM rsg_phone_chirps c LEFT JOIN rsg_phone_chirp_photos ph ON ph.chirp_id = c.id ORDER BY c.id DESC LIMIT ?]],
        { p.citizenid, Config.ChirpFeed }) }
end)

-- photo: id of a photo in the player's own gallery. The chirp keeps its own copy, so clearing the gallery does not touch it.
Callback.register('chirpPost', function(src, body, photo)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if p.settings.airplane then return fail('err_airplane') end
    if photo ~= nil then
        photo = math.tointeger(photo)
        if not photo then return fail('err_invalid') end
        if not Config.ChirpPhotos then return fail('err_unavailable') end
    end
    -- A photo may go without text; a chirp with neither may not.
    local empty = type(body) == 'string' and not body:find('[^%s%c]')
    body = photo and empty and '' or cleanText(body, Config.ChirpLength)
    if not body then return fail('err_invalid') end
    if photo and not MySQL.scalar.await('SELECT 1 FROM rsg_phone_photos WHERE id = ? AND citizenid = ?', { photo, p.citizenid }) then return fail('err_photo_gone') end
    if not ready(src, 'chirp', Config.ChirpCooldown) then return fail('err_cooldown') end
    local handle, now = p.handle, os.time()
    local id = MySQL.insert.await('INSERT INTO rsg_phone_chirps (citizenid, handle, body, created) VALUES (?, ?, ?, ?)', { p.citizenid, handle, body, now })
    if photo then
        local copied = MySQL.update.await('INSERT INTO rsg_phone_chirp_photos (chirp_id, data) SELECT ?, data FROM rsg_phone_photos WHERE id = ? AND citizenid = ?', { id, photo, p.citizenid })
        if (copied or 0) < 1 then -- deleted from the gallery in between
            MySQL.update.await('DELETE FROM rsg_phone_chirps WHERE id = ?', { id })
            return fail('err_photo_gone')
        end
    end
    for other, op in pairs(profiles) do
        if not op.settings.airplane then
            TriggerClientEvent('rsg-phone:client:chirp', other, { id = id, handle = handle, body = body, created = now, mine = other == src, photo = photo ~= nil })
        end
    end
    if Config.LogChirps then
        exports['rsg-core']:Log('phone', 'chirp', { src = src, title = 'Chirp posted', text = body, fields = {
            { name = 'Handle', value = handle }, { name = 'Photo', value = photo and 'yes' or 'no' } } })
    end
    return { ok = true }
end)

Callback.register('chirpDelete', function(src, id)
    local p, d = ctx(src)
    if not p then return fail(d) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    if (MySQL.update.await('DELETE FROM rsg_phone_chirps WHERE id = ? AND citizenid = ?', { id, p.citizenid }) or 0) > 0 then
        MySQL.update('DELETE FROM rsg_phone_chirp_photos WHERE chirp_id = ?', { id })
    end
    return { ok = true }
end)

-- The picture of one chirp. The feed only says that there is one; the phone asks for it when it comes into view.
Callback.register('chirpPhoto', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    local data = MySQL.scalar.await('SELECT data FROM rsg_phone_chirp_photos WHERE chirp_id = ?', { id })
    if not data then return fail('err_photo_gone') end
    return { ok = true, data = data }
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
    TriggerEvent('rsg-phone:server:alert', src, job, text, c) -- for the resource of that job
    if Config.LogAlerts then
        exports['rsg-core']:Log('phone', 'alert', { src = src, title = 'Emergency service alert', level = 'warn', text = text, fields = {
            { name = 'Service', value = job }, { name = 'Sent to', value = sent .. ' on duty' } } })
    end
    return { ok = true }
end)

---------------------------------------------------------------- exports
exports('GetPhoneNumber', function(src) return profiles[src] and profiles[src].number end)
exports('GetSourceByNumber', function(number) return byNumber[tostring(number)] end)
-- { silent } when the player carries a phone that is on, or nil. For things that ring, like the doorbells of rsg-housing.
exports('Reachable', function(src)
    local p = ctx(src)
    if not p or p.settings.airplane then return nil end
    return { silent = p.settings.dnd == true }
end)
-- target: a server id or a citizenid. The mail is stored even when the player is offline.
exports('SendMail', function(target, sender, subject, body)
    local cid = type(target) == 'number' and (profiles[target] and profiles[target].citizenid) or (type(target) == 'string' and target) or nil
    if not cid or type(sender) ~= 'string' or type(subject) ~= 'string' or type(body) ~= 'string' then return false end
    return addMail(cid, sender, subject, body) ~= nil
end)

-- Shared with server/apps.lua (loaded after this file).
PhoneAPI = { ctx = ctx, fail = fail, ready = ready, cleanText = cleanText, cleanNumber = cleanNumber, contactName = contactName, hasPhone = hasPhone, profiles = profiles, byNumber = byNumber, player = player }
