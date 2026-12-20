-- Linked apps: Vehicles, Dealership, Reputation, Economy and Casino. Read-only: they show what the other resources hold.
local api = PhoneAPI
local ctx, fail = api.ctx, api.fail

local function up(name) return GetResourceState(name) == 'started' end

function api.linked()
    return { vehicles = up('rsg-dealership'), dealership = up('rsg-dealership'), reputation = up('rsg-reputation'), economy = up('rsg-economy'), casino = up('rsg-casino'), camera = up('rsg-screenshot') }
end

-- Calls another resource without letting its error break the phone.
local function ask(resource, fn, ...)
    if not up(resource) then return nil end
    local args = { ... }
    local ok, res = pcall(function() return exports[resource][fn](exports[resource], table.unpack(args)) end)
    return ok and res or nil
end

Callback.register('vehicles', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local list = ask('rsg-dealership', 'GetCars', p.citizenid)
    if not list then return fail('err_unavailable') end
    return { ok = true, list = list }
end)

Callback.register('dealership', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local list = ask('rsg-dealership', 'GetCatalogue')
    if not list then return fail('err_unavailable') end
    table.sort(list, function(a, b) return a.price < b.price end)
    return { ok = true, list = list }
end)

Callback.register('reputation', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local all = ask('rsg-reputation', 'GetAll', src)
    if not all then return fail('err_unavailable') end
    local tracks, perks = {}, {}
    for _, id in ipairs(Config.Linked.tracks) do
        local t = all[id]
        if t then tracks[#tracks + 1] = { id = id, points = t.points, level = t.level } end
    end
    for _, name in ipairs(Config.Linked.perks) do
        if ask('rsg-reputation', 'HasPerk', src, name) == true then perks[#perks + 1] = name end
    end
    return { ok = true, tracks = tracks, perks = perks }
end)

Callback.register('economy', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local s = ask('rsg-economy', 'GetSettings')
    if not s then return fail('err_unavailable') end
    return { ok = true, sales = s.tax_sales, income = s.tax_income, transfer = s.fee_transfer, withdraw = s.fee_withdraw, multiplier = s.multiplier, treasury = s.treasury }
end)

Callback.register('casino', function(src)
    local p, err = ctx(src)
    if not p then return fail(err) end
    local info, tables = ask('rsg-casino', 'GetChipInfo'), ask('rsg-casino', 'GetTables')
    if not info or not tables then return fail('err_unavailable') end
    local ok, count = pcall(function() return exports['rsg-inventory']:GetItemCount(src, info.item) end)
    count = ok and (count or 0) or 0
    return { ok = true, chips = count, value = info.value, worth = count * info.value, tables = tables }
end)
