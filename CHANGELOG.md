# Changelog

## 2.0

- Everything is twice as good now, not only a third faster: fire rate, reload, clip, ammo, stickybombs, charging, healing, recharging, building and health. The damage stays.
- Everybody has a speed boost from spawn to death.
- One setting for the factor, and one for each value. They are in `cfg/sourcemod/totalmayhem.cfg`, which the first start writes.
- New command `sm_totalmayhem` shows what a player and their weapons really have.
- A weapon keeps its own bonus or malus. Before, some weapons lost it.
- All nine classes have twice their health. The Soldier had 1 too much before.
- Works when it is loaded in the middle of a map, and gives everything back when it is unloaded.
- The compiled plugin is no longer in the repo. Download it from the releases.
- The boosts are in one file, `scripting/include/mayhem_boosts.inc`, which Sudden Death uses too.
- The README says what a very high factor does to rapid weapons and to the number of projectiles.
- A licence: GPLv3.

## 1.0

- The first version: faster weapons, more ammo and more health.
