<p align="center"><a href="https://titan.tf"><img src=".github/banner.webp" alt="Total Mayhem: a RED team runs out of the explosions on Badwater Basin" width="100%" /></a></p>

# Total Mayhem

Everything in Team Fortress 2 twice as fast, twice as much and twice as healthy, with the same damage. A plugin from [titan.tf](https://titan.tf).

- **Weapons**: twice the fire rate and melee swings, twice the reload speed, twice the clip and twice the ammo.
- **Classes**: twice the health, and a speed boost that stays on from spawn to death.
- **Everything around it**: stickybombs, ÜberCharge, healing, sniper charge, thrown items, food, shields, banners, cloak, sentry guns, metal and building, twice as well too.
- **Damage stays as it is.** Fights are faster, not one-hit kills.

It works for all nine classes and every weapon, for bots as well, and with items that players own. One setting changes the factor from 2 to something else, and each value can have its own.

Players download nothing.

## Install

You need a TF2 dedicated server with [SourceMod](https://www.sourcemod.net/) 1.12 or newer and [TF2 Attributes](https://github.com/FlaminSarge/tf2attributes/releases) 1.7.5 or newer.

1. Install TF2 Attributes: its `.smx` goes into `addons/sourcemod/plugins/`, its `tf2.attributes.txt` into `addons/sourcemod/gamedata/`.
2. Download `totalmayhem.smx` from the [latest release](../../releases/latest) into `addons/sourcemod/plugins/`.
3. Restart the server or type `sm plugins load totalmayhem` in its console.

To update, replace the `.smx`. Your settings stay. It can be loaded and unloaded in the middle of a map: unloading gives everybody the normal values back.

## What changes

For a factor of 2. A weapon's own bonus or malus still counts: the Scottish Resistance still holds more stickybombs than the stock launcher and still arms them later.

| What | Now |
| --- | --- |
| Fire rate, melee swings, airblast, drawing a bow | 2 times as fast |
| Reload | 2 times as fast |
| Clip | 2 times as large: 8 rockets, 12 scattergun shells, 8 grenades |
| Ammo carried | 2 times as much: 40 rockets, 64 scattergun shells, 400 minigun bullets |
| Jars, balls and cleavers carried | 2 times as many |
| Stickybombs on the ground | 16, and 28 with the Scottish Resistance |
| Stickybombs arming, launchers charging | 2 times as fast |
| Rockets, flares, syringes, bolts | fly 2 times as fast. Not for Demoman and Sniper |
| ÜberCharge and healing | 2 times as fast |
| Sniper rifle charge | 2 times as fast |
| Thrown items, food, drinks, shields, banners | ready 2 times as fast |
| Cloak, minigun spin-up | 2 times as fast |
| Engineer | 400 metal, builds 2 times as fast, buildings with 2 times the health, sentry guns fire 2 times as fast |
| Health | Scout 250, Soldier 400, Pyro 350, Demoman 350, Heavy 600, Engineer 250, Medic 300, Sniper 250, Spy 250 |
| Speed | 50 units per second more, plus the speed boost of the Disciplinary Action |

## Command

| Command | What it does |
| --- | --- |
| `sm_totalmayhem [player]` | For admins with the generic flag (`b`). Shows the health, speed, clip, ammo and weapon values a player really has now. In chat: `!totalmayhem`. |

## Settings

The first start writes these to `cfg/sourcemod/totalmayhem.cfg`. That file runs each time the plugin loads. A change counts at once, for everybody alive.

| Setting | Default | What it does |
| --- | --- | --- |
| `sm_totalmayhem_factor` | `2.0` | How many times better everything below is. 1: as in the game. |
| `sm_totalmayhem_health` | `-1` | Health of the classes. Or nine numbers: the health of Scout, Soldier, Pyro, Demoman, Heavy, Engineer, Medic, Sniper and Spy. |
| `sm_totalmayhem_speed_boost` | `1` | 1: everybody has a speed boost for as long as they live. |
| `sm_totalmayhem_move_speed` | `50` | How much faster everybody walks without the speed boost, in units per second. 0: as in the game. |
| `sm_totalmayhem_ammo_regen` | `1` | Part of their ammo that players get back every 5 seconds. 0: none, 1: all of it. |
| `sm_totalmayhem_see_health` | `1` | 1: everybody sees the health of enemies. |
| `sm_totalmayhem_fire_rate` | `-1` | Fire rate of weapons, swings and airblasts. |
| `sm_totalmayhem_reload` | `-1` | Reload speed. |
| `sm_totalmayhem_clip` | `-1` | Shots in a full clip. |
| `sm_totalmayhem_ammo` | `-1` | Ammo, jars, balls and food a player carries. |
| `sm_totalmayhem_metal` | `-1` | Metal an Engineer carries. |
| `sm_totalmayhem_stickies` | `-1` | Stickybombs on the ground at once. |
| `sm_totalmayhem_sticky_speed` | `-1` | How fast stickybombs arm and their launcher charges. |
| `sm_totalmayhem_projectile_speed` | `-1` | Speed of rockets, flares, syringes and bolts. |
| `sm_totalmayhem_uber` | `-1` | How fast an ÜberCharge builds. |
| `sm_totalmayhem_heal` | `-1` | How fast a Medi Gun heals. |
| `sm_totalmayhem_sniper_charge` | `-1` | How fast a sniper rifle charges. |
| `sm_totalmayhem_recharge` | `-1` | How fast thrown items, food, drinks, shields and banners are ready again. |
| `sm_totalmayhem_cloak` | `-1` | How fast a Spy's cloak comes back. |
| `sm_totalmayhem_spinup` | `-1` | How fast a minigun spins up. |
| `sm_totalmayhem_sentry_fire_rate` | `-1` | Fire rate of sentry guns. |
| `sm_totalmayhem_build` | `-1` | How fast buildings are built. |
| `sm_totalmayhem_building_health` | `-1` | Health of buildings. |

Where the default is `-1`: -1 is the factor, 1 (or 0) is as in the game, and any other number is that many times.

## Good to know

- **Top speed.** The game lets nobody run faster than 520 units per second. Only a Scout gets there.
- **Grenades and arrows** keep their speed. Faster grenades would fly over everybody, and arrows are at the game's own limit.
- **The speed boost never runs out.** When something takes it away, the player has it again a moment later.
- **Rapid weapons.** The game fires a weapon at most once per server tick, about 66 times a second. A minigun goes from 10 to 20 shots a second with the factor 2 and can gain nothing more above about 6.
- **Number of projectiles.** Every rocket, grenade and stickybomb takes one of the 2048 places the game has for everything on a map, and the server stops when they run out. With the factor 2 a server full of Demomen stays below that. Before you go much higher, set `sm_totalmayhem_stickies` to a number of its own.
- **Cheaters.** Some anti-cheats count shots per second. Give them room for twice the fire rate.

## Build it yourself

Compile `scripting/totalmayhem.sp` with `spcomp` from SourceMod 1.12. Every push to `master` is built by GitHub Actions, then loaded and checked on a real TF2 server with every class ([`tools/live-test.sh`](tools/live-test.sh)). When that passes, it is published as a release.

The boosts themselves are in `scripting/include/mayhem_boosts.inc`. [Sudden Death](https://github.com/titantf/Sudden-Death) uses the same file.

## Credits

- **Total Mayhem** by myst for [titan.tf](https://titan.tf).
- [TF2 Attributes](https://github.com/FlaminSarge/tf2attributes) by FlaminSarge and its contributors, which the plugin needs. Its include file is in this repo so that it builds.
- Team Fortress 2 belongs to Valve. The banner is made from the game's own models and the map Badwater Basin. None of its files are in this repo.
- Everybody who helped is in [CONTRIBUTORS.md](CONTRIBUTORS.md).

## Licence

GPLv3, see [LICENSE](LICENSE). Changes are in the [changelog](CHANGELOG.md).
