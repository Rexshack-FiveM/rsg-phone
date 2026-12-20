-- Phone system and everyday apps: passcode, notes, calendar. Uses the helpers shared by server/main.lua.
local api = PhoneAPI
local ctx, fail, ready, cleanText = api.ctx, api.fail, api.ready, api.cleanText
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
