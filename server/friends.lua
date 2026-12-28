-- Find Friends: two characters who both agreed see each other on the map.
-- Every pair is kept in memory (the table is small and read every few seconds) and written to rsg_phone_friends on a change.
local api = PhoneAPI
local ctx, fail, ready, cleanNumber = api.ctx, api.fail, api.ready, api.cleanNumber
local profiles, byNumber, contactName, hasPhone = api.profiles, api.byNumber, api.contactName, api.hasPhone
local core = exports['rsg-core']
local F = Config.FindFriends

local links, numbers = {}, {} -- citizenid -> { [other citizenid] = pair }; citizenid -> phone number
local declined = {} -- 'asker>asked' -> time until which the asker cannot ask again
local places, carries, watching = {}, {}, {} -- src -> last known place; src -> has a phone on them; src -> was sent friends last time
local loaded = false

---------------------------------------------------------------- pairs
-- a and b are in alphabetical order, so two characters can only ever have one row, whoever asked.
local function order(x, y) if x < y then return x, y end return y, x end

local function pairOf(x, y) return links[x] and links[x][y] end

local function link(row)
    links[row.a], links[row.b] = links[row.a] or {}, links[row.b] or {}
    links[row.a][row.b], links[row.b][row.a] = row, row
end

local function unlink(row)
    if links[row.a] then links[row.a][row.b] = nil end
    if links[row.b] then links[row.b][row.a] = nil end
end

local function count(cid)
    local n = 0
    for _ in pairs(links[cid] or {}) do n = n + 1 end
    return n
end

-- True when cid lets the other one of this pair see them.
local function shares(row, cid) if cid == row.a then return row.shareA end return row.shareB end

CreateThread(function()
    while not PhoneTablesReady do Wait(200) end
    local rows = MySQL.query.await([[SELECT f.a, f.b, f.asker, f.accepted, f.share_a, f.share_b, pa.phone AS phone_a, pb.phone AS phone_b
        FROM rsg_phone_friends f JOIN rsg_phone_profiles pa ON pa.citizenid = f.a JOIN rsg_phone_profiles pb ON pb.citizenid = f.b]]) or {}
    local function yes(v) return v == true or v == 1 end -- oxmysql may give a TINYINT(1) back as a boolean
    for _, r in ipairs(rows) do
        numbers[r.a], numbers[r.b] = r.phone_a, r.phone_b
        link({ a = r.a, b = r.b, asker = r.asker, accepted = yes(r.accepted), shareA = yes(r.share_a), shareB = yes(r.share_b) })
    end
    loaded = true
end)

AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    MySQL.update('DELETE FROM rsg_phone_friends WHERE a = ? OR b = ?', { cid, cid })
    for other in pairs(links[cid] or {}) do if links[other] then links[other][cid] = nil end end
    links[cid], numbers[cid] = nil, nil
end)

---------------------------------------------------------------- who is where
local function leave(src) places[src], carries[src], watching[src] = nil, nil, nil end
AddEventHandler('playerDropped', function() leave(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', leave)

-- The phone keeps the last place with a signal. Homes, labs and other rooms are in their own world or far below the map, where
-- the coordinates mean nothing, so friends see the spot where the player went in.
local function track(src, p)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local c = GetEntityCoords(ped)
    local old = places[src]
    if GetPlayerRoutingBucket(src) == 0 and c.z > F.lowest then
        places[src] = { cid = p.citizenid, x = c.x, y = c.y, z = c.z, at = os.time(), signal = true }
    elseif old then
        old.signal = false
    end
end

-- The place of a friend as one player may see it, or nil. The reason (offline, hidden, airplane mode, no phone) is never told.
local function seenBy(row, viewer, friend)
    if not row.accepted or not shares(row, friend) then return nil end
    local src = byNumber[numbers[friend] or '']
    local p, at = src and profiles[src], src and places[src]
    if not p or p.citizenid ~= friend or not at or at.cid ~= friend then return nil end
    if p.settings.airplane or p.settings.findHide or not carries[src] then return nil end
    return at
end

-- The contact names of a player, read once and again after they change (see contactAdd and contactDelete).
local function nameOf(p, number)
    if not p.names then
        local names = {}
        for _, c in ipairs(MySQL.query.await('SELECT name, number FROM rsg_phone_contacts WHERE citizenid = ?', { p.citizenid }) or {}) do names[c.number] = c.name end
        p.names = names
    end
    return p.names[number]
end

-- Friends on the game's own map: sent only to players who have the switch on and have friends who can be seen.
local function push(src, p)
    local list = {}
    if p.settings.findMap ~= false and not p.settings.airplane and carries[src] then
        for other, row in pairs(links[p.citizenid]) do
            local at = seenBy(row, p.citizenid, other)
            if at then list[#list + 1] = { number = numbers[other], name = nameOf(p, numbers[other]), x = at.x, y = at.y, z = at.z } end
        end
    end
    if profiles[src] ~= p then return end -- left while the names were read
    if #list > 0 or watching[src] then TriggerClientEvent('rsg-phone:client:friendsMap', src, list) end
    watching[src] = #list > 0 or nil
end

CreateThread(function()
    while not loaded do Wait(500) end
    while true do
        Wait(F.refreshSeconds * 1000)
        local list = {}
        for src, p in pairs(profiles) do
            if next(links[p.citizenid] or {}) then list[#list + 1] = { src, p } end
        end
        for _, e in ipairs(list) do
            carries[e[1]] = hasPhone(e[1])
            track(e[1], e[2])
        end
        for _, e in ipairs(list) do
            local ok, err = pcall(push, e[1], e[2])
            if not ok then print(('^1[rsg-phone] Find Friends: %s^0'):format(tostring(err))) end
        end
    end
end)

---------------------------------------------------------------- app
local function save(p)
    MySQL.update('UPDATE rsg_phone_profiles SET settings = ? WHERE citizenid = ?', { json.encode(p.settings), p.citizenid })
end

-- Tells an online player something about a request.
local function tell(cid, event, number)
    local src = byNumber[numbers[cid] or '']
    local p = src and profiles[src]
    if not p or p.citizenid ~= cid or p.settings.airplane or not hasPhone(src) then return end
    TriggerClientEvent('rsg-phone:client:friend', src, { kind = event, from = number, name = contactName(cid, number), silent = p.settings.dnd == true })
end

local function log(src, title, from, to)
    if not F.log then return end
    core:Log('phone', 'friend', { src = src, target = byNumber[to], title = title, fields = { { name = 'From', value = from }, { name = 'To', value = to } } })
end

-- The player's pair with the owner of a number.
local function byNumberOf(p, number)
    number = cleanNumber(number)
    for other, row in pairs(number and links[p.citizenid] or {}) do
        if numbers[other] == number then return row, other, number end
    end
end

local function accept(row, src, p, other)
    row.accepted = true
    MySQL.update.await('UPDATE rsg_phone_friends SET accepted = 1 WHERE a = ? AND b = ?', { row.a, row.b })
    tell(other, 'accepted', p.number)
    log(src, 'Find Friends request accepted', p.number, numbers[other])
    return { ok = true, accepted = true }
end

Callback.register('friends', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if not loaded then return fail('err_generic') end
    carries[src] = true -- ctx has just checked it
    track(src, p)
    local now, list = os.time(), {}
    for other, row in pairs(links[p.citizenid] or {}) do
        local f = { number = numbers[other], state = row.accepted and 'friend' or (row.asker == p.citizenid and 'asked' or 'asks'), sharing = shares(row, p.citizenid) }
        local at = seenBy(row, p.citizenid, other)
        if at then f.x, f.y, f.z, f.signal, f.age = at.x, at.y, at.z, at.signal, now - at.at end
        list[#list + 1] = f
    end
    local me = places[src]
    return {
        ok = true, list = list, hidden = p.settings.findHide == true, map = p.settings.findMap ~= false,
        me = me and me.cid == p.citizenid and { x = me.x, y = me.y } or nil,
    }
end)

Callback.register('friendAdd', function(src, number)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if not loaded then return fail('err_generic') end
    if p.settings.airplane then return fail('err_airplane') end
    number = cleanNumber(number)
    if not number then return fail('err_invalid') end
    if number == p.number then return fail('err_self') end
    if not ready(src, 'friend', F.cooldown) then return fail('err_cooldown') end
    local cid = MySQL.scalar.await('SELECT citizenid FROM rsg_phone_profiles WHERE phone = ?', { number })
    if not cid then return fail('err_not_found') end
    local me = p.citizenid
    if profiles[src] ~= p then return fail('err_invalid') end
    local row = pairOf(me, cid)
    if row then
        -- Both asked each other: that is an answer.
        if not row.accepted and row.asker == cid then return accept(row, src, p, cid) end
        return fail(row.accepted and 'err_ff_already' or 'err_ff_asked')
    end
    local key, now = me .. '>' .. cid, os.time()
    if declined[key] and declined[key] > now then return fail('err_ff_wait') end
    declined[key] = nil
    if count(me) >= F.max or count(cid) >= F.max then return fail('err_ff_full') end
    local a, b = order(me, cid)
    row = { a = a, b = b, asker = me, accepted = false, shareA = true, shareB = true }
    numbers[me], numbers[cid] = p.number, number
    link(row) -- before the database wait, so a second request meanwhile finds it
    local ok = pcall(function()
        MySQL.insert.await('INSERT INTO rsg_phone_friends (a, b, asker, accepted, share_a, share_b, created) VALUES (?, ?, ?, 0, 1, 1, ?)', { a, b, me, now })
    end)
    if not ok then unlink(row) return fail('err_generic') end
    tell(cid, 'asks', p.number)
    log(src, 'Find Friends request', p.number, number)
    return { ok = true }
end)

Callback.register('friendAnswer', function(src, number, yes)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local row, other = byNumberOf(p, number)
    if not row or row.accepted or row.asker == p.citizenid then return fail('err_ff_gone') end
    if yes == true then return accept(row, src, p, other) end
    unlink(row)
    declined[other .. '>' .. p.citizenid] = os.time() + F.askAgainMinutes * 60
    MySQL.update.await('DELETE FROM rsg_phone_friends WHERE a = ? AND b = ?', { row.a, row.b })
    return { ok = true }
end)

-- Stops both ways. Also takes back a request that was not answered yet.
Callback.register('friendRemove', function(src, number)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local row, _, to = byNumberOf(p, number)
    if not row then return fail('err_ff_gone') end
    unlink(row)
    MySQL.update.await('DELETE FROM rsg_phone_friends WHERE a = ? AND b = ?', { row.a, row.b })
    if row.accepted then log(src, 'Find Friends friend removed', p.number, to) end
    return { ok = true }
end)

-- Whether this one friend may see the player.
Callback.register('friendShare', function(src, number, on)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local row = byNumberOf(p, number)
    if not row or not row.accepted then return fail('err_ff_gone') end
    local first = row.a == p.citizenid
    if first then row.shareA = on == true else row.shareB = on == true end
    MySQL.update.await('UPDATE rsg_phone_friends SET ' .. (first and 'share_a' or 'share_b') .. ' = ? WHERE a = ? AND b = ?', { on == true and 1 or 0, row.a, row.b })
    return { ok = true }
end)

-- hide: nobody sees the player. map: friends on the game's own map.
Callback.register('friendSet', function(src, what, on)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if what == 'hide' then p.settings.findHide = on == true or nil
    elseif what == 'map' then p.settings.findMap = on == true
    else return fail('err_invalid') end
    save(p)
    return { ok = true }
end)
