-- vanta-truckrobbery client: the dealer and his prompt, the truck's blip, the guards' behaviour (for whichever
-- client the game has made their owner), and the prompts at the truck. Every decision is made by the server.

local state = nil        -- the job's state as the server last said ('spawned', 'alerted', 'armed', 'open', ...)
local truckNet = nil
local guardNets = {}
local blip, areaBlip = nil, nil
local dealer = nil

local function truckEntity()
    if not truckNet or not NetworkDoesNetworkIdExist(truckNet) then return nil end
    local veh = NetworkGetEntityFromNetworkId(truckNet)
    return veh ~= 0 and DoesEntityExist(veh) and veh or nil
end

local function isCop()
    local job = Core.Functions.GetPlayerData().job or {}
    return (job.name == Config.PoliceJob or job.type == 'leo') and job.onduty == true
end

local function clearBlips()
    if blip then RemoveBlip(blip) blip = nil end
    if areaBlip then RemoveBlip(areaBlip) areaBlip = nil end
end

-- ── The dealer ─────────────────────────────────────────────────────────────

CreateThread(function()
    while true do
        local near = #(GetEntityCoords(PlayerPedId()) - Config.MissionMarker) < 60.0
        if near and not (dealer and DoesEntityExist(dealer)) then
            local model = Util.LoadModel(Config.DealerModel)
            if model then
                local c = Config.DealerCoords
                dealer = CreatePed(26, model, c.x, c.y, c.z, c.w, false, false)
                SetEntityInvincible(dealer, true)
                FreezeEntityPosition(dealer, true)
                SetBlockingOfNonTemporaryEvents(dealer, true)
                TaskStartScenarioInPlace(dealer, 'WORLD_HUMAN_AA_SMOKE', 0, false)
                SetModelAsNoLongerNeeded(model)
            end
        elseif not near and dealer then
            DeleteEntity(dealer)
            dealer = nil
        end
        Wait(2000)
    end
end)

CreateThread(function()
    Spots.Ready()
    Spots.Add('vtr_dealer', Config.MissionMarker, {
        label = Lang:t('info.accept', { cost = Config.Currency .. Config.ActivationCost }),
        icon = 'fas fa-truck',
        distance = 2.5,
        canInteract = function() return state == nil and not isCop() end,
        action = function() TriggerServerEvent('vanta-truckrobbery:server:Accept') end,
    })
end)

-- ── The job ────────────────────────────────────────────────────────────────

RegisterNetEvent('vanta-truckrobbery:client:Mission', function(coords)
    clearBlips()
    SetNewWaypoint(coords.x, coords.y)
    areaBlip = AddBlipForRadius(coords.x, coords.y, coords.z, 150.0)
    SetBlipColour(areaBlip, 1)
    SetBlipAlpha(areaBlip, 90)
    state = 'enroute'
end)

-- Only the crew that took the job gets these: where the truck really is
RegisterNetEvent('vanta-truckrobbery:client:TruckPos', function(coords)
    if areaBlip then RemoveBlip(areaBlip) areaBlip = nil end
    if not blip then
        blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, 67)
        SetBlipColour(blip, 1)
        SetBlipFlashes(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(Lang:t('info.blip'))
        EndTextCommandSetBlipName(blip)
    else
        SetBlipCoords(blip, coords.x, coords.y, coords.z)
    end
end)

RegisterNetEvent('vanta-truckrobbery:client:State', function(newState, net)
    state = newState
    truckNet = net or truckNet
    if newState == 'open' or newState == 'looted' then
        if blip then RemoveBlip(blip) blip = nil end
    end
end)

RegisterNetEvent('vanta-truckrobbery:client:End', function()
    state, truckNet, guardNets = nil, nil, {}
    clearBlips()
end)

-- ── Guards (run by whichever client owns them) ─────────────────────────────

local function guardEntities()
    local list = {}
    for _, net in ipairs(guardNets) do
        if NetworkDoesNetworkIdExist(net) then
            local ped = NetworkGetEntityFromNetworkId(net)
            if ped ~= 0 and DoesEntityExist(ped) then list[#list + 1] = ped end
        end
    end
    return list
end

local function armGuard(ped)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCombatAbility(ped, 100)
    SetPedCombatMovement(ped, 2)
    SetPedCombatRange(ped, 2)
    SetPedKeepTask(ped, true)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedRelationshipGroupHash(ped, `COP`)
    SetPedAsCop(ped, true)
    SetCanAttackFriendly(ped, false, true)
end

RegisterNetEvent('vanta-truckrobbery:client:Spawned', function(net, nets)
    truckNet, guardNets = net, type(nets) == 'table' and nets or {}
    -- Whoever owns the guards sets them up and starts the drive (tried for a minute while ownership settles)
    CreateThread(function()
        local done = {}
        for _ = 1, 60 do
            local veh = truckEntity()
            for i, ped in ipairs(guardEntities()) do
                if not done[i] and NetworkHasControlOfEntity(ped) then
                    done[i] = true
                    armGuard(ped)
                    if veh and GetPedInVehicleSeat(veh, -1) == ped and state == 'spawned' then
                        TaskVehicleDriveWander(ped, veh, 20.0, 443)
                    end
                end
            end
            if #guardNets > 0 and #done == #guardNets then return end
            Wait(1000)
        end
    end)
end)

-- The crew got close: the guards stop, get out and fight
RegisterNetEvent('vanta-truckrobbery:client:Angry', function(net, nets, targetId)
    truckNet, guardNets = net, type(nets) == 'table' and nets or guardNets
    local veh = truckEntity()
    local target = GetPlayerFromServerId(targetId)
    local targetPed = target ~= -1 and GetPlayerPed(target) or 0
    if veh and NetworkHasControlOfEntity(veh) then SetVehicleForwardSpeed(veh, 0.0) end
    for _, ped in ipairs(guardEntities()) do
        if NetworkHasControlOfEntity(ped) then
            armGuard(ped)
            ClearPedTasks(ped)
            if veh then TaskLeaveVehicle(ped, veh, 256) end
            if targetPed ~= 0 then TaskCombatPed(ped, targetPed, 0, 16) end
        end
    end
    if targetId == GetPlayerServerId(PlayerId()) then
        PlaySoundFrontend(-1, 'Mission_Pass_Notify', 'DLC_HEISTS_GENERAL_FRONTEND_SOUNDS', false)
    end
end)

-- The charge went off: the doors are already broken by the server; the one who placed it makes the bang
RegisterNetEvent('vanta-truckrobbery:client:Blow', function(_, coords, planter)
    if planter ~= GetPlayerServerId(PlayerId()) then return end
    AddExplosion(coords.x, coords.y, coords.z, 9, 2.0, true, false, 2.0) -- EXPLOSION_TANKER
end)

-- ── At the truck ───────────────────────────────────────────────────────────

local function timed(kind, label, anim, prop)
    if Util.Busy() then return end
    local duration = Core.Functions.TriggerCallback('vanta-truckrobbery:server:Start', kind)
    if not duration then return end
    Util.Progress({ label = label, duration = duration, disableMovement = true, anim = anim, prop = prop }, function()
        TriggerServerEvent('vanta-truckrobbery:server:Finish', kind)
        if kind == 'loot' then SetPedComponentVariation(PlayerPedId(), 5, 45, 0, 2) end -- the bag
    end, function()
        TriggerServerEvent('vanta-truckrobbery:server:Cancel')
        Util.Notify(Lang:t('error.cancelled'), 'error')
    end)
end

local ACTIONS = {
    plant = function()
        timed('plant', Lang:t('info.placing'), { dict = 'anim@heists@ornate_bank@thermal_charge_heels', clip = 'thermal_charge', flags = 1 },
            { model = 'prop_c4_final_green', bone = 60309, coords = vec3(0.06, 0.0, 0.06), rotation = vec3(90.0, 0.0, 0.0) })
    end,
    loot = function()
        timed('loot', Lang:t('info.packing'), { dict = 'anim@heists@ornate_bank@grab_cash_heels', clip = 'grab', flags = 1 },
            { model = 'prop_cs_heist_bag_02', bone = 57005, coords = vec3(0.0, 0.0, -0.16), rotation = vec3(250.0, -30.0, 0.0) })
    end,
    secure = function() TriggerServerEvent('vanta-truckrobbery:server:Secure') end,
}

--- Which action this player has at the truck right now (the server checks it again)
local function actionHere()
    if isCop() then return state ~= nil and state ~= 'enroute' and 'secure' or nil end
    if state == 'spawned' or state == 'alerted' then return 'plant' end
    if state == 'open' then return 'loot' end
end

local LABELS = { plant = 'info.plant', loot = 'info.loot', secure = 'info.secure' }

CreateThread(function()
    Spots.Ready()
    if Config.UseTarget then
        exports['vanta-target']:AddTargetModel({ Config.TruckModel }, {
            options = {
                { icon = 'fas fa-bomb', label = Lang:t('info.plant'), action = ACTIONS.plant,
                    canInteract = function(entity) return entity == truckEntity() and actionHere() == 'plant' and not Util.Busy() end },
                { icon = 'fas fa-sack-dollar', label = Lang:t('info.loot'), action = ACTIONS.loot,
                    canInteract = function(entity) return entity == truckEntity() and actionHere() == 'loot' and not Util.Busy() end },
                { icon = 'fas fa-shield-halved', label = Lang:t('info.secure'), action = ACTIONS.secure,
                    canInteract = function(entity) return entity == truckEntity() and actionHere() == 'secure' end },
            },
            distance = 4.0,
        })
        return
    end
    -- [E] prompt at the truck
    local shown = nil
    while true do
        local sleep = 1000
        local veh = state and truckEntity()
        local action = veh and actionHere()
        local close = action and not Util.Busy() and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(veh)) <= 4.5
        if close then
            sleep = 0
            if shown ~= action then
                shown = action
                exports['vanta-core']:DrawText('[E] ' .. Lang:t(LABELS[action]), 'left')
            end
            if IsControlJustPressed(0, 38) then
                exports['vanta-core']:HideText()
                shown = nil
                ACTIONS[action]()
                Wait(500)
            end
        elseif shown then
            shown = nil
            exports['vanta-core']:HideText()
        end
        Wait(sleep)
    end
end)

-- After a restart or relog, pick up a job in progress
local function refresh()
    Core.Functions.TriggerCallback('vanta-truckrobbery:server:State', function(data)
        if not data then return end
        state, truckNet, guardNets = data.state, data.truck, data.guards or {}
    end)
end
RegisterNetEvent('Vanta:Client:OnPlayerLoaded', refresh)
AddEventHandler('onResourceStart', function(name)
    if name == GetCurrentResourceName() and LocalPlayer.state.isLoggedIn then refresh() end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    clearBlips()
    Spots.RemoveAll()
    if dealer then DeleteEntity(dealer) end
    if Config.UseTarget then exports['vanta-target']:RemoveTargetModel({ Config.TruckModel }, { Lang:t('info.plant'), Lang:t('info.loot'), Lang:t('info.secure') }) end
end)
