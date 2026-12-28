-- The lens of the phone: while the Camera app is open the player looks through the phone instead of from behind their back.
-- The lens stays at the player's own eyes, so it cannot be used to look around corners.
local C = Config.Lens
local cam, yaw, pitch, fov, carHeading, shownAt
local selfie, side, lookedAt = false, 0.0, 0 -- side: how far the selfie lens stands to one side of the face, in degrees

local function clamp(v, low, high) return math.max(low, math.min(high, v)) end

local function stop()
    if not cam then return end
    local old = cam
    cam = nil
    if selfie then TaskClearLookAt(PlayerPedId()) end
    selfie = false
    -- When another script has put its own camera on the screen, that one stays.
    local rendering = GetRenderingCam()
    if rendering == old or rendering == -1 then
        RenderScriptCams(false, false, 0, true, true)
        SetGameplayCamRelativeHeading(0.0)
    end
    DestroyCam(old, false)
end

local function direction(p, r)
    p, r = math.rad(p), math.rad(r)
    return vector3(-math.sin(r) * math.cos(p), math.cos(r) * math.cos(p), math.sin(p))
end

-- How far the lens can stand from the eyes in this direction before it is in a wall.
local function free(ped, eye, ahead, reach)
    local to = eye + ahead * (reach + 0.15)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(eye.x, eye.y, eye.z, to.x, to.y, to.z, 19, ped, 4) -- walls, vehicles, objects
    local _, hit, at = GetShapeTestResult(ray)
    if hit == 1 or hit == true then return clamp(#(at - eye) - 0.15, 0.0, reach) end
    return reach
end

-- The selfie lens stands at arm's length in front of the face and looks back at it.
local function placeSelfie(ped, eye, inCar)
    local from = yaw + side
    local ahead = direction(-pitch, from)
    local reach = inCar and C.selfieCar or free(ped, eye, ahead, C.selfieReach)
    local pos = eye + ahead * reach
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, pitch, 0.0, from + 180.0, 2)
    SetCamFov(cam, fov)
    if GetGameTimer() - lookedAt > 400 then
        lookedAt = GetGameTimer()
        TaskLookAtCoord(ped, pos.x, pos.y, pos.z, 1000, 2048, 3)
    end
end

local function place(ped)
    local vehicle = GetVehiclePedIsIn(ped, false)
    local eye
    if vehicle ~= 0 then
        eye = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) -- head
        local heading = GetEntityHeading(vehicle) -- the view turns along with the vehicle
        if carHeading then yaw = yaw + (heading - carHeading + 180.0) % 360.0 - 180.0 end
        carHeading = heading
    else
        eye = GetEntityCoords(ped) + vector3(0.0, 0.0, C.height)
        carHeading = nil
        if IsPedOnFoot(ped) and not IsPedRagdoll(ped) and not IsPedFalling(ped) then SetEntityHeading(ped, yaw % 360.0) end
    end
    if selfie then return placeSelfie(ped, eye, vehicle ~= 0) end
    local ahead = direction(pitch, yaw)
    local reach = vehicle ~= 0 and 0.1 or free(ped, eye, ahead, C.reach)
    local pos = eye + ahead * reach
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, pitch, 0.0, yaw, 2)
    SetCamFov(cam, fov)
end

local function start()
    if cam or not C.enabled or GetRenderingCam() ~= -1 then return end -- a drone, security camera or shop is on the screen
    local ped = PlayerPedId()
    yaw, pitch, fov, carHeading = GetEntityHeading(ped), 0.0, C.fov, nil
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamNearClip(cam, 0.05)
    place(ped)
    RenderScriptCams(true, false, 0, true, true)
    shownAt = GetGameTimer()
    CreateThread(function()
        local mine = cam
        while cam == mine do
            ped = PlayerPedId()
            if GetRenderingCam() ~= mine and GetGameTimer() - shownAt > 500 then return stop() end
            place(ped)
            -- Only on this screen, so the own head, hands and phone are not in the picture. Everybody else still sees the player.
            if not selfie then SetEntityLocallyInvisible(ped) end
            local prop = PhoneProp()
            if prop and DoesEntityExist(prop) then SetEntityLocallyInvisible(prop) end
            Wait(0)
        end
    end)
end

function PhoneLens(on) if on then start() else stop() end end

RegisterNUICallback('camLens', function(data, cb)
    cb({})
    PhoneLens(type(data) == 'table' and data.on == true and exports['rsg-phone']:IsPhoneOpen())
end)

-- x and y: how far the mouse was dragged, as a part of the screen. zoom: steps of the mouse wheel.
RegisterNUICallback('camMove', function(data, cb)
    cb({})
    if not cam or type(data) ~= 'table' then return end
    local x, y, zoom = tonumber(data.x) or 0.0, tonumber(data.y) or 0.0, tonumber(data.zoom) or 0.0
    local speed = C.turnSpeed * fov / C.fov -- finer when zoomed in
    if selfie then
        -- The lens goes around the face first; past the limit the player turns along (not in a vehicle).
        local want = side - x * speed
        side = clamp(want, -C.selfieSide, C.selfieSide)
        if GetVehiclePedIsIn(PlayerPedId(), false) == 0 then yaw = (yaw + want - side) % 360.0 end
        pitch = clamp(pitch - y * speed, -C.selfiePitch, C.selfiePitch)
    else
        yaw = (yaw - x * speed) % 360.0
        pitch = clamp(pitch - y * speed, C.minPitch, C.maxPitch)
    end
    fov = clamp(fov + zoom * C.zoomStep, C.minFov, C.fov)
end)

-- The flip button. Answers which lens is on now.
RegisterNUICallback('camFlip', function(_, cb)
    if cam then
        local ped = PlayerPedId()
        selfie = not selfie
        yaw, pitch, side, fov, lookedAt = GetEntityHeading(ped), 0.0, 0.0, C.fov, 0
        if not selfie then TaskClearLookAt(ped) end
    end
    cb({ selfie = selfie })
end)

AddEventHandler('onResourceStop', function(res) if res == GetCurrentResourceName() then stop() end end)
