local labels = LocaleTable()
local player = GetResourceState('rsg-core') == 'started' and exports['rsg-core']:GetPlayerData() or nil
local isOpen, prop, ringing = false, nil, false
local call = nil -- { state = 'incoming' | 'outgoing' | 'active', number, name, since }

AddEventHandler('rsg-core:client:dataChanged', function(data)
    player = data
    if isOpen and data then SendNUIMessage({ action = 'money', money = data.money }) end
end)

local function notify(msg) exports['rsg-core']:Notify(msg) end

local function format(number)
    return (tostring(number):gsub('^(%d%d%d)(%d%d%d)(%d+)$', '%1-%2-%3'))
end

local function who(name, number) return name or format(number) end

---------------------------------------------------------------- holding the phone
local function loadDict(dict)
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do Wait(0) end
    return HasAnimDictLoaded(dict)
end

local function removeProp()
    if prop then
        if DoesEntityExist(prop) then DeleteEntity(prop) end
        prop = nil
    end
end

local function pose()
    if not Config.Animations then return end
    local ped = PlayerPedId()
    if not (isOpen or call) then
        StopAnimTask(ped, 'cellphone@', 'cellphone_text_read_base', 1.0)
        StopAnimTask(ped, 'cellphone@', 'cellphone_call_listen_base', 1.0)
        return removeProp()
    end
    if not prop then
        local model = joaat(Config.PhoneProp.model)
        RequestModel(model)
        local timeout = GetGameTimer() + 2000
        while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(0) end
        if not HasModelLoaded(model) then return end
        local c = GetEntityCoords(ped)
        prop = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
        SetModelAsNoLongerNeeded(model)
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, Config.PhoneProp.bone), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
    end
    local clip = (call and call.state == 'active' and not isOpen) and 'cellphone_call_listen_base' or 'cellphone_text_read_base'
    if loadDict('cellphone@') then TaskPlayAnim(ped, 'cellphone@', clip, 3.0, 3.0, -1, 50, 0, false, false, false) end
end

---------------------------------------------------------------- camera
local openPhone, closePhone
local camActive, recording = false, false

-- Where the gallery loads files from: the server address the player joined unless Config.Media.baseUrl is set.
local function mediaBase()
    if not Config.Media.enabled then return false end
    if Config.Media.baseUrl ~= '' then return Config.Media.baseUrl:gsub('/*$', '/') end
    return ('http://%s/%s/media/'):format(GetCurrentServerEndpoint(), GetCurrentResourceName())
end

local function help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function startCamera()
    if camActive then return end
    camActive = true
    local video, front, last = false, false, 0
    CreateMobilePhone(1)
    CellCamActivate(true, true)
    CreateThread(function()
        while camActive do
            local dead = player and player.metadata and player.metadata.dead
            if dead or IsPauseMenuActive() then break end
            DisableControlAction(0, 24, true) -- no punching while the camera is up
            DisableControlAction(0, 25, true)
            HideHudAndRadarThisFrame()
            HideHudComponentThisFrame(6) HideHudComponentThisFrame(7) HideHudComponentThisFrame(8) HideHudComponentThisFrame(9) HideHudComponentThisFrame(19)
            if recording then
                help(L('cam_recording'))
            else
                help(L(video and 'cam_help_video' or 'cam_help_photo'))
            end
            if IsControlJustPressed(1, 177) then break -- back
            elseif IsControlJustPressed(1, 27) then front = not front pcall(Citizen.InvokeNative, 0x2491A93618B7D6C9, front and true or false) -- selfie camera (native name differs between builds)
            elseif not recording and (IsControlJustPressed(1, 174) or IsControlJustPressed(1, 175)) then video = not video
            elseif IsControlJustPressed(1, 176) and GetGameTimer() - last > Config.Media.cooldown then
                last = GetGameTimer()
                if recording then
                    TriggerServerEvent('rsg-phone:server:stopVideo')
                else
                    TriggerServerEvent('rsg-phone:server:capture', video and 'video' or 'photo')
                end
            end
            Wait(0)
        end
        if recording then TriggerServerEvent('rsg-phone:server:stopVideo') end
        DestroyMobilePhone()
        CellCamActivate(false, false)
        camActive = false
        Wait(300)
        openPhone()
    end)
end

RegisterNetEvent('rsg-phone:client:recording', function(on)
    recording = on and true or false
end)

RegisterNetEvent('rsg-phone:client:mediaSaved', function(data)
    notify(L(data.kind == 'video' and 'cam_saved_video' or 'cam_saved_photo'))
    if isOpen then SendNUIMessage({ action = 'media', item = data }) end
end)

RegisterNUICallback('camera', function(_, cb)
    cb({})
    if not Config.Media.enabled then return end
    closePhone()
    CreateThread(function()
        Wait(200)
        startCamera()
    end)
end)

---------------------------------------------------------------- opening and closing
-- Keeps push-to-talk working while the screen has the mouse: the game ignores every other control meanwhile.
local function holdControls()
    CreateThread(function()
        while isOpen do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            Wait(0)
        end
    end)
end

function closePhone()
    if not isOpen then return end
    isOpen = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })
    CreateThread(pose)
end

function openPhone()
    if isOpen or not player then return end
    if player.metadata.dead or IsPauseMenuActive() or not IsScreenFadedIn() then return end
    local init = Callback.await('init')
    if not init or not init.ok then
        return notify(L((init and init.err) or 'err_generic'))
    end
    isOpen = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    holdControls()
    SendNUIMessage({
        action = 'open', labels = labels, backgrounds = Config.Backgrounds, init = init, money = player.money,
        call = call, services = #Config.Services > 0, taxi = GetResourceState('rsg-taxi') == 'started',
        clock = ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()), media = mediaBase(),
    })
    CreateThread(pose)
    CreateThread(function()
        while isOpen do
            Wait(1000)
            if not player or player.metadata.dead or IsPauseMenuActive() then return closePhone() end
            SendNUIMessage({ action = 'clock', clock = ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()) })
        end
    end)
end

RegisterCommand('phone', function()
    if isOpen then closePhone() else openPhone() end
end, false)
RegisterKeyMapping('phone', L('key_phone'), 'keyboard', Config.Keys.open)

-- The inventory item calls this (see README).
RegisterNetEvent('rsg-phone:client:open', function()
    Wait(150)
    openPhone()
end)

exports('OpenPhone', openPhone)
exports('ClosePhone', closePhone)
exports('IsPhoneOpen', function() return isOpen end)

---------------------------------------------------------------- NUI
local allowed = {
    saveSettings = true, contactAdd = true, contactDelete = true, history = true, call = true, answer = true, hangup = true,
    conversations = true, thread = true, send = true, mails = true, mailRead = true, mailDelete = true, transfer = true,
    transactions = true, chirps = true, chirpPost = true, chirpDelete = true, services = true, alert = true,
    gallery = true, mediaDelete = true,
}

RegisterNUICallback('close', function(_, cb)
    closePhone()
    cb({})
end)

-- The Taxi app lives in rsg-taxi: close the phone and open its booking screen.
RegisterNUICallback('taxi', function(_, cb)
    cb({})
    closePhone()
    CreateThread(function()
        Wait(150)
        pcall(function() exports['rsg-taxi']:Open() end)
    end)
end)

RegisterNUICallback('rpc', function(data, cb)
    if type(data) ~= 'table' or not allowed[data.name] then return cb(false) end
    local result = Callback.await(data.name, table.unpack(type(data.args) == 'table' and data.args or {}))
    if data.name == 'call' and result and result.ok then
        call = { state = 'outgoing', number = result.number, name = result.name }
        CreateThread(pose)
    end
    cb(result or { ok = false, err = 'err_generic' })
end)

---------------------------------------------------------------- calls
local function startRing(silent)
    if ringing then return end
    ringing = true
    CreateThread(function()
        while ringing do
            if not silent then PlaySoundFrontend(-1, 'Remote_Ring', 'Phone_SoundSet_Michael', true) end
            Wait(3000)
        end
    end)
end

RegisterNetEvent('rsg-phone:client:incoming', function(data)
    call = { state = 'incoming', number = data.number, name = data.name, id = data.id }
    startRing(data.silent)
    notify(L('incoming_notice', who(data.name, data.number)))
    if isOpen then SendNUIMessage({ action = 'call', call = call }) end
end)

RegisterNetEvent('rsg-phone:client:callActive', function()
    ringing = false
    if not call then return end
    call.state, call.since = 'active', GetGameTimer()
    if isOpen then SendNUIMessage({ action = 'call', call = call }) end
    CreateThread(pose)
end)

local endMessages = {
    hangup = 'call_ended', dropped = 'call_ended', declined = 'call_declined', cancelled = 'call_cancelled', no_answer = 'call_no_answer',
}
RegisterNetEvent('rsg-phone:client:callEnded', function(_, reason, wasCallee)
    ringing = false
    local old = call
    call = nil
    if old and old.state == 'incoming' and (reason == 'cancelled' or reason == 'no_answer') then
        notify(L('missed_call_from', who(old.name, old.number)))
    elseif old then
        notify(L(endMessages[reason] or 'call_ended'))
    end
    if isOpen then SendNUIMessage({ action = 'call', call = false, reason = reason }) end
    CreateThread(pose)
end)

RegisterCommand('answercall', function()
    if call and call.state == 'incoming' then Callback.await('answer') end
end, false)
RegisterKeyMapping('answercall', L('key_answer'), 'keyboard', Config.Keys.answer)

RegisterCommand('hangupcall', function()
    if call then Callback.await('hangup') end
end, false)
RegisterKeyMapping('hangupcall', L('key_hangup'), 'keyboard', Config.Keys.hangup)

---------------------------------------------------------------- other events
RegisterNetEvent('rsg-phone:client:message', function(data)
    notify(L('message_from', who(data.name, data.from)))
    if not data.silent then PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true) end
    if isOpen then SendNUIMessage({ action = 'message', message = data }) end
end)

RegisterNetEvent('rsg-phone:client:mail', function(data)
    notify(L('mail_received', data.sender))
    if isOpen then SendNUIMessage({ action = 'mail' }) end
end)

RegisterNetEvent('rsg-phone:client:chirp', function(data)
    if isOpen then SendNUIMessage({ action = 'chirp', chirp = data }) end
end)

RegisterNetEvent('rsg-phone:client:transfer', function(data)
    notify(L('transfer_received', data.amount, who(data.name, data.from)))
end)

RegisterNetEvent('rsg-phone:client:alert', function(data)
    notify(L('alert_received', format(data.from), data.text))
    SetNewWaypoint(data.x + 0.0, data.y + 0.0)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) end
    local ped = PlayerPedId()
    StopAnimTask(ped, 'cellphone@', 'cellphone_text_read_base', 1.0)
    StopAnimTask(ped, 'cellphone@', 'cellphone_call_listen_base', 1.0)
    removeProp()
    if camActive then DestroyMobilePhone() CellCamActivate(false, false) end
end)
