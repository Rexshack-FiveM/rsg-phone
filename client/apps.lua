-- Phone system and everyday apps (client side).
for _, name in ipairs({ 'lockCheck', 'lockSet', 'notes', 'noteSave', 'noteDelete', 'events', 'eventSave', 'eventDelete',
    'billSend', 'bills', 'billPay', 'billClose', 'news', 'newsPost', 'newsDelete', 'darkJoin', 'darkSend',
    'feather', 'featherThread', 'featherPost', 'featherLike', 'featherDelete', 'groups', 'groupCreate', 'groupThread', 'groupSend', 'groupAdd', 'groupLeave',
    'vehicles', 'dealership', 'reputation', 'economy', 'casino', 'gallery', 'photo', 'photoDelete' }) do
    PhoneAllowed[name] = true
end

-- Weather app: the game's current weather and time from rsg-weather (when it is running).
RegisterNUICallback('weather', function(_, cb)
    if GetResourceState('rsg-weather') ~= 'started' then return cb({ ok = false }) end
    local ok, w = pcall(function() return exports['rsg-weather']:GetWeather() end)
    local ok2, hour, minute = pcall(function() return exports['rsg-weather']:GetTime() end)
    cb({ ok = ok and w ~= nil, w = ok and w or nil, h = ok2 and hour or GetClockHours(), m = ok2 and minute or GetClockMinutes() })
end)

-- Clock app: the timer ran out.
RegisterNUICallback('timerDone', function(_, cb)
    cb({})
    exports['rsg-core']:Notify({ description = L('timer_done'), type = 'info', icon = 'bell' })
    PlaySoundFrontend(-1, 'Remote_Ring', 'Phone_SoundSet_Michael', true)
end)

-- Maps app: set a waypoint to one of Config.Places.
RegisterNUICallback('places', function(_, cb) cb(Config.Places) end)
RegisterNUICallback('waypoint', function(data, cb)
    cb({})
    local place = type(data) == 'table' and Config.Places[tonumber(data.index)]
    if place then
        SetNewWaypoint(place.x + 0.0, place.y + 0.0)
        exports['rsg-core']:Notify(L('waypoint_set', place.name), 'info')
    end
end)

RegisterNetEvent('rsg-phone:client:invoice', function(data)
    local text = L('invoice_received', data.amount, data.name)
    exports['rsg-core']:Notify({ description = text, type = 'info', icon = 'money' })
    SendNUIMessage({ action = 'notif', text = text })
end)

RegisterNetEvent('rsg-phone:client:invoicePaid', function(data)
    local text = L('invoice_paid', data.amount, data.name)
    exports['rsg-core']:Notify({ description = text, type = 'success', icon = 'money' })
    SendNUIMessage({ action = 'notif', text = text })
end)

RegisterNetEvent('rsg-phone:client:dark', function(room, msg)
    SendNUIMessage({ action = 'dark', room = room, msg = msg })
end)

RegisterNetEvent('rsg-phone:client:group', function(data)
    local text = L('group_notice', data.name or data.from, data.group)
    if not data.silent then exports['rsg-core']:Notify({ description = text, type = 'info', icon = 'phone' }) end
    SendNUIMessage({ action = 'notif', text = text })
    SendNUIMessage({ action = 'group', msg = data })
end)

RegisterNetEvent('rsg-phone:client:groupAdded', function(data)
    local text = L('group_added', data.name)
    exports['rsg-core']:Notify({ description = text, type = 'success', icon = 'phone' })
    SendNUIMessage({ action = 'notif', text = text })
end)

-- Vehicles app: set a waypoint at the player's own car, or at the garage that keeps it. The server gave the position.
RegisterNUICallback('waypointXY', function(data, cb)
    cb({})
    local x, y = tonumber(data and data.x), tonumber(data and data.y)
    if x and y and math.abs(x) < 10000 and math.abs(y) < 10000 then
        SetNewWaypoint(x + 0.0, y + 0.0)
        exports['rsg-core']:Notify({ description = L('veh_marked'), type = 'info', icon = 'car' })
    end
end)

-- Camera app: the shutter asks the server, which has rsg-screenshot take the picture and keep it.
RegisterNUICallback('shoot', function(_, cb)
    cb({})
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_SoundSet_Default', true)
    TriggerServerEvent('rsg-phone:server:shoot')
end)

-- Camera app: the player looks around while the right mouse button is held.
RegisterNUICallback('camLook', function(data, cb)
    cb({})
    PhoneLooking = type(data) == 'table' and data.on == true
end)

RegisterNetEvent('rsg-phone:client:photo', function(r)
    r = type(r) == 'table' and r or {}
    SendNUIMessage({ action = 'photo', ok = r.ok == true, err = r.err, id = r.id })
end)
