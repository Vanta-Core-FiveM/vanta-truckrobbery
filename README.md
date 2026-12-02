# vanta-truckrobbery

Armored truck robbery for [Vanta Core](https://github.com/Vanta-Core-FiveM/vanta-core). Forked from qb-truckrobbery.

- **The job:** a dealer in Mirror Park sells the location of a cash truck for `$500` (from the bank). The boss
  texts you (vanta-phone) and the area is marked on your map.
- **The truck:** a `stockade` with three armed guards, spawned by the server when the crew gets close. It drives
  around until you get within 55 m; then the guards stop, get out and fight, and the police are alerted.
- **The doors:** once the guards are down and the truck is stopped and empty, place a charge on the back doors
  (uses a `thermite`). It goes off 30 seconds later and the police get a second call.
- **The cash:** pack it for 20 seconds: 1-3 bags of marked bills and a small chance of a `security_card_01`
  (for vanta-bankrobbery).
- **Police** on duty can secure the truck, ending the job. Unfinished jobs expire after 20 minutes; there's a
  10 minute cooldown between jobs.

## Requirements

- [vanta-core](https://github.com/Vanta-Core-FiveM/vanta-core) (OneSync: the truck and guards are server entities)
- [vanta-inventory](https://github.com/Vanta-Core-FiveM/vanta-inventory)
- Optional: [vanta-target](https://github.com/Vanta-Core-FiveM/vanta-target) (the default; `[E]` prompts without
  it), vanta-policejob (alerts), vanta-phone (the boss's text), vanta-hud (stress)

## Installation

Put this folder in your `resources` directory and add, after `vanta-core` and `vanta-inventory`:

```cfg
ensure vanta-truckrobbery
```

It also answers to the `qb-truckrobbery` name. Settings are in `config.lua` (police needed, price, cooldown,
spawn points, guards, the charge's item and timer, the payout).

### For other resources

```lua
exports['vanta-truckrobbery']:IsMissionActive() -- server: true while a job is running
```

The truck carries the replicated state bag `vantaArmoredTruck = true`.

## Security

The server owns the job, the cooldown, the truck and its guards. A client can only ask:

- **Taking the job:** at the dealer, not as police on duty, with enough police on duty and the money in the bank
  (taken by the server), when no job is running and the cooldown is over.
- **The truck** is spawned by the server at a spawn point it picks, when the crew is close; the server watches
  its position, its guards' health and its speed, and sends the police alerts itself with the truck's position.
- **The charge:** only at the real truck (distance checked on the server), with every guard dead or gone, the
  truck stopped and its seats empty, carrying the item (used up by the server); the server times the placement
  and blows the doors on its own timer.
- **The cash:** only after the doors blew, at the truck, one player at a time, after the server's time; paid once
  from `config.lua`, then the job ends.

### Changes from qb-truckrobbery

- **Free cash without a robbery:** `AttackTransport:graczZrobilnapad` paid marked bills to the player who took the
  job as soon as they sent it, with any loot time: no truck, guards, doors or police needed.
- **Anyone could send fake police alerts** anywhere on the map with any text: `AttackTransport:zawiadompsy`
  and `qb-armoredtruckheist:server:callCops` broadcast whatever coordinates and street name a client sent to
  every player.
- The truck, the guards, the "guards dead" check, the explosion and the loot state all lived on the robber's
  client, and an officer "securing" the truck only reset their own client.
- The job's reset timer from one job ended the next one early, since it never checked which job it belonged to.
- `Config.DriverWep` / `Config.NavWep` were misspelt, so the guards spawned unarmed until they were provoked.
- Removed the dependencies on qb-phone (mail) and qb-policealerts; the dealer is now spawned only nearby and
  removed when you leave.

## Testing

```sh
lua tools/test_server.lua
```

Runs the server code against fake natives (94 checks: the old free-cash hole, taking the job (place, police,
money, one at a time, cooldown), the server-spawned truck and guards, alerts, the charge (guards, speed, item,
timing, distance), the doors' timer, looting (timing, distance, one at a time, once only, payout), expiry, police
securing the truck, and every text key).

## Credits

Based on qb-truckrobbery by Kakarot and the QBCore Framework team; their history is kept in this repository's git log.

## License

GPL-3.0, like qb-truckrobbery (see LICENSE).
