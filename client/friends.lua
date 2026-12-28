-- Find Friends (client side): names of places for the app, and friends on the game's own map.
for _, name in ipairs({ 'friendAdd', 'friendAnswer', 'friendRemove', 'friendShare', 'friendSet' }) do PhoneAllowed[name] = true end

local F = Config.FindFriends
local blips, lastPush = {}, 0 -- phone number -> blip

local function format(number) return (tostring(number):gsub('^(%d%d%d)(%d%d%d)(%d+)$', '%1-%2-%3')) end

local function clear()
    for number, blip in pairs(blips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
        blips[number] = nil
    end
end

local function placeName(x, y, z)
    local zone = GetLabelText(GetNameOfZone(x, y, z))
    if zone == 'NULL' then zone = '' end
    local street = GetStreetNameFromHashKey((GetStreetNameAtCoord(x, y, z))) or ''
    if street ~= '' and zone ~= '' then return street .. ', ' .. zone end
    return street ~= '' and street or zone
end

RegisterNUICallback('friends', function(_, cb)
    local r = Callback.await('friends')
    if r and r.ok then
        for _, f in ipairs(r.list) do
            if f.x then f.place = placeName(f.x + 0.0, f.y + 0.0, f.z + 0.0) end
        end
    end
    cb(r or { ok = false, err = 'err_generic' })
end)

RegisterNUICallback('friendWaypoint', function(data, cb)
    cb({})
    local x, y = tonumber(data and data.x), tonumber(data and data.y)
    if x and y and math.abs(x) < 10000 and math.abs(y) < 10000 then SetNewWaypoint(x + 0.0, y + 0.0) end
end)

-- The full list every few seconds while friends can be seen, and one empty list when that ends.
RegisterNetEvent('rsg-phone:client:friendsMap', function(list)
    lastPush = GetGameTimer()
    local seen = {}
    for _, f in ipairs(list) do
        local blip = blips[f.number]
        if blip and DoesBlipExist(blip) then
            SetBlipCoords(blip, f.x + 0.0, f.y + 0.0, f.z + 0.0)
        else
            blip = AddBlipForCoord(f.x + 0.0, f.y + 0.0, f.z + 0.0)
            SetBlipSprite(blip, F.blip.sprite)
            SetBlipColour(blip, F.blip.colour)
            SetBlipScale(blip, F.blip.scale)
            SetBlipDisplay(blip, F.blip.minimap and 2 or 4) -- 2: map and minimap, 4: map only
            SetBlipAsShortRange(blip, false)
            blips[f.number] = blip
        end
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(((f.name or format(f.number)):gsub('~', '')))
        EndTextCommandSetBlipName(blip)
        seen[f.number] = true
    end
    for number, blip in pairs(blips) do
        if not seen[number] then
            if DoesBlipExist(blip) then RemoveBlip(blip) end
            blips[number] = nil
        end
    end
end)

-- After a logout nothing is sent any more, so blips that are not renewed go away by themselves.
CreateThread(function()
    while true do
        Wait(5000)
        if next(blips) and GetGameTimer() - lastPush > F.refreshSeconds * 3000 + 5000 then clear() end
    end
end)

RegisterNetEvent('rsg-phone:client:friend', function(data)
    local text = L(data.kind == 'asks' and 'ff_notice_asks' or 'ff_notice_accepted', data.name or format(data.from))
    if not data.silent then exports['rsg-core']:Notify({ description = text, type = data.kind == 'asks' and 'info' or 'success', icon = 'phone' }) end
    SendNUIMessage({ action = 'notif', text = text })
    SendNUIMessage({ action = 'friend' })
end)

AddEventHandler('onResourceStop', function(res) if res == GetCurrentResourceName() then clear() end end)
