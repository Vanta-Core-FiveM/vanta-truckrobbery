local Translations = {
    success = {
        mission_accepted = 'The location of the truck has been marked on your map',
        doors_open = 'The doors are open, take the money',
        took_bags = 'You took %{bags} bag(s) of cash from the truck',
        secured = 'The truck has been secured',
    },
    error = {
        already_active = 'Someone is already carrying out this job',
        cooldown = 'There is no truck to hit right now, come back later',
        not_enough_police = 'Need at least %{police} police to start this job',
        not_enough_money = 'You need %{cost} in the bank to take this job',
        guards_alive = 'Get rid of the guards before you place the charge',
        moving = 'You can not rob a truck that is moving',
        not_empty = 'The truck must be empty to place the charge',
        missing_item = "You don't have anything to blow the doors with",
        in_use = 'Someone is already packing the cash',
        mission_expired = 'The armored truck got away',
        truck_secured = 'The police secured the armored truck',
        cancelled = 'Cancelled',
    },
    info = {
        accept = 'Take the job (%{cost})',
        sender = 'The Boss',
        mail = 'So you are interested in making some money? Good... get yourself a gun and make it happen. The location is on your map.',
        blip = 'Armored truck',
        guards = 'The guards have spotted you!',
        plant = 'Place the charge on the doors',
        loot = 'Take the money',
        secure = 'Secure the truck',
        placing = 'Placing the charge...',
        packing = 'Packing the cash...',
        detonating = 'The charge goes off in %{time} seconds',
    },
    alert = {
        truck = 'Armored truck under attack',
        bomb = 'Explosive placed on an armored truck',
    },
    progress = {
        cancel_hint = '[X] cancel',
    },
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true,
})
