# dps_poledance

Pole and lap dancing for FiveM, with tipping. Runs on FiveM for GTAV Enhanced and on the old game.

**Status:** Starts clean. In-game setup not yet tested in game.

## Credit

Based on the pole dance script by **Bostra** (MIT licence, copyright 2023 Bostra). The licence file is kept as Bostra wrote it.

## Features

- Target a pole to dance, target a dancer to tip
- 3 pole dances
- 6 lap dances
- One dancer per pole, so a claimed pole is locked until the dancer stops
- Tipping with a make-it-rain animation, paid in cash from the inventory
- Job lock per pole
- Admin tools to create poles and line the dancer up in game
- In-game setup: staff place NPC dancers with a live preview, saved in the database

## Dependencies

- ox_lib, or a resource that provides it (dps_lib does)
- ox_target, or a resource that provides it (dps_target does)
- ox_inventory, for tipping
- oxmysql, for the placed dancers
- OneSync on the server (players must see each other for tipping to work)

## Installation

1. Put the `dps_poledance` folder into your resources.
2. Start `oxmysql`, `ox_lib`, `ox_target` and `ox_inventory` (or the resources that provide them) **before** `dps_poledance`.
3. Start the resource and add poles (see below).

The table `dps_poledance_dancers` is created on start. The same statement is in `sql/dps_poledance.sql`.

The pole prop is `prop_strip_pole_01`. Add that model to your housing furniture list if you want players to place poles at home.

## Usage

### Dancing (players)

- Target a pole and choose **Pole Dance**. Pick a pole dance (#1-3) or a lap dance (#1-6).
- To stop, target the pole again and choose **Cancel Dance**. Stopping a pole dance frees the pole.
- While someone is dancing on a pole, its **Pole Dance** option is hidden for everyone else.

There is no key to stop a dance. The stop is in the menu only.

### Tipping (patrons)

- Target a dancer, or a pole with a dancer on it, and choose **Leave Tip** / **Tip Dancer**.
- Enter an amount. Limits and cooldown are set in `config/config.lua` under `Tips`.
- For a player dancer, the tip is taken from your cash and given to them. If they cannot carry the cash, the tip is refused.

### In-game setup

Staff only. You need the `group.admin` ACE group. The server checks this on every save, change and remove.

**Place a dancer**

1. On a pole: target the pole and choose **Place dancer here**. Anywhere else: aim at the spot and run `/dancersetup`.
2. Pick the dancer model. **Other model name** lets you type one.
3. Pick what they do: pole dance 1 to 3, dance in place, lap dance, private dance or stand idle. Pole dances only show when you started from a pole.
4. A preview dancer appears and follows your aim. From a pole it stays on the pole, and your aim only moves it a short way around the pole.
5. Line it up, then left click to save.

**Controls while placing**

- **Scroll**: turn, 5 degrees a step
- **Left Shift + scroll**: raise or lower, 0.02 m a step
- **Left Ctrl + scroll**: slide forward or back, 0.05 m a step
- **Left click**: save
- **Right click**: cancel

Placing also stops if you die or go more than 13 m away.

**Edit a dancer**

Target a placed dancer and choose **Edit dancer**. The same menu opens right after a save.

- **Fine tune**: type an exact X, Y and Z offset and a heading.
- **Move**: place the dancer again with the preview.
- **Change model** and **Change style**.
- **Remove**: deletes the dancer for everyone.

You must stand within 15 m of the dancer to save, change or remove it.

**Where it is saved**

Placed dancers are saved in the database table `dps_poledance_dancers`. They come back after a restart. Each player only spawns the dancers near them.

**Tipping placed dancers**

Target a placed dancer and choose **Tip dancer**. The same limits and cooldown apply. The cash is taken from the patron and is not paid to anyone.

### Admin commands

All commands need the `group.admin` ACE group.

**`/dancersetup`** places a dancer where you aim. See **In-game setup** above.

**`/newpole`** creates a pole where you aim.

1. Run `/newpole` and aim at the spot.
2. Press **E** to place it, or **DEL** to cancel.
3. The pole line is copied to your clipboard. Paste it into `Poles` in `config/config.lua`.

**`/newdancer`** is the old way. It lines up the offset players dance at on a config pole, and you paste the result into the config. Use **In-game setup** to place NPC dancers.

1. Aim at a pole within 5 m and run `/newdancer`. A preview dancer appears on Pole Dance #3.
2. Controls while the dancer menu has focus:
   - **W / A / S / D**: move the dancer
   - **R / Z**: raise / lower
   - **Q / E**: rotate
   - **G**: cycle the dance (#1-3)
   - **ENTER**: save
   - **BACKSPACE**: cancel
   - **H**: toggle free control (you can move and act; the menu is ignored until you press H again)
3. On save, the `dancer = ..., dancerDance = ...` line is copied to your clipboard. Paste it into that pole's entry in `config/config.lua`.

## Config

See `config/config.lua`.

- `Debug`: show the pole target zones.
- `UseModels`: also target the pole prop model directly.
- `Tips`: `min` / `max` amount, `cooldown` in seconds, `distance` for the target option, `range` for the server distance check.
- `Poles`: one entry per pole. Each entry has `position`, optional `spawn`, optional `job`, and optional `dancer` / `dancerDance`.
- `MaxDancers`: the most dancers that can be placed (default 40).
- `DancerDistance`: how close a player must be for a placed dancer to spawn (default 60 m).
- `PoleRadius`: how far your aim can move a dancer away from its pole while placing (default 1.5 m).
- `DancerModels`: the models in the setup menu. Each entry has `label` and `model`.
- `Styles`: what a dancer can do. Each entry has `order`, `label`, `dict`, `anim`, `flag`, and `pole = true` when it needs a pole.

The shipped poles are one spawned pole near Bahama Mamas and two of the three poles in the Gabz Vanilla Unicorn. The third Unicorn pole is left for an NPC dancer.

## Known issues

- Spawned props duplicate target options.
- A pole's claim is keyed by its position. Two poles at the exact same coordinates share one claim.
- The two Unicorn poles are placed from the Gabz pole coordinates and still need lining up with `/newdancer`.
