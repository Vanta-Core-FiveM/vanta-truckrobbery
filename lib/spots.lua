-- Interaction spots: a vanta-target box zone each, or an [E] prompt at the closest one when target is off.
-- canInteract only decides what is shown; the server checks everything again.

Spots = {}

local list = {}
local shown = nil

--- Waits for vanta-target when it is used (call once before adding spots).
function Spots.Ready()
    if not Config.UseTarget then return end
    while GetResourceState('vanta-target') ~= 'started' do Wait(100) end
end

--- opts: { label, icon, distance, canInteract = function() -> bool, action = function() }
function Spots.Add(name, coords, opts)
    list[#list + 1] = { name = name, coords = coords, opts = opts }
    if not Config.UseTarget then return end
    exports['vanta-target']:AddBoxZone(name, coords, 1.0, 1.0, {
        name = name, heading = 0.0, minZ = coords.z - 1.0, maxZ = coords.z + 1.0, debugPoly = false,
    }, {
        options = { {
            icon = opts.icon or 'fas fa-hand',
            label = opts.label,
            action = function() opts.action() end,
            canInteract = function() return not Util.Busy() and (not opts.canInteract or opts.canInteract()) end,
        } },
        distance = opts.distance or 1.5,
    })
end

function Spots.RemoveAll()
    if Config.UseTarget then
        for _, s in ipairs(list) do exports['vanta-target']:RemoveZone(s.name) end
    end
    list = {}
    if shown then exports['vanta-core']:HideText() shown = nil end
end

-- [E] prompts
CreateThread(function()
    while true do
        local sleep = 500
        local best
        if not Config.UseTarget and LocalPlayer.state.isLoggedIn and not Util.Busy() then
            local pos = GetEntityCoords(PlayerPedId())
            local bestDist
            for _, s in ipairs(list) do
                local d = #(pos - s.coords)
                if d < 6.0 then sleep = 100 end
                if d <= (s.opts.distance or 1.5) and (not bestDist or d < bestDist) and (not s.opts.canInteract or s.opts.canInteract()) then
                    best, bestDist = s, d
                end
            end
        end
        if best then
            sleep = 0
            if shown ~= best then
                shown = best
                exports['vanta-core']:DrawText('[E] ' .. best.opts.label, 'left')
            end
            if IsControlJustPressed(0, 38) then
                exports['vanta-core']:HideText()
                shown = nil
                best.opts.action()
                Wait(500)
            end
        elseif shown then
            shown = nil
            exports['vanta-core']:HideText()
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and shown then exports['vanta-core']:HideText() end
end)
