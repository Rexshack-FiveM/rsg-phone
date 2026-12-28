-- The lens of the phone: while the Camera app is open the player looks through the phone instead of from behind their back.
-- The lens stays at the player's own eyes, so it cannot be used to look around corners.
local C = Config.Lens
local cam, yaw, pitch, fov, carHeading, shownAt

local function clamp(v, low, high) return math.max(low, math.min(high, v)) end

local function stop()
    if not cam then return end
    local old = cam
    cam = nil
    -- When another script has put its own camera on the screen, that one stays.
    local rendering = GetRenderingCam()
    if rendering == old or rendering == -1 then
        RenderScriptCams(false, false, 0, true, true)
        SetGameplayCamRelativeHeading(0.0)
    end
    DestroyCam(old, false)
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
    local p, r = math.rad(pitch), math.rad(yaw)
    local ahead = vector3(-math.sin(r) * math.cos(p), math.cos(r) * math.cos(p), math.sin(p))
    local reach = vehicle ~= 0 and 0.1 or C.reach
    local to = eye + ahead * (reach + 0.15)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(eye.x, eye.y, eye.z, to.x, to.y, to.z, 19, ped, 4) -- walls, vehicles, objects
    local _, hit, at = GetShapeTestResult(ray)
    if vehicle == 0 and (hit == 1 or hit == true) then reach = clamp(#(at - eye) - 0.15, 0.0, reach) end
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
            SetEntityLocallyInvisible(ped)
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
    yaw = (yaw - x * speed) % 360.0
    pitch = clamp(pitch - y * speed, C.minPitch, C.maxPitch)
    fov = clamp(fov + zoom * C.zoomStep, C.minFov, C.fov)
end)

AddEventHandler('onResourceStop', function(res) if res == GetCurrentResourceName() then stop() end end)
