-- Tests for vanta-truckrobbery's server, run with stock Lua 5.4 against fake natives and a fake Vanta Core.
-- Usage (from the repo root): lua tools/test_server.lua
local failures, passes = 0, 0
local realPrint = print
local function check(name, cond, detail)
    if cond then passes = passes + 1 else
        failures = failures + 1
        realPrint('FAIL ' .. name .. (detail ~= nil and (': ' .. tostring(detail)) or ''))
    end
end
print = function() end

local function loadFile(path)
    local f = assert(io.open(path, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    assert(load(src, '@' .. path, 't', _G))()
end

-- ── natives ──
local V = {}
V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, V) end
V.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
vec3 = vector3
function joaat(s) local h = 0 for i = 1, #s do h = (h * 31 + s:lower():byte(i)) % 4294967296 end return h end
local now = 100000
function GetGameTimer() return now end
function CreateThread() end
function Wait() end
local timers = {}
function SetTimeout(ms, fn) timers[#timers + 1] = { at = now + ms, fn = fn } end
local function advance(ms)
    now = now + ms
    local due = {}
    for i = #timers, 1, -1 do if timers[i].at <= now then due[#due + 1] = table.remove(timers, i) end end
    for i = #due, 1, -1 do due[i].fn() end
end
function GetConvar(_, d) return d end
local rolls = {}
math.random = function(a, b)
    local r = table.remove(rolls, 1)
    if a and b then return r or a end
    return r or 0.5
end

local ents, nextId = {}, 500
local function newEnt(e) nextId = nextId + 1 ents[nextId] = e return nextId end
function DoesEntityExist(e) return ents[e] ~= nil end
function GetEntityCoords(e) return ents[e].coords end
function GetEntityHealth(e) return ents[e].health or 200 end
function GetEntityVelocity(e) return ents[e].velocity or vector3(0, 0, 0) end
function GetPedInVehicleSeat(v, seat) return ents[v].seats[seat] or 0 end
function DeleteEntity(e) ents[e] = nil end
function NetworkGetNetworkIdFromEntity(e) return e end
function CreatePed(_, model, x, y, z) return newEnt({ type = 1, model = model, coords = vector3(x, y, z) }) end
function SetPedIntoVehicle(ped, veh, seat) ents[veh].seats[seat] = ped ents[ped].vehicle = veh end
local armed = {}
function GiveWeaponToPed(ped, weapon) armed[ped] = weapon end
function SetPedArmour() end
local brokenDoors = {}
function SetVehicleDoorBroken(veh, door) brokenDoors[door] = veh end
local states = {}
function Entity(e)
    states[e] = states[e] or {}
    local s = states[e]
    return { state = setmetatable({ set = function(_, k, v) s[k] = v end }, { __index = s }) }
end

local peds, online = {}, {}
function GetPlayers() local l = {} for id in pairs(online) do l[#l + 1] = tostring(id) end return l end
function GetPlayerPed(id) id = tonumber(id) return online[id] and (1000 + id) or 0 end
local playerPos = {}
local realCoords = GetEntityCoords
function GetEntityCoords(e) if e > 1000 then return playerPos[e - 1000] end return realCoords(e) end
local resources = { ['vanta-phone'] = 'started' }
function GetResourceState(name) return resources[name] or 'missing' end

local sent, alerts = {}, {}
function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
function TriggerEvent(name, ...) if name == 'vanta-policejob:server:Alert' then alerts[#alerts + 1] = { ... } end end
local net, handlers = {}, {}
function RegisterNetEvent(name, fn) net[name] = fn end
function AddEventHandler(name, fn) handlers[name] = fn end
local function lastSent(name, target)
    for i = #sent, 1, -1 do if sent[i].name == name and (target == nil or sent[i].target == target) then return sent[i] end end
end

-- ── fake core and inventory ──
local players, callbacks, notes = {}, {}, {}
local items, given = {}, {}
local texts = {}
local inventory = {
    HasItem = function(_, src, name, n) return ((items[src] or {})[name] or 0) >= (n or 1) end,
    RemoveItem = function(_, src, name, n)
        if ((items[src] or {})[name] or 0) < (n or 1) then return false end
        items[src][name] = items[src][name] - (n or 1)
        return true
    end,
    AddItem = function(_, src, name, n, _, info) given[#given + 1] = { src = src, item = name, amount = n, info = info } return true end,
}
local onDuty = 3
local Core = {
    Functions = {}, Commands = {}, Config = { Integrations = { Inventory = 'vanta-inventory' } },
    Shared = { Items = setmetatable({}, { __index = function(_, k) return { name = k } end }) },
}
function Core.Functions.GetPlayer(id) return players[id] end
function Core.Functions.Notify(id, text, kind) notes[#notes + 1] = { id = id, text = text, kind = kind } end
function Core.Functions.CreateCallback(name, fn) callbacks[name] = fn end
function Core.Functions.GetDutyCount(job) return job == 'police' and onDuty or 0 end
function Core.Functions.CreateVehicle(_, model, _, c)
    return newEnt({ type = 2, model = model, coords = vector3(c.x, c.y, c.z), seats = {} })
end
exports = setmetatable({}, {
    __call = function(_, name, fn) _G['export_' .. name] = fn end,
    __index = function(_, name)
        if name == 'vanta-core' then return { GetCoreObject = function() return Core end } end
        if name == 'vanta-inventory' then return inventory end
        if name == 'vanta-phone' then return { SendText = function(_, from, to, text) texts[#texts + 1] = { from = from, to = to, text = text } end } end
    end,
})

local function join(id, pos, job)
    online[id] = true
    playerPos[id] = pos
    local p = { PlayerData = { citizenid = 'C' .. id, money = { bank = 1000 }, charinfo = { phone = '555' .. id }, job = job or { name = 'unemployed', onduty = false } }, Functions = {} }
    function p.Functions.RemoveMoney(account, amount)
        if p.PlayerData.money[account] < amount then return false end
        p.PlayerData.money[account] = p.PlayerData.money[account] - amount
        return true
    end
    players[id] = p
    items[id] = {}
    return p
end
local function lastNote(id) for i = #notes, 1, -1 do if notes[i].id == id then return notes[i] end end end
local function from(src, name, ...) _G.source = src net[name](...) _G.source = nil end
local function start(src, kind)
    local r
    callbacks['vanta-truckrobbery:server:Start'](src, function(v) r = v end, kind)
    return r
end

loadFile('../vanta-core/shared/locale.lua')
loadFile('locales/en.lua')
loadFile('config.lua')
loadFile('server/main.lua')
local TR = TruckRobbery

local A = join(1, Config.MissionMarker)
join(2, vector3(0, 0, 0))
join(3, vector3(0, 0, 0), { name = 'police', onduty = true })

-- ── the old hole: cash without a robbery ──
from(1, 'vanta-truckrobbery:server:Finish', 'loot')
check('a loot finish without a job pays nothing (qb took the client\'s word with AttackTransport:graczZrobilnapad)', #given == 0)
check('nor can loot start without a job', start(1, 'loot') == nil)

-- ── taking the job ──
playerPos[2] = vector3(100, 0, 0)
check('the job can only be taken at the dealer', TR.Accept(2) == false and TR.Mission() == nil)
onDuty = 1
check('not enough police on duty: refused', TR.Accept(1) == false and lastNote(1).text == Lang:t('error.not_enough_police', { police = Config.ActivePolice }))
onDuty = 3
A.PlayerData.money.bank = 100
advance(2000)
check('not enough money in the bank: refused', TR.Accept(1) == false and TR.Mission() == nil)
A.PlayerData.money.bank = 1000
playerPos[3] = Config.MissionMarker
advance(2000)
check('police on duty can\'t take it', TR.Accept(3) == false)
advance(2000)
rolls = { 2 } -- the spawn point
check('the job is taken', TR.Accept(1) == true and TR.Mission() ~= nil)
check('and paid from the bank', A.PlayerData.money.bank == 1000 - Config.ActivationCost)
local spot = Config.VehicleSpawn[2]
check('the server picks where the truck is', TR.Mission().spot == spot and lastSent('vanta-truckrobbery:client:Mission', 1).args[1].x == spot.x)
check('the boss texts the location (vanta-phone)', texts[1] and texts[1].to == '5551')
playerPos[2] = Config.MissionMarker
advance(2000)
check('only one job at a time', TR.Accept(2) == false and lastNote(2).text == Lang:t('error.already_active'))

-- ── the truck ──
TR.Tick()
check('no truck while the crew is far away', TR.Mission().truck == nil)
playerPos[1] = vector3(spot.x + 150, spot.y, spot.z)
TR.Tick()
local m = TR.Mission()
local truck = m.truck
check('the server spawns the truck when the crew gets close', truck ~= nil and ents[truck] and ents[truck].model == Config.TruckModel)
check('with armed guards in its seats', #m.guards == Config.Guards and ents[truck].seats[-1] == m.guards[1] and armed[m.guards[1]] == Config.GuardWeapon)
check('every client learns the truck and guards', lastSent('vanta-truckrobbery:client:Spawned').args[1] == truck)
TR.Tick()
check('the crew gets the truck\'s real position', lastSent('vanta-truckrobbery:client:TruckPos', 1) ~= nil)
check('no alert yet (still 150 m away)', #alerts == 0)
playerPos[1] = vector3(spot.x + 10, spot.y, spot.z)
TR.Tick()
check('the crew gets close: guards fight and the server alerts the police at the truck', m.state == 'alerted' and #alerts == 1 and alerts[1][3] == ents[truck].coords)
check('the guards are told who to fight', lastSent('vanta-truckrobbery:client:Angry').args[3] == 1)

-- ── placing the charge ──
playerPos[1] = vector3(spot.x + 3, spot.y, spot.z)
advance(2000)
check('not while the guards are alive', start(1, 'plant') == nil and lastNote(1).text == Lang:t('error.guards_alive'))
for _, g in ipairs(m.guards) do ents[g].health = 0 end
ents[truck].velocity = vector3(5, 0, 0)
advance(2000)
check('not while the truck moves', start(1, 'plant') == nil and lastNote(1).text == Lang:t('error.moving'))
ents[truck].velocity = vector3(0, 0, 0)
advance(2000)
check('without the item: refused', start(1, 'plant') == nil and lastNote(1).text == Lang:t('error.missing_item'))
items[1][Config.Bomb.Item] = 1
playerPos[2] = vector3(spot.x + 50, spot.y, spot.z)
advance(2000)
check('not from far away', start(2, 'plant') == nil)
advance(2000)
local d = start(1, 'plant')
check('placing takes the server\'s time', d == Config.Bomb.PlaceTime)
advance(1000)
from(1, 'vanta-truckrobbery:server:Finish', 'plant')
check('a placement finished early does nothing', m.state == 'alerted' and items[1][Config.Bomb.Item] == 1)
advance(2000)
start(1, 'plant')
advance(Config.Bomb.PlaceTime)
from(1, 'vanta-truckrobbery:server:Finish', 'plant')
check('the charge is placed and the item used up', m.state == 'armed' and items[1][Config.Bomb.Item] == 0)
check('police are alerted again', #alerts == 2)
advance(2000)
check('the money can\'t be taken before the doors blow', start(1, 'loot') == nil)
advance(Config.Bomb.TimeToBlow * 1000)
check('the doors blow on the server\'s timer', m.state == 'open' and brokenDoors[2] == truck and brokenDoors[3] == truck)
check('the one who placed it gets the explosion', lastSent('vanta-truckrobbery:client:Blow').args[3] == 1)

-- ── taking the money ──
playerPos[2] = vector3(spot.x + 2, spot.y, spot.z)
advance(2000)
check('police can\'t loot', start(3, 'loot') == nil)
d = start(1, 'loot')
check('packing takes the server\'s time', d == Config.Loot.Time)
advance(2000)
check('someone else can\'t pack at the same time', start(2, 'loot') == nil and lastNote(2).text == Lang:t('error.in_use'))
advance(5000)
from(1, 'vanta-truckrobbery:server:Finish', 'loot')
check('leaving early pays nothing', #given == 0 and m.state == 'open')
advance(2000)
start(1, 'loot')
advance(Config.Loot.Time)
playerPos[1] = vector3(spot.x + 30, spot.y, spot.z)
from(1, 'vanta-truckrobbery:server:Finish', 'loot')
check('walking away before the end pays nothing', #given == 0)
playerPos[1] = vector3(spot.x + 2, spot.y, spot.z)
advance(2000)
start(1, 'loot')
advance(Config.Loot.Time)
rolls = { 2, 300, 400, 0.01 } -- 2 bags, worths, the card roll
from(1, 'vanta-truckrobbery:server:Finish', 'loot')
local bags, card = 0, false
for _, g in ipairs(given) do
    if g.item == 'markedbills' then bags = bags + 1 check('each bag is one item worth what the server rolled', g.amount == 1 and g.info.worth >= Config.Loot.Worth[1] and g.info.worth <= Config.Loot.Worth[2]) end
    if g.item == Config.Loot.CardItem then card = true end
end
check('the cash comes from the server config', bags == 2)
check('with the rare security card', card)
check('the job ends and the cooldown starts', TR.Mission() == nil and TR.Cooldown() > now)
local before = #given
advance(2000)
from(1, 'vanta-truckrobbery:server:Finish', 'loot')
check('the truck can only be robbed once', #given == before)
advance(60000)
check('the truck and guards are removed later', ents[truck] == nil and ents[m.guards[1]] == nil)
playerPos[1] = Config.MissionMarker
advance(2000)
check('no new job during the cooldown', TR.Accept(1) == false and lastNote(1).text == Lang:t('error.cooldown'))

-- ── expiry, police, leaving ──
advance(Config.Cooldown * 1000)
check('after the cooldown a new job can start', TR.Accept(1) == true)
_G.source = 1 handlers.playerDropped() _G.source = nil
online[1] = nil
players[1] = nil
TR.Tick()
check('a crew that leaves before the truck spawns ends the job', TR.Mission() == nil)
advance(Config.Cooldown * 1000)
join(1, Config.MissionMarker)
TR.Accept(1)
playerPos[1] = vector3(Config.VehicleSpawn[1].x, Config.VehicleSpawn[1].y, Config.VehicleSpawn[1].z)
TR.Tick()
local truck2 = TR.Mission().truck
playerPos[3] = vector3(Config.VehicleSpawn[1].x + 50, Config.VehicleSpawn[1].y, Config.VehicleSpawn[1].z)
advance(2000)
check('police far from the truck can\'t secure it', TR.Secure(3) == false)
playerPos[3] = vector3(Config.VehicleSpawn[1].x + 2, Config.VehicleSpawn[1].y, Config.VehicleSpawn[1].z)
advance(2000)
check('civilians can\'t secure it', TR.Secure(1) == false)
advance(2000)
check('police at the truck secure it', TR.Secure(3) == true and TR.Mission() == nil)
advance(5000)
check('and it is removed', ents[truck2] == nil)
advance(Config.Cooldown * 1000)
playerPos[1] = Config.MissionMarker
TR.Accept(1)
advance(Config.MissionMinutes * 60000 + 1)
TR.Tick()
check('a job not finished in time expires', TR.Mission() == nil and lastNote(1).text == Lang:t('error.mission_expired'))

-- ── every text key exists ──
for _, file in ipairs({ 'server/main.lua', 'client/main.lua', 'lib/client.lua', 'lib/spots.lua' }) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a')
    f:close()
    for key in src:gmatch("Lang:t%('([%w_%.]+)'") do
        if key:sub(-1) ~= '.' then check('English has ' .. key, Lang:t(key) ~= key) end
    end
    for key in src:gmatch("'(error%.[%w_]+)'") do check('English has ' .. key, Lang:t(key) ~= key) end
    for key in src:gmatch("'(info%.[%w_]+)'") do check('English has ' .. key, Lang:t(key) ~= key) end
end

realPrint(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
