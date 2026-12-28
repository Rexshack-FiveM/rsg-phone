-- Camera and Gallery: photos are taken by rsg-screenshot (the server asks this player's game for a picture) and kept in the database.
local api = PhoneAPI
local ctx, fail, ready = api.ctx, api.fail, api.ready
local profiles = api.profiles
local core = exports['rsg-core']

-- What rsg-screenshot says when the game gives no picture, as a text the player can act on.
local REASONS = { black = 'err_photo_black', no_view = 'err_photo_no_view' }

local shooting = {} -- src -> true while a picture is being taken (cleared on logout: Enhanced reuses server IDs)

local function leave(src) shooting[src] = nil end
AddEventHandler('playerDropped', function() leave(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', leave)

AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    MySQL.update('DELETE FROM rsg_phone_photos WHERE citizenid = ?', { cid })
end)

CreateThread(function()
    Wait(2000)
    local days = Config.Camera.keepDays
    if days and days > 0 then
        MySQL.update('DELETE FROM rsg_phone_photos WHERE created < ?', { os.time() - days * 86400 })
    end
end)

local function reply(src, ok, err, id)
    TriggerClientEvent('rsg-phone:client:photo', src, { ok = ok, err = err, id = id })
end

-- The shutter. The client only asks: the picture itself comes from rsg-screenshot, which checks who answers.
RegisterNetEvent('rsg-phone:server:shoot', function()
    local src = source
    local p, err = ctx(src)
    if not p then return reply(src, false, err) end
    if GetResourceState('rsg-screenshot') ~= 'started' then return reply(src, false, 'err_unavailable') end
    if shooting[src] then return reply(src, false, 'err_cooldown') end
    if not ready(src, 'shoot', Config.Camera.cooldown) then return reply(src, false, 'err_cooldown') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_photos WHERE citizenid = ?', { p.citizenid }) or 0
    if count >= Config.Camera.maxPerPlayer then return reply(src, false, 'err_photo_full') end

    local cid = p.citizenid
    shooting[src] = true
    local ok, started = pcall(function()
        return exports['rsg-screenshot']:RequestClientScreenshot(src, {
            encoding = Config.Camera.encoding, quality = Config.Camera.quality,
            maxWidth = Config.Camera.maxWidth, maxHeight = Config.Camera.maxHeight,
        }, function(data, e)
            shooting[src] = nil
            local now = profiles[src]
            -- The player left or changed character while the picture was on its way.
            if not now or now.citizenid ~= cid then return end
            if e then
                print(('[rsg-phone] no photo for player %d: %s'):format(src, tostring(e):gsub('[%c^]', ' '):sub(1, 80)))
                return reply(src, false, REASONS[e] or 'err_photo_failed')
            end
            if type(data) ~= 'string' or #data > Config.Camera.maxKB * 1024 or not data:match('^data:image/%a+;base64,') then
                return reply(src, false, 'err_photo_failed')
            end
            local id = MySQL.insert.await('INSERT INTO rsg_phone_photos (citizenid, data, created) VALUES (?, ?, ?)', { cid, data, os.time() })
            if Config.LogPhotos then
                core:Log('phone', 'photo', { src = src, title = 'Photo taken', text = 'The picture is not logged.' })
            end
            reply(src, true, nil, id)
        end)
    end)
    if not ok or (not started and shooting[src]) then
        shooting[src] = nil
        reply(src, false, 'err_photo_failed')
    end
end)

Callback.register('gallery', function(src, page)
    local p, err = ctx(src)
    if not p then return fail(err) end
    page = math.tointeger(page) or 1
    local size = Config.Camera.page
    local total = MySQL.scalar.await('SELECT COUNT(*) FROM rsg_phone_photos WHERE citizenid = ?', { p.citizenid }) or 0
    local pages = math.max(1, math.ceil(total / size))
    if page < 1 then page = 1 elseif page > pages then page = pages end
    local rows = MySQL.query.await('SELECT id, created FROM rsg_phone_photos WHERE citizenid = ? ORDER BY id DESC LIMIT ? OFFSET ?',
        { p.citizenid, size, (page - 1) * size }) or {}
    return { ok = true, list = rows, total = total, page = page, pages = pages, max = Config.Camera.maxPerPlayer }
end)

Callback.register('photo', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    local data = MySQL.scalar.await('SELECT data FROM rsg_phone_photos WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    if not data then return fail('err_invalid') end
    return { ok = true, data = data }
end)

Callback.register('photoDelete', function(src, id)
    local p, err = ctx(src)
    if not p then return fail(err) end
    id = math.tointeger(id)
    if not id then return fail('err_invalid') end
    MySQL.update.await('DELETE FROM rsg_phone_photos WHERE id = ? AND citizenid = ?', { id, p.citizenid })
    return { ok = true }
end)
