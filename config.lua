Config = {}

-- vanta-target interactions by default; [E] prompts when target is off (setr UseTarget false) or missing
Config.UseTarget = GetConvar('UseTarget', 'true') ~= 'false' and GetResourceState('vanta-target') ~= 'missing'

Config.PoliceJob = 'police'
Config.PoliceAlertEvent = 'vanta-policejob:server:Alert' -- TriggerEvent(event, source, message, coords) on the server

-- ── Taking the job ─────────────────────────────────────────────────────────
Config.MissionMarker = vector3(960.71, -215.52, 76.26)    -- where the job is taken
Config.DealerCoords = vector4(960.78, -216.25, 75.25, 1.8) -- the dealer standing there
Config.DealerModel = 's_m_y_dealer_01'
Config.ActivePolice = 2                                    -- police on duty needed
Config.ActivationCost = 500                                -- paid from the bank when the job is taken
Config.Currency = '$'
Config.MissionMinutes = 20                                 -- the truck is gone if it isn't robbed by then
Config.Cooldown = 600                                      -- seconds after a job ends before the next one

-- ── The truck ──────────────────────────────────────────────────────────────
Config.VehicleSpawn = {                                    -- picked by the server
    vector4(-1327.48, -86.05, 49.31, 52.0),
    vector4(-2075.89, -233.74, 21.10, 52.0),
    vector4(-972.18, -1530.90, 4.89, 52.0),
    vector4(798.18, -1799.82, 29.33, 52.0),
    vector4(1247.07, -344.66, 69.08, 52.0),
}
Config.TruckModel = 'stockade'
Config.SpawnDistance = 200.0      -- the truck and guards are spawned once the crew is this close
Config.AlertDistance = 55.0       -- the guards stop, get out and fight once the crew is this close (and police are called)
Config.GuardModel = 's_m_m_security_01'
Config.Guards = 3                 -- driver + passengers
Config.GuardWeapon = `WEAPON_MICROSMG`
Config.GuardArmour = 50

-- ── Blowing the doors and taking the money ─────────────────────────────────
Config.Bomb = {
    Item = 'thermite',            -- used up when the charge is placed (false: no item needed)
    Distance = 7.0,               -- how close to the truck to place it
    PlaceTime = 5500,             -- ms
    TimeToBlow = 30,              -- seconds after placing
}
Config.Loot = {
    Distance = 4.5,
    Time = 20000,                 -- ms packing the cash
    Bags = { 1, 3 },              -- marked bills
    Worth = { 250, 450 },         -- each bag's value
    CardChance = 5,               -- % chance of a security_card_01 too
    CardItem = 'security_card_01',
}

-- Police on duty can secure an abandoned truck (ends the job)
Config.SecureDistance = 4.5
