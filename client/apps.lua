-- Phone system and everyday apps (client side).
for _, name in ipairs({ 'lockCheck', 'lockSet', 'notes', 'noteSave', 'noteDelete', 'events', 'eventSave', 'eventDelete' }) do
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
    exports['rsg-core']:Notify(L('timer_done'))
    PlaySoundFrontend(-1, 'Remote_Ring', 'Phone_SoundSet_Michael', true)
end)
