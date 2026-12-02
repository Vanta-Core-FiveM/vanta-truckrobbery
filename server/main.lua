-- vanta-truckrobbery server. It owns the job: who took it, the global cooldown, the armored truck and its guards
-- (spawned and tracked here), whether the guards are down, the charge on the doors and the cash inside. Clients
-- only ask to take the job, place the charge and take the money; the server checks police on duty, the money,
-- the distance to the real truck, the item, the timing and the truck's state, and pays from config.

Core = exports['vanta-core']:GetCoreObject()
AddEventHandler('Vanta:Server:UpdateObject', function() Core = exports['vanta-core']:GetCoreObject() end)

local mission = nil       -- see TR.Accept
local cooldownUntil = 0   -- no new job before this (ms)
local pending = {}        -- [src] = { kind = 'plant'|'loot', startedAt, duration }
local lastAsk = {}        -- [src] = ms
local token = 0

local TR = {}
TruckRobbery = TR -- for the tests

local function now() return GetGameTimer() end
local function inventory() return exports[Core.Config.Integrations and Core.Config.Integrations.Inventory or 'vanta-inventory'] end

local function notify(src, key, kind, subs)
    if not src or src <= 0 then return end
    Core.Functions.Notify(src, Lang:t(key, subs), kind or 'primary')
end

local function itemBox(src, name, kind)
    local item = Core.Shared.Items[name]
    if item then TriggerClientEvent('vanta-inventory:client:ItemBox', src, item, kind) end
end

local function hasItem(src, name)
    local ok, has = pcall(function() return inventory():HasItem(src, name, 1) end)
    return ok and has == true
end

local function coordsOf(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function distance(a, b)
    if not a or not b then return math.huge end
    return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z))
end

local function isCop(src)
    local P = Core.Functions.GetPlayer(src)
    local job = P and P.PlayerData.job
    return job ~= nil and (job.name == Config.PoliceJob or job.type == 'leo') and job.onduty == true
end

local function rateLimited(src)
    if lastAsk[src] and now() - lastAsk[src] < 1000 then return true end
    lastAsk[src] = now()
    return false
end

local function exists(e) return e ~= nil and e ~= 0 and DoesEntityExist(e) end

function TR.Mission() return mission end -- for the tests
function TR.Cooldown() return cooldownUntil end

--- Where the real truck is (nil before it's spawned or once it's gone)
function TR.TruckCoords()
    if mission and exists(mission.truck) then return GetEntityCoords(mission.truck) end
end

local function alert(src, key)
    local c = TR.TruckCoords()
    if c then TriggerEvent(Config.PoliceAlertEvent, src, Lang:t(key), c) end
end

-- Every client keeps the job's state for its prompts (which action the truck offers)
local function setState(m, state)
    m.state = state
    TriggerClientEvent('vanta-truckrobbery:client:State', -1, state, m.truckNet)
end

-- ── Ending a job ───────────────────────────────────────────────────────────

local function deleteLater(entities, ms)
    SetTimeout(ms, function()
        for _, e in ipairs(entities) do
            if exists(e) then DeleteEntity(e) end
        end
    end)
end

--- Ends the job (robbed, secured by police, expired). The truck and guards are removed a little later.
function TR.End(reason)
    if not mission then return end
    local m = mission
    mission = nil
    token = token + 1
    cooldownUntil = now() + Config.Cooldown * 1000
    for src, p in pairs(pending) do if p then pending[src] = nil end end
    local entities = { m.truck }
    for _, g in ipairs(m.guards) do entities[#entities + 1] = g end
    deleteLater(entities, reason == 'robbed' and 60000 or 5000)
    TriggerClientEvent('vanta-truckrobbery:client:End', -1, reason)
    if reason == 'expired' then notify(m.owner, 'error.mission_expired', 'error') end
    if reason == 'secured' then notify(m.owner, 'error.truck_secured', 'error') end
end

-- ── Taking the job ─────────────────────────────────────────────────────────

local function phoneText(src)
    if GetResourceState('vanta-phone') ~= 'started' then return end
    local P = Core.Functions.GetPlayer(src)
    local phone = P and P.PlayerData.charinfo and P.PlayerData.charinfo.phone
    if phone then pcall(function() exports['vanta-phone']:SendText(Lang:t('info.sender'), phone, Lang:t('info.mail')) end) end
end

function TR.Accept(src)
    local P = Core.Functions.GetPlayer(src)
    if not P or rateLimited(src) then return false end
    if distance(coordsOf(src), Config.MissionMarker) > 3.0 then return false end
    if isCop(src) then return false end
    if mission then notify(src, 'error.already_active', 'error') return false end
    if now() < cooldownUntil then notify(src, 'error.cooldown', 'error') return false end
    if Core.Functions.GetDutyCount(Config.PoliceJob) < Config.ActivePolice then
        notify(src, 'error.not_enough_police', 'error', { police = Config.ActivePolice })
        return false
    end
    if not P.Functions.RemoveMoney('bank', Config.ActivationCost, 'armored-truck') then
        notify(src, 'error.not_enough_money', 'error', { cost = Config.Currency .. Config.ActivationCost })
        return false
    end
    token = token + 1
    local spot = Config.VehicleSpawn[math.random(1, #Config.VehicleSpawn)]
    mission = {
        owner = src, citizenid = P.PlayerData.citizenid, spot = spot, state = 'enroute', token = token,
        expires = now() + Config.MissionMinutes * 60000, guards = {},
    }
    TriggerClientEvent('vanta-truckrobbery:client:Mission', src, vector3(spot.x, spot.y, spot.z))
    notify(src, 'success.mission_accepted', 'success')
    phoneText(src)
    return true
end

-- ── The truck ──────────────────────────────────────────────────────────────

local function spawnTruck()
    local m = mission
    local spot = m.spot
    local truck = Core.Functions.CreateVehicle(m.owner, Config.TruckModel, 'automobile', spot, false)
    if not exists(truck) then return false end
    m.truck = truck
    Entity(truck).state:set('vantaArmoredTruck', true, true)
    local seats = { -1, 0, 1, 2 }
    for i = 1, Config.Guards do
        local ped = CreatePed(26, joaat(Config.GuardModel), spot.x, spot.y, spot.z, spot.w or 0.0, true, true)
        local t = 0
        while not DoesEntityExist(ped) and t < 100 do Wait(10) t = t + 1 end
        if exists(ped) then
            SetPedIntoVehicle(ped, truck, seats[i] or 2)
            GiveWeaponToPed(ped, Config.GuardWeapon, 250, false, true)
            SetPedArmour(ped, Config.GuardArmour)
            m.guards[#m.guards + 1] = ped
        end
    end
    local nets = {}
    for i, g in ipairs(m.guards) do nets[i] = NetworkGetNetworkIdFromEntity(g) end
    m.truckNet = NetworkGetNetworkIdFromEntity(truck)
    m.guardNets = nets
    TriggerClientEvent('vanta-truckrobbery:client:Spawned', -1, m.truckNet, nets)
    setState(m, 'spawned')
    return true
end

--- Are all the guards dead (or gone)?
function TR.GuardsDown()
    if not mission or not mission.truck then return false end
    for _, g in ipairs(mission.guards) do
        if exists(g) and GetEntityHealth(g) > 100 then return false end
    end
    return true
end

--- Is the truck stopped with nobody alive in its seats?
local function truckEmpty()
    local truck = mission.truck
    local v = GetEntityVelocity(truck)
    if v and #(vector3(v.x, v.y, v.z)) > 1.0 then return false, 'error.moving' end
    for seat = -1, 2 do
        local ped = GetPedInVehicleSeat(truck, seat)
        if ped and ped ~= 0 and GetEntityHealth(ped) > 100 then return false, 'error.not_empty' end
    end
    return true
end

--- Runs every couple of seconds: spawns the truck when the crew gets close, makes the guards fight, ends
--- the job when it runs out of time or the truck is gone.
function TR.Tick()
    local m = mission
    if not m then return end
    if now() > m.expires then return TR.End('expired') end
    local ownerPos = Core.Functions.GetPlayer(m.owner) and coordsOf(m.owner)
    if m.state == 'enroute' then
        if not ownerPos then return TR.End('expired') end
        if distance(ownerPos, m.spot) <= Config.SpawnDistance then spawnTruck() end
        return
    end
    if not exists(m.truck) then return TR.End('expired') end
    local truckPos = GetEntityCoords(m.truck)
    if ownerPos then TriggerClientEvent('vanta-truckrobbery:client:TruckPos', m.owner, truckPos) end
    if m.state == 'spawned' then
        for _, id in ipairs(GetPlayers()) do
            id = tonumber(id)
            if not isCop(id) and distance(coordsOf(id), truckPos) <= Config.AlertDistance then
                setState(m, 'alerted')
                alert(id, 'alert.truck')
                TriggerClientEvent('vanta-truckrobbery:client:Angry', -1, m.truckNet, m.guardNets, id)
                notify(id, 'info.guards', 'error')
                break
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(2000)
        TR.Tick()
    end
end)

-- ── Placing the charge ─────────────────────────────────────────────────────

function TR.StartPlant(src)
    local m = mission
    if not m or (m.state ~= 'spawned' and m.state ~= 'alerted') or pending[src] or rateLimited(src) then return nil end
    if isCop(src) or not exists(m.truck) then return nil end
    if distance(coordsOf(src), GetEntityCoords(m.truck)) > Config.Bomb.Distance then return nil end
    if not TR.GuardsDown() then return notify(src, 'error.guards_alive', 'error') end
    local ok, why = truckEmpty()
    if not ok then return notify(src, why, 'error') end
    if Config.Bomb.Item and not hasItem(src, Config.Bomb.Item) then return notify(src, 'error.missing_item', 'error') end
    pending[src] = { kind = 'plant', startedAt = now(), duration = Config.Bomb.PlaceTime, token = m.token }
    return Config.Bomb.PlaceTime
end

local function blow(t)
    local m = mission
    if not m or m.token ~= t or m.state ~= 'armed' or not exists(m.truck) then return end
    setState(m, 'open')
    SetVehicleDoorBroken(m.truck, 2, false)
    SetVehicleDoorBroken(m.truck, 3, false)
    local c = GetEntityCoords(m.truck)
    TriggerClientEvent('vanta-truckrobbery:client:Blow', -1, m.truckNet, c, m.planter)
    notify(m.planter, 'success.doors_open', 'success')
end

function TR.FinishPlant(src)
    local p, m = pending[src], mission
    pending[src] = nil
    if not p or p.kind ~= 'plant' or not m or p.token ~= m.token then return false end
    if now() - p.startedAt < p.duration - 300 then return false end
    if (m.state ~= 'spawned' and m.state ~= 'alerted') or not exists(m.truck) then return false end
    if distance(coordsOf(src), GetEntityCoords(m.truck)) > Config.Bomb.Distance + 1.0 then return false end
    if not TR.GuardsDown() or not truckEmpty() then return false end
    if Config.Bomb.Item then
        local ok, removed = pcall(function() return inventory():RemoveItem(src, Config.Bomb.Item, 1, false, 'vanta-truckrobbery') end)
        if not ok or not removed then return notify(src, 'error.missing_item', 'error') end
        itemBox(src, Config.Bomb.Item, 'remove')
    end
    setState(m, 'armed')
    m.planter = src
    alert(src, 'alert.bomb')
    notify(src, 'info.detonating', 'error', { time = Config.Bomb.TimeToBlow })
    local t = m.token
    SetTimeout(Config.Bomb.TimeToBlow * 1000, function() blow(t) end)
    return true
end

-- ── Taking the money ───────────────────────────────────────────────────────

function TR.StartLoot(src)
    local m = mission
    if not m or m.state ~= 'open' or pending[src] or rateLimited(src) then return nil end
    if isCop(src) or not exists(m.truck) then return nil end
    if m.lootBy and m.lootBy ~= src then return notify(src, 'error.in_use', 'error') end
    if distance(coordsOf(src), GetEntityCoords(m.truck)) > Config.Loot.Distance then return nil end
    m.lootBy = src
    pending[src] = { kind = 'loot', startedAt = now(), duration = Config.Loot.Time, token = m.token }
    return Config.Loot.Time
end

function TR.FinishLoot(src)
    local p, m = pending[src], mission
    pending[src] = nil
    if not p or p.kind ~= 'loot' or not m or p.token ~= m.token then return false end
    m.lootBy = nil
    if now() - p.startedAt < p.duration - 300 then return false end
    if m.state ~= 'open' or not exists(m.truck) then return false end
    if distance(coordsOf(src), GetEntityCoords(m.truck)) > Config.Loot.Distance + 1.0 then return false end
    setState(m, 'looted')
    local bags = math.random(Config.Loot.Bags[1], Config.Loot.Bags[2])
    local inv = inventory()
    for _ = 1, bags do -- marked bills are unique: one bag per slot
        local info = { worth = math.random(Config.Loot.Worth[1], Config.Loot.Worth[2]) }
        pcall(function() inv:AddItem(src, 'markedbills', 1, false, info, 'vanta-truckrobbery') end)
    end
    itemBox(src, 'markedbills', 'add')
    notify(src, 'success.took_bags', 'success', { bags = bags })
    if math.random() * 100 < Config.Loot.CardChance then
        local ok = pcall(function() return inv:AddItem(src, Config.Loot.CardItem, 1, false, nil, 'vanta-truckrobbery') end)
        if ok then itemBox(src, Config.Loot.CardItem, 'add') end
    end
    if GetResourceState('vanta-hud') == 'started' then
        pcall(function() exports['vanta-hud']:GainStress(src, math.random(2, 5)) end)
    end
    TR.End('robbed')
    return true
end

function TR.Cancel(src)
    local p = pending[src]
    pending[src] = nil
    if p and p.kind == 'loot' and mission and mission.lootBy == src then mission.lootBy = nil end
end

-- ── Police ─────────────────────────────────────────────────────────────────

--- An officer on duty at the truck secures it, ending the job.
function TR.Secure(src)
    local m = mission
    if not m or not isCop(src) or not exists(m.truck) or rateLimited(src) then return false end
    if distance(coordsOf(src), GetEntityCoords(m.truck)) > Config.SecureDistance then return false end
    notify(src, 'success.secured', 'success')
    TR.End('secured')
    return true
end

-- ── Events ─────────────────────────────────────────────────────────────────

RegisterNetEvent('vanta-truckrobbery:server:Accept', function() TR.Accept(source) end)
RegisterNetEvent('vanta-truckrobbery:server:Secure', function() TR.Secure(source) end)
RegisterNetEvent('vanta-truckrobbery:server:Cancel', function() TR.Cancel(source) end)

Core.Functions.CreateCallback('vanta-truckrobbery:server:Start', function(source, cb, kind)
    if kind == 'plant' then return cb(TR.StartPlant(source)) end
    if kind == 'loot' then return cb(TR.StartLoot(source)) end
    cb(nil)
end)

RegisterNetEvent('vanta-truckrobbery:server:Finish', function(kind)
    local src = source
    if kind == 'plant' then TR.FinishPlant(src) elseif kind == 'loot' then TR.FinishLoot(src) end
end)

--- What a client needs to show prompts: the job's state and the truck (if spawned)
Core.Functions.CreateCallback('vanta-truckrobbery:server:State', function(source, cb)
    local m = mission
    if not m then return cb(nil) end
    cb({ state = m.state, truck = m.truckNet, guards = m.guardNets, mine = m.owner == source })
end)

AddEventHandler('playerDropped', function()
    local src = source
    TR.Cancel(src)
    lastAsk[src] = nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() or not mission then return end
    if exists(mission.truck) then DeleteEntity(mission.truck) end
    for _, g in ipairs(mission.guards) do if exists(g) then DeleteEntity(g) end end
end)

exports('IsMissionActive', function() return mission ~= nil end)
