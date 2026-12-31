# ForeverCapped

A World of Warcraft addon for the WoW Forever client that shows in the character window whether
you have reached your stat caps.

## Features

A stat in the character window turns green when its cap is reached, and its tooltip says how much
you have, how much you need and how much is missing.

- **Hit**: soft and hard cap for melee (main hand and off-hand when dual wielding), ranged hit cap
  and spell hit cap.
- **Expertise**: the cap where bosses can no longer dodge, and for tanks the one where they can no
  longer parry. The Expertise row is shown even at 0.
- **Defense**: crit immunity for tanks, counting talents that make you harder to crit.
- **Armor**: the 75% damage reduction cap for tanks, with how much armor is missing.
- **Crit**: an estimate of the crit cap on white hits, for melee damage dealers.
- **Avoidance**: uncrushable (miss + dodge + parry + block) for warrior and paladin tanks, also
  with Shield Block or Holy Shield up.
- **Sources**: for melee, the hit, crit and expertise tooltips split the value into gear, talents,
  buffs and the rest (out of combat only).
- **Item tooltips**: hovering an item says if it would take you below a cap you have reached (in
  red, with how much is missing) or get you to one you have not (in green). This covers hit,
  expertise, crit immunity, armor and uncrushable. It compares the stats on the two items, so
  enchants, set bonuses, what strength and agility give, and effects written as text are not
  counted.
- **Raid planning**: when the target is a raid boss, buffs that stop working in raids are not
  counted.

Your role (tank, dps, caster, ranged) is picked from class, stance or form and equipment.

Some target values are assumed from Classic rather than confirmed for Forever. They are all in
[Caps.lua](Caps.lua), with a note on where each one comes from.

## Usage

Open the character window and hover a stat.

- `/fc` shows the current role and target.
- `/fc tank`, `/fc dps`, `/fc caster`, `/fc ranged` set the role (those your class can have);
  `/fc auto` goes back to picking it.
- `/fc raid` or `/fc dungeon` sets the target (default: raid boss).
- `/fc dump` saves the tooltip texts the sources are read from, to report a wording that is
  missed. Type `/reload` afterwards to write them to disk.

`/forevercapped` works the same as `/fc`. Role and target are saved per character.

## Installation

With [ghwow](https://github.com/nobbe/ghwow): `ghwow add nobbe/wow-forevercapped`.

By hand: download the zip from the [releases](../../releases) and unpack the `ForeverCapped` folder
into `World of Warcraft\_forever_\Interface\AddOns\`.
