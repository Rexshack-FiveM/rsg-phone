-- Phone system and everyday apps: passcode, notes, calendar. Uses the helpers shared by server/main.lua.
local api = PhoneAPI
local ctx, fail, ready, cleanText, cleanNumber = api.ctx, api.fail, api.ready, api.cleanText, api.cleanNumber
local profiles, byNumber, player = api.profiles, api.byNumber, api.player
local core = exports['rsg-core']
local tries = {} -- src -> { n, wait } (cleared on logout: Enhanced reuses server IDs)

local function leave(src) tries[src] = nil end
AddEventHandler('playerDropped', function() leave(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', leave)

AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    MySQL.update('DELETE FROM rsg_phone_notes WHERE citizenid = ?', { cid })
    MySQL.update('DELETE FROM rsg_phone_events WHERE citizenid = ?', { cid })
end)

---------------------------------------------------------------- passcode
local function hash(cid, code)
    return MySQL.scalar.await('SELECT SHA2(?, 256)', { GetConvar('rsg_phone_pepper', '') .. ':' .. cid .. ':' .. code })
end

local function save(p)
    MySQL.update('UPDATE rsg_phone_profiles SET settings = ? WHERE citizenid = ?', { json.encode(p.settings), p.citizenid })
end

local function matches(src, p, code)
    local t = tries[src] or { n = 0, wait = 0 }
    tries[src] = t
    if os.time() < t.wait then return false, 'err_passcode_wait' end
    if type(code) ~= 'string' or not code:match('^%d%d%d%d$') then return false, 'err_passcode' end
    if hash(p.citizenid, code) == p.settings.lock then t.n = 0 return true end
    t.n = t.n + 1
    if t.n >= Config.Passcode.maxTries then t.n, t.wait = 0, os.time() + Config.Passcode.waitSeconds end
    return false, 'err_passcode'
end

Callback.register('lockCheck', function(src, code)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if not p.settings.lock then return { ok = true } end
    local ok, e = matches(src, p, code)
    if not ok then return fail(e) end
    return { ok = true }
end)

-- old is required when a passcode exists. new = '' removes it.
Callback.register('lockSet', function(src, old, new)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if p.settings.lock then
        local ok, e = matches(src, p, old)
        if not ok then return fail(e) end
    end
    if new == '' then
        p.settings.lock = nil
    elseif type(new) == 'string' and new:match('^%d%d%d%d$') then
        p.settings.lock = hash(p.citizenid, new)
    else
        return fail('err_invalid')
    end
    save(p)
    return { ok = true, locked = p.settings.lock ~= nil }
end)

---------------------------------------------------------------- notes
local function longText(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%z\1-\9\11-\31]', ''):match('^%s*(.-)%s*$')
    if s == '' or (utf8.len(s) or max + 1) > max then return nil end
    return s
end

Callback.register('notes', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    return { ok = true, list = MySQL.query.await('SELECT id, title, body, updated FROM rsg_phone_notes WHERE citizenid = ? ORDER BY updated DESC LIMIT ?',
        { p.citizenid, Config.Notes.max }) }
end)

Callback.register('noteSave', function(src, id, title, body)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if not ready(src, 'notes', 500) then return fail('err_cooldown') end
    title, body = cleanText(title, Config.Notes.titleLength), longText(body, Config.Notes.bodyLength)
    id = math.tointeger(id) or 0
    if not title or not body then return fail('err_invalid') end
    if id > 0 then
        local n = MySQL.update.await('UPDATE rsg_phone_notes SET title = ?, body = ?, updated = ? WHERE id = ? AND citizenid = ?', { title, body, os.time(), id, p.citizenid })
        if n == 0 then return fail('err_not_found') end
    else
        if (MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_notes WHERE citizenid = ?', { p.citizenid }) or 0) >= Config.Notes.max then return fail('err_notes_full') end
        MySQL.insert.await('INSERT INTO rsg_phone_notes (citizenid, title, body, updated) VALUES (?, ?, ?, ?)', { p.citizenid, title, body, os.time() })
    end
    return { ok = true }
end)

Callback.register('noteDelete', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_notes WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    return { ok = true }
end)

---------------------------------------------------------------- calendar
Callback.register('events', function(src, month)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if type(month) ~= 'string' or not month:match('^%d%d%d%d%-%d%d$') then return fail('err_invalid') end
    return { ok = true, list = MySQL.query.await('SELECT id, title, day, at FROM rsg_phone_events WHERE citizenid = ? AND day LIKE ? ORDER BY day, at',
        { p.citizenid, month .. '-%' }) }
end)

Callback.register('eventSave', function(src, title, day, at)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if not ready(src, 'events', 500) then return fail('err_cooldown') end
    title = cleanText(title, Config.Events.titleLength)
    if not title or type(day) ~= 'string' or not day:match('^%d%d%d%d%-%d%d%-%d%d$') then return fail('err_invalid') end
    at = type(at) == 'string' and at or ''
    if at ~= '' and not at:match('^[0-2]%d:[0-5]%d$') then return fail('err_invalid') end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_events WHERE citizenid = ?', { p.citizenid }) or 0) >= Config.Events.max then return fail('err_events_full') end
    MySQL.insert.await('INSERT INTO rsg_phone_events (citizenid, title, day, at) VALUES (?, ?, ?, ?)', { p.citizenid, title, day, at })
    return { ok = true }
end)

Callback.register('eventDelete', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_events WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    return { ok = true }
end)

---------------------------------------------------------------- billing
local function jobAllowed(list, src)
    local j = core:GetJob(src)
    if not j then return false end
    for _, name in ipairs(list) do if j.name == name then return true end end
    return false
end

local function fullName(d)
    local ci = d.charinfo or {}
    return ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):sub(1, 60)
end

AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    MySQL.update("UPDATE rsg_phone_invoices SET status = 'void' WHERE (from_cid = ? OR to_cid = ?) AND status = 'open'", { cid, cid })
end)

Callback.register('billSend', function(src, number, amount, reason)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d then return fail('err_invalid') end
    if p.settings.airplane then return fail('err_airplane') end
    local B = Config.Billing
    if not jobAllowed(B.jobs, src) then return fail('err_bill_job') end
    number, amount, reason = cleanNumber(number), math.tointeger(tonumber(amount)), cleanText(reason, B.reasonLength)
    if not number or not amount or amount < 1 or amount > B.max or not reason then return fail('err_invalid') end
    if number == p.number then return fail('err_self') end
    local target = byNumber[number]
    if not target or not profiles[target] then return fail('err_offline') end
    if not ready(src, 'bill', B.cooldown) then return fail('err_cooldown') end
    local td = player(target)
    if not td then return fail('err_offline') end
    local open = MySQL.scalar.await("SELECT COUNT(*) FROM rsg_phone_invoices WHERE from_cid = ? AND to_cid = ? AND status = 'open'", { p.citizenid, td.citizenid }) or 0
    if open >= B.openPerPlayer then return fail('err_bill_many') end
    MySQL.insert.await('INSERT INTO rsg_phone_invoices (from_cid, from_name, to_cid, to_name, amount, reason, created) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { p.citizenid, fullName(d), td.citizenid, fullName(td), amount, reason, os.time() })
    TriggerClientEvent('rsg-phone:client:invoice', target, { amount = amount, name = fullName(d) })
    if Config.LogBilling then
        core:Log('phone', 'invoice', { src = src, target = target, title = 'Invoice sent', fields = { { name = 'Amount', value = '$' .. amount }, { name = 'Reason', value = reason } } })
    end
    return { ok = true }
end)

CreateThread(function() -- old bills go once an hour
    Wait(15000) -- the tables are created in MySQL.ready
    while true do
        MySQL.update('DELETE FROM rsg_phone_invoices WHERE created < ?', { os.time() - Config.Billing.keepDays * 86400 })
        Wait(3600000)
    end
end)

Callback.register('bills', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    return { ok = true,
        incoming = MySQL.query.await('SELECT id, from_name AS name, amount, reason, status, created FROM rsg_phone_invoices WHERE to_cid = ? ORDER BY id DESC LIMIT 30', { p.citizenid }),
        outgoing = jobAllowed(Config.Billing.jobs, src) and MySQL.query.await('SELECT id, to_name AS name, amount, reason, status, created FROM rsg_phone_invoices WHERE from_cid = ? ORDER BY id DESC LIMIT 30', { p.citizenid }) or {},
        canBill = jobAllowed(Config.Billing.jobs, src) }
end)

Callback.register('billPay', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    if not ready(src, 'billpay', 1500) then return fail('err_cooldown') end
    local inv = MySQL.single.await("SELECT * FROM rsg_phone_invoices WHERE id = ? AND to_cid = ? AND status = 'open'", { id, p.citizenid })
    if not inv then return fail('err_no_bill') end
    local biller
    for s, pr in pairs(profiles) do if pr.citizenid == inv.from_cid then biller = s end end
    if not biller then return fail('err_offline') end
    -- Claim the invoice first so a double click cannot pay it twice.
    if MySQL.update.await("UPDATE rsg_phone_invoices SET status = 'paid' WHERE id = ? AND status = 'open'", { id }) ~= 1 then return fail('err_no_bill') end
    if not core:RemoveMoney(src, 'bank', inv.amount, 'transfer:invoice_out') then
        MySQL.update("UPDATE rsg_phone_invoices SET status = 'open' WHERE id = ?", { id })
        return fail('err_insufficient')
    end
    -- by citizen ID: either of them may have left while the database answered
    if not core:PayCharacter(inv.from_cid, 'bank', inv.amount, 'transfer:invoice_in') then
        core:PayCharacter(p.citizenid, 'bank', inv.amount, 'transfer:invoice_back')
        MySQL.update("UPDATE rsg_phone_invoices SET status = 'open' WHERE id = ?", { id })
        return fail('err_offline')
    end
    TriggerClientEvent('rsg-phone:client:invoicePaid', biller, { amount = inv.amount, name = inv.to_name })
    if Config.LogBilling then
        core:Log('phone', 'invoice', { src = src, target = biller, title = 'Invoice paid', level = inv.amount >= Config.LogTransferAlert and 'alert' or 'success',
            fields = { { name = 'Amount', value = '$' .. inv.amount }, { name = 'Reason', value = inv.reason } } })
    end
    return { ok = true }
end)

-- Payer declines, or the biller cancels, an open invoice.
Callback.register('billClose', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await("UPDATE rsg_phone_invoices SET status = 'closed' WHERE id = ? AND status = 'open' AND (to_cid = ? OR from_cid = ?)", { id, p.citizenid, p.citizenid })
    return { ok = true }
end)

---------------------------------------------------------------- Weazel News
local function isStaff(src) return IsPlayerAceAllowed(src, 'rsg.admin') end

Callback.register('news', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    return { ok = true, canPost = isStaff(src) or jobAllowed(Config.News.jobs, src),
        list = MySQL.query.await('SELECT id, author, title, body, created FROM rsg_phone_news ORDER BY id DESC LIMIT ?', { Config.News.keep }) }
end)

Callback.register('newsPost', function(src, title, body)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d then return fail('err_invalid') end
    if not (isStaff(src) or jobAllowed(Config.News.jobs, src)) then return fail('err_news_job') end
    if not ready(src, 'news', Config.News.cooldown) then return fail('err_cooldown') end
    title, body = cleanText(title, Config.News.titleLength), longText(body, Config.News.bodyLength)
    if not title or not body then return fail('err_invalid') end
    MySQL.insert.await('INSERT INTO rsg_phone_news (author, author_cid, title, body, created) VALUES (?, ?, ?, ?, ?)', { fullName(d), p.citizenid, title, body, os.time() })
    MySQL.update('DELETE FROM rsg_phone_news WHERE id NOT IN (SELECT id FROM (SELECT id FROM rsg_phone_news ORDER BY id DESC LIMIT ?) x)', { Config.News.keep })
    core:Log('phone', 'news', { src = src, title = 'News published', text = title })
    return { ok = true }
end)

Callback.register('newsDelete', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_news WHERE id = ? AND (author_cid = ? OR ?)', { id, p.citizenid, isStaff(src) })
    return { ok = true }
end)

---------------------------------------------------------------- DarkChat
local rooms, aliases = {}, {} -- room -> { msgs, last }; src -> { room -> alias }, cleared on logout

local function darkLeave(src) aliases[src] = nil end
AddEventHandler('playerDropped', function() darkLeave(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', darkLeave)

local function roomName(r)
    if type(r) ~= 'string' then return nil end
    r = r:lower():gsub('^#', '')
    return r:match('^[%w_]+$') and #r >= 2 and #r <= 20 and r or nil
end

Callback.register('darkJoin', function(src, room)
    local p, err = ctx(src)
    if not p then return fail(err) end
    room = roomName(room)
    if not room then return fail('err_invalid') end
    aliases[src] = aliases[src] or {}
    if not aliases[src][room] then aliases[src][room] = ('Anon-%04d'):format(math.random(0, 9999)) end
    local r = rooms[room]
    return { ok = true, room = room, alias = aliases[src][room], list = r and r.msgs or {} }
end)

Callback.register('darkSend', function(src, room, text)
    local p, err = ctx(src)
    if not p then return fail(err) end
    room = roomName(room)
    text = cleanText(text, Config.DarkChat.length)
    if not room or not text or not (aliases[src] and aliases[src][room]) then return fail('err_invalid') end
    if not ready(src, 'dark', Config.DarkChat.cooldown) then return fail('err_cooldown') end
    local r = rooms[room] or { msgs = {} }
    rooms[room] = r
    local m = { alias = aliases[src][room], text = text, time = os.time() }
    r.msgs[#r.msgs + 1] = m
    if #r.msgs > Config.DarkChat.history then table.remove(r.msgs, 1) end
    r.last = os.time()
    for s, al in pairs(aliases) do
        if al[room] and profiles[s] and not profiles[s].settings.airplane then TriggerClientEvent('rsg-phone:client:dark', s, room, m) end
    end
    if Config.LogDarkChat then core:Log('phone', 'darkchat', { src = src, title = 'DarkChat post', text = text, fields = { { name = 'Room', value = room } } }) end
    return { ok = true }
end)

CreateThread(function()
    while true do
        Wait(60000)
        for name, r in pairs(rooms) do
            if os.time() - (r.last or 0) > Config.DarkChat.roomIdleMinutes * 60 then rooms[name] = nil end
        end
    end
end)
