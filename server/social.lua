-- Social apps: Feather (posts, likes, replies) and Groups (chats for several numbers).
local api = PhoneAPI
local ctx, fail, ready, cleanText, cleanNumber = api.ctx, api.fail, api.ready, api.cleanText, api.cleanNumber
local profiles, player, contactName, hasPhone = api.profiles, api.player, api.contactName, api.hasPhone
local core = exports['rsg-core']

AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    MySQL.update('DELETE FROM rsg_phone_feather_likes WHERE citizenid = ?', { cid })
    MySQL.update('DELETE FROM rsg_phone_feather WHERE citizenid = ?', { cid })
    MySQL.update('DELETE FROM rsg_phone_group_members WHERE citizenid = ?', { cid })
    MySQL.update('DELETE FROM rsg_phone_groups WHERE id NOT IN (SELECT DISTINCT grp FROM rsg_phone_group_members)')
    MySQL.update('DELETE FROM rsg_phone_group_messages WHERE grp NOT IN (SELECT id FROM rsg_phone_groups)')
end)

CreateThread(function()
    Wait(15000) -- the tables are created in MySQL.ready
    local days = Config.Feather.keepDays
    if days > 0 then
        MySQL.update('DELETE FROM rsg_phone_feather WHERE created < ?', { os.time() - days * 86400 })
        MySQL.update('DELETE FROM rsg_phone_feather WHERE parent > 0 AND parent NOT IN (SELECT id FROM (SELECT id FROM rsg_phone_feather) x)')
        MySQL.update('DELETE FROM rsg_phone_feather_likes WHERE post NOT IN (SELECT id FROM (SELECT id FROM rsg_phone_feather) x)')
    end
    if Config.MessageKeepDays > 0 then
        MySQL.update('DELETE FROM rsg_phone_group_messages WHERE sent < ?', { os.time() - Config.MessageKeepDays * 86400 })
    end
end)

---------------------------------------------------------------- Feather
local POST = [[SELECT f.id, f.handle, f.body, f.created, (f.citizenid = ?) AS mine,
    (SELECT COUNT(*) FROM rsg_phone_feather_likes l WHERE l.post = f.id) AS likes,
    (SELECT COUNT(*) FROM rsg_phone_feather_likes l WHERE l.post = f.id AND l.citizenid = ?) AS liked,
    (SELECT COUNT(*) FROM rsg_phone_feather r WHERE r.parent = f.id) AS replies FROM rsg_phone_feather f ]]

Callback.register('feather', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    return { ok = true, list = MySQL.query.await(POST .. 'WHERE f.parent = 0 ORDER BY f.id DESC LIMIT ?', { p.citizenid, p.citizenid, Config.Feather.feed }) }
end)

Callback.register('featherThread', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    local post = MySQL.single.await(POST .. 'WHERE f.id = ? AND f.parent = 0', { p.citizenid, p.citizenid, id })
    if not post then return fail('err_no_post') end
    return { ok = true, post = post, list = MySQL.query.await(POST .. 'WHERE f.parent = ? ORDER BY f.id ASC LIMIT 100', { p.citizenid, p.citizenid, id }) }
end)

Callback.register('featherPost', function(src, body, parent)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local d = player(src)
    if not d then return fail('err_invalid') end
    if p.settings.airplane then return fail('err_airplane') end
    body = cleanText(body, Config.Feather.length)
    parent = math.tointeger(parent) or 0
    if not body or parent < 0 then return fail('err_invalid') end
    if parent > 0 and not MySQL.scalar.await('SELECT 1 FROM rsg_phone_feather WHERE id = ? AND parent = 0', { parent }) then return fail('err_no_post') end
    if not ready(src, 'feather', Config.Feather.cooldown) then return fail('err_cooldown') end
    local handle = p.settings.handle or api.defaultHandle(d, p.number)
    MySQL.insert.await('INSERT INTO rsg_phone_feather (citizenid, handle, body, parent, created) VALUES (?, ?, ?, ?, ?)', { p.citizenid, handle, body, parent, os.time() })
    if Config.LogFeather then
        core:Log('phone', 'feather', { src = src, title = parent > 0 and 'Feather reply' or 'Feather post', text = body, fields = { { name = 'Handle', value = handle } } })
    end
    return { ok = true }
end)

Callback.register('featherLike', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id or not MySQL.scalar.await('SELECT 1 FROM rsg_phone_feather WHERE id = ?', { id }) then return fail('err_no_post') end
    if MySQL.update.await('DELETE FROM rsg_phone_feather_likes WHERE post = ? AND citizenid = ?', { id, p.citizenid }) == 0 then
        MySQL.insert.await('INSERT IGNORE INTO rsg_phone_feather_likes (post, citizenid) VALUES (?, ?)', { id, p.citizenid })
    end
    return { ok = true }
end)

Callback.register('featherDelete', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    if MySQL.update.await('DELETE FROM rsg_phone_feather WHERE id = ? AND citizenid = ?', { id, p.citizenid }) > 0 then
        MySQL.update('DELETE FROM rsg_phone_feather WHERE parent = ?', { id })
        MySQL.update('DELETE FROM rsg_phone_feather_likes WHERE post = ?', { id })
    end
    return { ok = true }
end)

---------------------------------------------------------------- Groups
local function isMember(id, cid)
    return MySQL.scalar.await('SELECT 1 FROM rsg_phone_group_members WHERE grp = ? AND citizenid = ?', { id, cid }) ~= nil
end

local function groupCount(cid)
    return MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_group_members WHERE citizenid = ?', { cid }) or 0
end

local function srcOf(cid)
    for s, pr in pairs(profiles) do if pr.citizenid == cid then return s end end
end

local function tellAdded(cid, name)
    local s = srcOf(cid)
    if s then TriggerClientEvent('rsg-phone:client:groupAdded', s, { name = name }) end
end

Callback.register('groups', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    return { ok = true, list = MySQL.query.await([[SELECT g.id, g.name,
        (SELECT COUNT(*) FROM rsg_phone_group_members x WHERE x.grp = g.id) AS members,
        (SELECT body FROM rsg_phone_group_messages m WHERE m.grp = g.id ORDER BY m.id DESC LIMIT 1) AS last,
        COALESCE((SELECT sent FROM rsg_phone_group_messages m WHERE m.grp = g.id ORDER BY m.id DESC LIMIT 1), g.created) AS active
        FROM rsg_phone_groups g JOIN rsg_phone_group_members me ON me.grp = g.id AND me.citizenid = ? ORDER BY active DESC]], { p.citizenid }) }
end)

Callback.register('groupCreate', function(src, name, numbers)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if p.settings.airplane then return fail('err_airplane') end
    local G = Config.Groups
    name = cleanText(name, G.nameLength)
    if not name or type(numbers) ~= 'string' or #numbers > 400 then return fail('err_invalid') end
    if not ready(src, 'groupnew', 3000) then return fail('err_cooldown') end
    if groupCount(p.citizenid) >= G.maxPerPlayer then return fail('err_group_full') end
    local seen, others = { [p.number] = true }, {}
    for token in numbers:gmatch('[^,;%s]+') do
        local n = cleanNumber(token)
        if n and not seen[n] and #others < G.maxMembers - 1 then
            seen[n] = true
            local cid = MySQL.scalar.await('SELECT citizenid FROM rsg_phone_profiles WHERE phone = ?', { n })
            if cid and groupCount(cid) < G.maxPerPlayer then others[#others + 1] = cid end
        end
    end
    if #others == 0 then return fail('err_group_members') end
    local now = os.time()
    local id = MySQL.insert.await('INSERT INTO rsg_phone_groups (name, created) VALUES (?, ?)', { name, now })
    MySQL.insert.await('INSERT INTO rsg_phone_group_members (grp, citizenid, joined) VALUES (?, ?, ?)', { id, p.citizenid, now })
    for _, cid in ipairs(others) do
        MySQL.insert.await('INSERT INTO rsg_phone_group_members (grp, citizenid, joined) VALUES (?, ?, ?)', { id, cid, now })
        tellAdded(cid, name)
    end
    core:Log('phone', 'group', { src = src, title = 'Group created', fields = { { name = 'Name', value = name }, { name = 'Members', value = tostring(#others + 1) } } })
    return { ok = true, id = id }
end)

Callback.register('groupThread', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id or not isMember(id, p.citizenid) then return fail('err_no_group') end
    local name = MySQL.scalar.await('SELECT name FROM rsg_phone_groups WHERE id = ?', { id })
    local members = MySQL.query.await('SELECT p.phone FROM rsg_phone_group_members m JOIN rsg_phone_profiles p ON p.citizenid = m.citizenid WHERE m.grp = ? ORDER BY m.joined', { id })
    local list = MySQL.query.await('SELECT sender, body, sent FROM rsg_phone_group_messages WHERE grp = ? ORDER BY id DESC LIMIT ?', { id, Config.Groups.history })
    local numbers = {}
    for _, m in ipairs(members) do numbers[#numbers + 1] = m.phone end
    return { ok = true, name = name, me = p.number, members = numbers, list = list }
end)

Callback.register('groupSend', function(src, id, body)
    local p, err = ctx(src)
    if not p then return fail(err) end
    if p.settings.airplane then return fail('err_airplane') end
    id, body = math.tointeger(id), cleanText(body, Config.Groups.length)
    if not id or not body then return fail('err_invalid') end
    if not isMember(id, p.citizenid) then return fail('err_no_group') end
    if not ready(src, 'groupmsg', Config.Groups.cooldown) then return fail('err_cooldown') end
    local now = os.time()
    MySQL.insert.await('INSERT INTO rsg_phone_group_messages (grp, sender, body, sent) VALUES (?, ?, ?, ?)', { id, p.number, body, now })
    MySQL.update('DELETE FROM rsg_phone_group_messages WHERE grp = ? AND id NOT IN (SELECT id FROM (SELECT id FROM rsg_phone_group_messages WHERE grp = ? ORDER BY id DESC LIMIT ?) x)',
        { id, id, Config.Groups.keep })
    local name = MySQL.scalar.await('SELECT name FROM rsg_phone_groups WHERE id = ?', { id })
    local member = {}
    for _, m in ipairs(MySQL.query.await('SELECT citizenid FROM rsg_phone_group_members WHERE grp = ?', { id })) do member[m.citizenid] = true end
    for s, pr in pairs(profiles) do
        if s ~= src and member[pr.citizenid] and not pr.settings.airplane and hasPhone(s) then
            TriggerClientEvent('rsg-phone:client:group', s, { id = id, group = name, from = p.number, name = contactName(pr.citizenid, p.number), body = body, sent = now, silent = pr.settings.dnd == true })
        end
    end
    return { ok = true, sent = now }
end)

Callback.register('groupAdd', function(src, id, number)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id, number = math.tointeger(id), cleanNumber(number)
    if not id or not number then return fail('err_invalid') end
    if not isMember(id, p.citizenid) then return fail('err_no_group') end
    if not ready(src, 'groupadd', 1500) then return fail('err_cooldown') end
    local cid = MySQL.scalar.await('SELECT citizenid FROM rsg_phone_profiles WHERE phone = ?', { number })
    if not cid then return fail('err_not_found') end
    if isMember(id, cid) then return fail('err_member') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_group_members WHERE grp = ?', { id }) or 0
    if count >= Config.Groups.maxMembers or groupCount(cid) >= Config.Groups.maxPerPlayer then return fail('err_group_full') end
    MySQL.insert.await('INSERT IGNORE INTO rsg_phone_group_members (grp, citizenid, joined) VALUES (?, ?, ?)', { id, cid, os.time() })
    tellAdded(cid, MySQL.scalar.await('SELECT name FROM rsg_phone_groups WHERE id = ?', { id }) or '')
    return { ok = true }
end)

Callback.register('groupLeave', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_group_members WHERE grp = ? AND citizenid = ?', { id, p.citizenid })
    if (MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_group_members WHERE grp = ?', { id }) or 0) == 0 then
        MySQL.update('DELETE FROM rsg_phone_groups WHERE id = ?', { id })
        MySQL.update('DELETE FROM rsg_phone_group_messages WHERE grp = ?', { id })
    end
    return { ok = true }
end)
