# Changelog

## [0.2.7] - 2026-12-30

### Mislead (`SPWI607` / `MISLEAD.SPL`, `cbmagic_mislead`, INI `rework_mislead`)

- The double and the caster's Improved Invisibility last 4 rounds (24 seconds). The double can
  move, but all 15 action bar buttons are disabled, including Bard Song (`op101 p2=251` also
  blocks the song effect).
- With EEex, recasting replaces only the same caster's previous Mislead double. *Project Image*,
  *Simulacrum* and other casters' doubles stay in play.
- A party caster and double pulse red at 35 ft. or on losing sight of each other. Beyond 45 ft.,
  on changing areas or after one full round without line of sight, both the double and Mislead
  invisibility end. Hostile doubles move back at 36 ft. or on losing sight, with no pulse or
  player notification. These rules require EEex.
- `M_CBMMSL.lua` checks area changes from the caster's side, clears inherited singing and marks
  dismissed doubles in `M.broken` to prevent duplicate break notices during deferred removal.
  See the [16 live lab scenarios](docs/evidence/2026-12-30-mislead-lab.md).

## [0.2.6] - 2026-12-04

- **Party Improved Haste (`SPWI613` / `CBHI613A`, `cbmagic_improved_haste_free_action`):**
  - Reworked *Improved Haste* (`SPWI613`, scroll `SCRL7Q.ITM`) into Option B: primary target receives `+2 APR` and `+6` movement rate (`3 rounds + 1 round/level`, casting time `6`), while nearby allies within a `15-ft.` radius receive `CBHI613A` (`+1 APR` and `+6` movement rate), without THAC0, AC, or Save vs. Breath bonuses and with `opcode 206` guarding the primary target from downgrade.
  - Unblocked by Free Action across spells, equipping effects, and ability-header consumables (`POTN45.ITM`, `RING09.ITM`, `SPER12.ITM`), while leaving 3rd-level *Haste* (`SPWI305`) and non-droppable boss immunity rings untouched.
- **Level-9 Spell Immunity (`CBMSIM9` / `CBMSI90`–`CBMSI97`, scroll `CBMSIS9`, INI `new_spell_immunity_l9`):**
  - Added classic single-school *Spell Immunity* as a 9th-level Abjuration wizard spell (`1 round/level`, minimum `18` rounds, removable by *Pierce Shield* and *Spellstrike*) alongside Level-5 *Dispelling Screen* (`SPWI510`), with scroll `CBMSIS9` stocked in high-level arcane stores.
- **Scroll-Unlocked Arcane Innates, Scroll+HLA Unlocks & Wish Rules (`cbmagic_arcane_unlocks`, `M_CBMSCR.lua`, INI `scroll_arcane_innates` & `wish_choices`):**
  - Moved *Minor Sequencer*, *Contingency*, *Spell Sequencer*, *Spell Trigger*, and *Chain Contingency* out of spellbook memorization and Sorcerer picks (`HIDESPL.2DA`) into scroll-unlocked `1/rest` innates (unlocked on Mage scroll learn or Sorcerer quick-slot cast once possessing spell slots of that level; spare scrolls remain usable from quick slots, with a top `Unlock:` description header, one-time combat-log notice, and disabled redundant `Write Magic`).
  - Moved *Time Stop* and *Wish* to require both scroll unlock and the matching High-Level Ability pick (`AP_CBMTHLA`, `AP_CBMWHLA`, locked with notice in HLA selection until the scroll is unlocked) to grant `1/rest` innates.
  - Increased *Wish* choices per cast to `7` by default (`wish_choices`, scaled by Wisdom) and ensured *Magical Rest* (`SPWISH16`) restores other abilities without recharging a spent *Wish* innate.
- **Celestials Phase 1 (`cbmagic_rework_celestials`, `cbmdevac.baf` / `cbmplanc.baf`, INI `rework_celestials`, `celestial_party_cap`, `celestial_ct`, `deva_duration_turns`, `planetar_duration_turns`):**
  - Restored classic winged sprites (`0x7F3B` / `0x7F3C`), unified `2-turn` duration across all Deva and Planetar summons, and enforced a shared `1-celestial` total party cap via `CBMCELASK`.
  - Separated *Devas* into heavy divine rescue/healer bulwarks (`144 HP`, `2 APR`, heavy mace with custom `-3 dBFS` `cbmdevht.wav` impact sound) and *Planetars* into pure offensive executioners (`152 HP`, `3 APR`, `+6` movement, `-6` casting speed, zero healing/restoration spells, and a Greatsword +3 with `15%` Vorpal and `25%` 1-group outside-in dispel strip).

## [0.2.5] - 2026-12-02

- **Ranged & Summoned Weapon Depletion Safety + Quick Weapon Target Retention (`cbmagic_ranged_safety`, `M_CBMRNG.lua` + `CBMRNG.db`, INI `ranged_weapon_safety`):**
  - Prevents ranged attackers from charging into melee when summoned ranged weapons (e.g., *Melf's Minute Meteors*, *Energy Blades*) or quiver stacks run out or expire (`op112` / `op123` / `CheckIfUsedUp`), auto-switching to a backup quiver or usable ranged weapon and otherwise equipping a melee weapon instead of bare fists while halting the active `Attack` order.
  - Preserves the current attack target when switching weapons via a Quick Weapon button.
- **Interrupted Item Windup Personal-Round Refund (`cbmagic_item_aura_refund`, `M_CBMUSE.lua` + `CBMUSE.db`, INI `item_round_cancel_refund`):**
  - Refunds the 6-second personal action aura (`m_castCounter = -1`) when a wand, scroll, potion, or activated item (`UseItem` / `UseItemPoint`) is cancelled or interrupted before projectile delivery, without clearing pre-existing cooldowns.
- **4:3 Isometric Cone Hit & AoE Template Geometry (`cbmagic_cone_aoe`, `M_CBMCON.lua` + `CBMCON.db`, INI `cone_aoe_templates`):**
  - Aligns both `CProjectileArea::AreaEffect` cone/reflex hit checks and `CInfinity::RenderAOE` overlays to true `4:3` isometric ground space anchored on the caster with a `24 px` close-range forward grace area (`docs/evidence/2026-12-02-engine-qol-lab.md`).
- **Spell Audio Leveling, Grease/Web/Entangle Loop Fix & Rest/Travel Coalescing (`cbmagic_sound`, `M_CBMSND.lua`):**
  - Silenced the hardcoded continuous 100%-ambient ground-area loops (`ARE_M01`, `EFF_M31B`, `ARE_M03`, `EFF_M19`, `ARE_P01`) on *Grease*, *Web*, and *Entangle*, and replaced *Grease* (`SPWI101`) and *Web* (`SPWI215`) per-round repeat sounds with normalized one-time deployment cues (`CBMGRFIR`/`CBMGRHIT`, `TRA_47`/`CBMWEBHT`) and transition-only victim slip/snare cues (`CBHGRSL`/`CBMGRSLP`, `CBHWEBS`/`CBMWEBST` via `CBM_GREASED`/`CBM_WEBBED`).
  - Re-leveled 18 severely clipping/overdriven spell and buff-expiry `.wav` files (`Peak <= -6.0 dBFS`, zero sample clipping).
  - Added EEex `CGameEffectPlaySound::ApplyEffect` hook (`M_CBMSND.lua` + `CBMSND.db`) coalescing identical same-tick/adjacent-tick `op174` cues and collapsing simultaneous delayed buff-expiry chimes (including Rest and Worldmap Travel time jumps) into a single clean cue (`docs/evidence/2026-12-02-spell-sounds-lab.md`).

## [0.2.4] - 2026-12-02

- **Protection & Counter System (`cbmagic_dispel`, `M_CBMDIS.lua`, INI `group_dispel_system`):**
  - Unified *Dispel Magic* (`SPWI326`, `SPPR303`), *Remove Magic* (`SPWI302`, `OHBWI302`), Inquisitor *Dispel Magic* (`SPCL231`, fixed `1.5x` caster level and enemy-only projectile `177`), and Yeslick *Dispel Magic* (`SPIN112`, enemy-only projectile `177`) to roll independently once per functional buff/debuff group at `clamp(50 + 5 * (dispelLevel - groupLevel), 10, 90)%` (potion/item baseline level `6`, with EEex).
  - *Arrows of Dispelling* (`AROW07`) priced at `400 gp` and updated via `CBMAROW` to peel one non-debuff active group from the outside in (`Tier 1 -> Tier 2 -> Tier 3`), sparing debuffs and Spell Protections.
  - Added *Lesser Breach* (`SPWI323` / `CBMLBRCH`, scroll `CBMSLBR`, INI `new_lesser_breach`): Level 3 Abjuration wizard spell (`CT 3`, power `3`) removing the highest-level active combat protection group up to 6th level outside-in while leaving 7th+ Mantles and Liches (`L1–4` immune) protected; Level-5 *Breach* (`SPWI513`) now reaches Liches even without SCS (`cbmagic_breach_liches`).
  - Extended *Dispelling Screen* (`SPWI510`, `CBHDSRM`) dissipation linger from `2s` to `3s` against *Breach*, *Lesser Breach*, *Dispel/Remove Magic*, and *Arrows of Dispelling* (while *Pierce Shield* and *Spellstrike* strip it immediately).
  - Verified live in BG2:EE `2.7.3.0` + `EEex v1.3.1` across all 21 Magic-Lab checks (`docs/evidence/2026-12-02-protection-counter-lab.md`).

## [0.2.3] - 2026-12-01

- **Cone AoE Templates & Projectile Standardization (A1, `cbmagic_cone_aoe`):**
  - Added EEex engine hook (`M_CBMCON.lua` + `CBMCON.db`, controlled by INI toggle `cone_aoe_templates`) patching `CInfinity::RenderAOE` and `DrawEllipseArc` for continuous cursor aiming, true `3:4` isometric aspect ratio, smooth `2°` arc steps, and accurate cone sweep display.
  - Standardized *Color Spray* (`SPWI105`, `SCRL70`, `cspray.pro`) to `15-ft.` range / `250` radius / `90°` cone, and *Cone of Cold* (`conecold.pro`) to `18-ft.` / `300` radius / `90°` cone.
- ***Dispelling Screen* 2s Linger (A2):**
  - *Breach* and 45 *Dispel/Remove Magic* spells and items now remove `SPWI510`'s *Dispelling Screen* via `CBHDSRM` after a `2-second` linger (preventing simultaneous same-tick *Dispel/Breach* bypasses within one casting cluster); recasting *Dispelling Screen* cancels the pending delayed removal, while *Pierce Shield* (`SPWI805`) and *Spellstrike* (`SPWI903`) strip it immediately (`0s`).
- ***Spell Shield* & *Breach* Separation + Sequencer Engine Fix (A3, `cbmagic_spell_shield`):**
  - Separated *Breach* (`SPWI513`, `SPWISH26`, `SPWISH38`) cleanly from *Spell Shield* (`sectype = 0`) and aligned *Spell Shield* (`SPWI519`/`SPWI519B`) plus anti-magic attacks (*Secret Word*, *Pierce Magic*, *Ruby Ray of Reversal*, *Khelben's Warding Whip*, *Pierce Shield*, *Spellstrike*) under *We Overwrite*.
  - Added EEex hook (`M_CBMSH.lua` + `CBMSH.db`) so *Spell Shield* synchronously absorbs exactly one `MAGICATTACK` cast (`cbmCastId`), letting the second spell in a *Spell Sequencer* or same-tick pair land cleanly.
- ***Command* & *Greater Command* (A4):**
  - Standardized `opcode 39` (`p2 = 1`) so commanded sleepers do not wake on damage; *Command* (`SPPR102`) runs `1 round` (`6s`), and *Greater Command* (`SPPR512`) uses a fixed 1-ability profile (`CT 1`, range `35`, `2 rounds` / `12s` at all levels).
- ***Invisibility* Family Standardization (A5):**
  - Standardized *Invisibility* (`SPWI206`), *Pixie Dust* (`SPPR516`), *Potion of Invisibility* (`POTN10`), *Ring of Invisibility* (`RING05`), *Ring of Gaxx* ability 0 (`RING39`), and *Ring of Improved Invisibility* (`RING42`) to `1 turn` (`60s`); standardized *Invisibility Sphere* (`SPWI307`) to `CT 2` and `3 rounds` (`18s`); left *Staff of the Magi* (`STAF11`) and `RING28` untouched.
- ***Finger of Death* (A6):**
  - Both *Finger of Death* (`SPWI713` and `SPPR708`) apply `-2` Save vs. Death on the slay effect while keeping `2d8 + 1/level` save damage at `0`.

## [0.2.2] - 2026-11-30

- **Fire/Frost Shield, Salamander & Elemental Insect-Swarm Immunity (`cbmagic_fireshield_insects`):**
  - Hardened *Summon Insects* (`SPPR319a/b`), *Insect Plague* (`SPPR517a/b`), *Creeping Doom* (`SPPR717a/b`), and *Black Dragon Insect Plague* (`SPIN689`, routed through `SPPR717a`) so all Fire and Frost Shields block incoming swarms (`SPLPROT stat 125 >= 1`, `RED_FIRESHIELD`, and `BLUE_FIRESHIELD`) and disperse active swarms mid-duration on the next round tick via `op326 -> CBHFSIN`.
  - Extended coverage beyond *Fireshield (Red/Blue)* and *Aura of Flaming Death* to *Greater Sun* (`SPCL237`), innate/Balor Fire Shields (`SPIN644`, `BALSHLD`, `FINBALOR`, `DW#SKRNG`), BG1/SoD shields (`1TARSS`, `BDSALF01`), wild/summoned/noble Fire & Frost Salamanders (`SALGRFIR`, `SALGRICE`, `HGSALF`, including missing `op232 -> SPWI418D` on `HGSALF`), Elemental Princes (`ELEMIMIX`, `ELEMZAAM`, `ELEMCRYO`, `ELEMHYDR`), Avenger Fire Salamander (`SPCL634` / `PLYSALA`), Druid Elemental transformations (`SPPR731` / `SPPR732`, `DRUFIR`, `FIRERN`, `CDIDRFE`, `CDIDREE`), and SCS prebuff/shapeshift clones (`DWSW418`/`403`, `DWSP730`, `DWWP*`, `DWWI*`, `DW#SHSAL`, `DW#SHNSA`, `DW#SHFIR`, `DW#SHNFI`).
  - Placed injected shield/immunity opcodes before any `op232` (*Cast Spell on Condition*) in `SPIN644`, `BALSHLD`, and `cbmagic_spell_fireshield_insects` so engine self-immunity never suppresses `stat 125`, `RED_FIRESHIELD`, or `op206`.

## [0.2.1] - 2026-11-15

- **INI Toggle Isolation & Configurator Accuracy:**
  - `rework_dispelling_screen = 0` now leaves Spell Immunity's 8 school subspells (`spwi590`–`spwi597`) untouched in vanilla state alongside `spwi510.spl` / `scrl6s.itm`, and strips `"Dispelling Screen"` wording from related spell/scroll descriptions (`Dispel Magic`, `Remove Magic`, `Breach`, `Pierce Shield`, `Spellstrike`).
  - `rework_polymorph_shapechange = 0` now isolates the vanilla polymorph helper items and subspells (`plyjello.*`, `plyjelly.*`, `plyspid.itm`, `polyjell.*`) alongside the main forms.
  - Corrected `docs/ini-schema.json` labels and summaries for `rework_dispelling_screen` (Spell Immunity -> Dispelling Screen, not Breach), `rework_find_familiar` (campaign fixed HP + specialist unlock), and `rework_polymorph_shapechange` (6 creature forms + Natural Form).

## 0.2.0 - 2026-11-15

- **Configuration (`chriz-bg-magic.ini` & Web Configurator):**
  - Added 3-tier INI customization defined canonically in `docs/ini-schema.json`: Tier 1 fixes stay active automatically; Tier 2 `[systems]`, `[new_spells]`, and `[reworks]` toggles default to `1`; Tier 3 `[tuning]` integers tune casting times, Cure reach, Improved Haste duration, Dispelling Screen turns, Pierce Magic bounds/duration, Skull Trap max dice, and Celestial CT/durations.
  - Game-root `chriz-bg-magic.ini` takes precedence over `chriz-bg-magic/chriz-bg-magic.ini` so upgrades preserve player configuration; parser runs in-memory (`COPY -`) and tolerates comments, boolean aliases, unknown keys, and out-of-range values gracefully.
  - Exported validated `iniSchema` in `magic-catalog.json` via `tools/export_site_catalog.py` to drive the interactive configurator on `https://bg.chrizfader.org/magic`.

## 0.1.1 - 2026-11-14

- Improved Haste (`SPWI613`, `SCRL7Q`): duration changed from fixed 1 turn to `3 rounds + 1 round/level` (`90s` up to `138s` at level 20).
- Healing & Cause Wounds: single-target Cure spells (`Cure Light`, IWD `Cure Moderate`, `Cure Medium`, `Cure Serious`, `Cure Critical Wounds`) set to `10-ft.` range and casting time equal to spell level (`1`–`5`), with matching scroll cast range; `Cause Wounds` casting times lowered to `2`–`5` (`Touch` range kept); `Harm` casting time lowered to `6` (`Touch` range kept).
- Chromatic Orb (`SPWI118`, `SCRL83`): removed duplicate vanilla progression block and stale range/save lines, replaced leftover external Fixpack subspell calls with direct `STUN_IMMUNITY` and `HOLD_IMMUNITY` checks, and pointed cure helpers (`CBHCBLD`, `CBHCSTN`, `CBHCHOL`) directly at `SPWI118`.
- `/magic` catalog source (`docs/site-catalog-source.json`): refined spotlight cards and spell summaries from playtest feedback.

## 0.1.0 - 2026-11-13

- Dispel Magic and Remove Magic destroy a summoned Nishruu or Hakeashar on every install. Until
  now that only worked where EE Fixpack had marked the two creatures; the installer marks them
  itself.
- Texts: 23 spells whose rules changed now describe those rules (among them Haste and Slow,
  Mirror Image and Reflected Image, Fireball, Cone of Cold, Sleep, Dispel Magic, Remove Magic,
  Breach, Tenser's Transformation), and eight older texts name who is immune, what wakes a
  sleeper and which spells replace each other.
- Numbers of the reference game removed from the definitions, so every install gets the same
  result: Grease lasts 3 rounds + 1 round a level through areas of its own (on a game without
  EE Fixpack it had pointed at wrong or missing areas), immunities against sleep, hold, slow and
  the like are tested by name, Unholy Blight shows the game's "Cursed" icon, and the form
  weapons' helper no longer shows an icon.
- Texts: a scroll now shows the description of its spell wherever this mod writes that
  description (nine of the game's scrolls had kept the old text). The summoned elementals are
  named by size, the same for every element: Lesser, plain, Greater, Elder.
- The main character as a statue or imprisoned (needs EEex): petrification and imprisonment no longer end the game. He becomes a tough statue or
  vanishes into a prison, the party takes him along when it travels, and only Stone to Flesh, or
  Freedom where he vanished, bring him back. The game ends when nobody else in the party can act.
  Petrified or imprisoned companions leave the party as before, but once cured they rejoin with
  their party AI script. Resting stays possible; dreams wait until he is free. Where the party
  cannot leave and carries no cure (Hell, Spellhold's maze, the Throne of Bhaal and the like), the
  game ends after 30 seconds without combat.
- Polymorph Self: the six forms of SCS with their real values, built from this mod's own files:
  hill giant, ogre mage, spider, mustard jelly, hell hound and rat. The spell's text lists each
  form and what it can do. The hill giant looks like Icewind Dale's verbeeg; BG2 has no hill
  giant art, so the mod brings these files and sounds from Icewind Dale: Enhanced Edition.
- Shapechange: SCS's six forms in the same way: mind flayer, iron golem, giant troll, marilith,
  greater basilisk and invisible stalker, for 6 turns. Only weapons of +3 or better hurt the iron
  golem (SCS's data would have shut out every weapon).

- Strength, Strength of One, Divine Power, Champion's Strength and IWDification's Animal Rage no
  longer lower a higher Strength, and bonuses and penalties from other sources, such as Draw Upon
  Divine Might or an item's +1, count on top of them, whichever came first. A creature in another
  form keeps the Strength of its form. Needs EEex; without it these spells set Strength as before.

- Simulacrum: the copy keeps the special abilities of its class and kit that its own level gives,
  no more uses than the caster had left; abilities from items and quests are lost. It cannot use
  quick-slot items. Needs EEex.

- Lesser Restoration also ends temporary attribute drain, such as Ray of Enfeeblement or a mind
  flayer's hit. Disease, permanent loss and the weakness after Blood Rage stay. Needs EEex.

- Summon Deva, Summon Fallen Deva, Summon Planetar and Summon Dark Planetar call new creatures:
  their numbers, weapons, spell lists and look are in each spell's description. The party can
  have one deva or fallen deva and one planetar or dark planetar at the same time; a second of
  the same kind leaves as soon as it arrives. Enemy casters are not limited, and their celestials
  cast with the game's own celestial scripts. The paladin's two summons call the same creatures.

- The mod now overwrites: every spell, item and effect it changes is written whole, whatever
  stood there. A spell another mod or a player changed no longer stops or skews the install,
  and an install takes seconds. Spells of IWDification are still patched, without any check.
- IWD Emotion: Hopelessness and Symbol: Hopelessness now end their own incapacitation when the
  target takes damage, without curing unrelated stuns or restoring Hope.
- Wizard Fire, Air, Earth and Water Elemental summons, including all Lesser forms, now use a
  three-round control contest with a 15% hostile result. Druid elementals remain uncontested.
- Righteous Wrath of the Faithful, Haste and Improved Haste no longer end or block one another;
  while more than one runs, only one extra attack counts. This needs EEex.
- Bonus types: a condition on a delivered sub-spell stays attached to it, so Righteous Wrath's
  alignment rule and similar ones hold.
- Recitation's description no longer says it adds to Prayer.
- Remove Paralysis and the matching cure clear "Webbed" in EET too; Mimic Web's record entry is
  right there.
- Spell Revisions gets a warning and nothing else; there is no refusing mode any more.
- Selected spells now use Morale, Favor, Luck, Dodge, Deflection and Curse bonus types.
  EEex compares each statistic separately: a type contributes its strongest bonus and
  strongest penalty, while different types and untyped effects combine. Weaker effects
  resume when stronger ones expire. Spell and scroll descriptions identify typed values.
- Typed spells refresh themselves on recast, including their linked payloads. Shared
  external effects are isolated before patching. Optional IWD spells are found by symbol
  and skipped with an informational line when absent.
- The mod brings the helper spells its changes call, so they work on plain BG2:EE and on EET,
  with or without EE Fixpack. Priest Slow Poison (`SPPR212`) cures poison immediately like the
  base game (through `CBHCPSN`) instead of slowing it. Find Familiar keeps each game's own way of
  calling the familiar, pins the Hit Points of the 24 campaign familiar creatures (`12`/`9` in
  BG1/SoD, `24`/`18` in Shadows of Amn, `48` in Throne of Bhaal), clears specialist exclusions on
  both the spell and its scroll (`SCRL6D`), syncs the scroll's text, and names the Hit Points of
  all three campaigns.
- Transformation and Regeneration spells form separate exclusive families: higher spell
  level wins; a new casting replaces an equal-level member. These rules work without EEex.
- Champion's Strength now removes and blocks Draw Upon Divine Might for its duration, while
  Draw Upon Divine Might remains outside the wider Transformation family. Champion's native
  caster concentration behavior is unchanged.
- Command now has its decided one-round, damage-waking sleep with a Save vs. Spell penalty that
  scales from 0 at level 1 to -4 at level 9.
- Chaos now lasts 4/5/6 rounds at caster levels 1/15/20, retaining its distinct automatic and
  saving-throw branches. Sphere of Chaos has equal five-way outcomes, and priest Confusion
  (level 7) becomes the same spell with the wizard spell's field.
- Added a level-6 druid Conjure Air Elemental with the decided 12/16/24-Hit-Dice progression and
  no control contest, plus level-3 druid Icelance: automatic 5d6 cold damage and a separately
  saveable three-round stun. Icelance also reaches shamans and rangers through the existing druid
  spell category; no priest scroll was added.
- With EEex installed, Pierce Magic reduces current Magic Resistance by half, rounded down
  and limited to 10-40 percentage points, for 5 rounds. Its other effects stay unchanged.
  Without EEex at installation, its existing resistance effect is retained.
- Added offline installer and LuaJIT/Lua 5.3 tests, plus the disposable-lab `bonus` group.
  HP type comparisons remain deferred.
- Healing: Cure Light, Moderate (IWD), Medium, Serious and Critical Wounds now use the
  decided dice rolls and casting times; Mass Cure casts in 4. Cause Wounds uses the matching
  rolls and heals undead instead of damaging them while preserving direct and touch-charge
  delivery. Optional IWD Mass Cause Light Wounds also heals undead; Harm casts in 7 and
  heals undead completely. Changed spell and scroll descriptions match the new behavior.
- Spirit Armor: a new casting replaces the old one, so its save bonus and its expiry
  damage no longer stack with themselves.
- Minor Spell Deflection stops only spells up to level 4 (was 7).
- Fireball, Delayed Blast Fireball, Sunfire, Cone of Cold, Flame Strike, Skull Trap, Glyph
  of Warding, Incendiary Cloud and Lightning Bolt: save vs. breath instead of vs. spell,
  without extra penalties.
- Damage wakes creatures put to sleep by Sleep, Color Spray, Stinking Cloud, Command,
  Greater Command and Emotion: Hopelessness (Power Word: Sleep does so already).
- Web: save vs. breath instead of vs. spell (the -2 stays); spiders, amorphous creatures,
  dragons and the very obvious flying and incorporeal creatures are immune.
- Find Familiar, Wish, Minor Sequencer, Contingency, Spell Sequencer, Spell Trigger and
  Chain Contingency: school set to Universal (no specialist mage exclusions on spells or
  scrolls).
- Cloudkill, Death Fog, Stinking Cloud, Web and Incendiary Cloud: school set to Conjuration
  (Diviner exclusion on spells and scrolls).
- Grease: save vs. breath (+2 bonus kept); flying, incorporeal and dragon creatures are
  immune.
- Stinking Cloud: undead, golems, elementals and slimes are immune.
- Power Word: Sleep: school set to Enchantment (Invoker exclusion on spell and scrolls);
  elves and half-elves resist (90% / 30%); undead, dragons and elementals are immune.
- Spook and Horror: undead are immune, and creatures with True Seeing are immune to Spook.
- Mirror Image and Reflected Image no longer stack with each other or themselves.
- Area-of-effect damage from area projectiles bypasses Mirror Image.
- Dispel/Remove Magic checks magically created weapons by the same caster-level roll as
  other effects.
- Magic Resistance adds to existing magic resistance instead of setting it, and refreshes
  itself on recast.
- Strength of One no longer lowers a party member's Strength if already 18/75 or higher.
- Blindness: duration scaled to 1 round per 2 caster levels (2 to 5 rounds).
- Finger of Death (wizard and priest): save vs. death without penalty on the slay effect.
- Disintegrate destroys Mordenkainen's Sword without a save.
- Entangle: save vs. breath (+3 bonus kept); flying, incorporeal, elemental, giant and
  dragon creatures are immune.
- Flame Blade: restricted to druids and rangers, and its blade counts as a +1 magical
  weapon.
- Conjure Fire, Air and Earth Elemental (wizard and priest): 12/16/24 HD probabilities
  scale with caster level.
- Barkskin, Animal Summoning I-III and Conjure Animals: restricted to druids and rangers.
- Faster casting times on Bless, Flame Strike, Heal, Blade Barrier, Bolt of Glory, Magic
  Resistance, Righteous Magic, True Seeing, True Sight, Glyph of Warding, Invisibility
  Purge, Strength and Fire Seeds.
- Arcane kept/decided changes: Invisibility (8 hours), Luck (15 rounds, self-refreshing),
  Clairvoyance (indoor/outdoor backstab immunity for 3-10 rounds), Invisibility Sphere
  (renamed from Invisibility, 10' Radius, casting time 1, 1 turn, ally-only radius 110 via
  `ADD_PROJECTILE`), Confusion (4/5/6 rounds at levels 1/15/20), Universal school for
  Minor Sequencer, Contingency, Spell Sequencer, Spell Trigger and Chain Contingency,
  Teleport Field (range 30 ft., Save vs. Spell at -4), Oracle (dispels illusions up to level
  9 in a 30-ft radius-450 enemy-only area via `ADD_PROJECTILE`), and Sphere of Chaos
  (5-outcome 1-round table with Save vs. Spell at -4).
- Divine kept/decided changes: Bless (casting time 5, 30s + 1 round/level across levels
  1-20), Shillelagh (druid-only), Doom (casting time 1, -2 damage, Save vs. Spell scaling 0
  to -4), Faerie Fire (new level-1 druid spell via `ADD_SPELL`), Aid (hit-point-only bonus
  `1d8 + min(L,10)`, 1 turn/level, self-refreshing, own portrait icon via `STATDESC.2DA`),
  Silence 15' Radius (enemies only), Free Action (usable by druids, 1 turn/level on all
  protections and companions, Stun protection, allows Haste), Neutralize Poison (cures
  poison + 1 turn/level poison immunity, without disease/paralysis cures), Divine Power
  (Holy Power renamed Divine Power, casting time 4, fighter APR for non-fighter clerics),
  Negative Plane Protection (1 turn/level for both clerics and druids), Iron Skins (renamed
  Stoneskin, casting time 1), Mass Regenerate (new level-5 druid spell via `ADD_SPELL`,
  sight-range party-only projectile via `ADD_PROJECTILE`), Regenerate (druid-only, 2 HP/s
  for 1 round/level, self-refreshing), and Greater Restoration (adds cures for Hold, Stun,
  Sleep, Petrification, Polymorph, curses, Blindness, and Deafness).
- SCS-style arcane changes: Chromatic Orb (IWD progression without +6 save bonus, range 50,
  Free Action immunity on level 5 stun), Melf's Minute Meteors (+2 enchantment), Skull Trap
  (12d6 cap across all abilities), Lower Resistance (30% + 1%/level, power 5), Power Word
  Silence/Stun/Blind/Kill (school Enchantment with Invoker exclusion on spells and scrolls;
  Stun blocked by Free Action; Blind single-target), Mantle/Improved Mantle/Absolute
  Immunity (+3/+4/+6 weapon protection), Project Image and Simulacrum slot restrictions,
  Abi-Dalzim's Horrid Wilting immunities (undead, golems, animated swords, air/earth/fire
  elementals), party-friendly Enchantment-school Wizard Symbols (with Free Action immunity
  on Symbol, Stun), and alignment-based fiend summoning with species scripts (guarded
  hostility transition, 6-second area fear aura, and on Balor 30-second Stoneskin renewal
  and innate fiend Domination) for Cacofiend, Summon Fiend, and Gate.
- SCS-style divine changes: Blade Barrier (casting time 6, enemy-only, save for half),
  Globe of Blades (enemy-only, save for half), Call Lightning (1 round/level up to 11
  bolts), Defensive Harmony (cleric-only, +4 AC), Glyph of Warding (casting time 5, save
  for half), Magical Stone (3d4 crushing, 6d4 vs. undead), Priest Gate (alignment-based
  fiends), party-friendly Enchantment-school Priest Symbols (with Free Action immunity on
  Symbol, Stun), Summon Insects/Insect Plague/Creeping Doom (all damage and secondary
  effects delivered via subspells, per-round breath save vs. spell failure, countered by
  Fire Shields, Stoneskin, normal-weapon immunity items/spells, and Death Spell, undead
  immune), and Nature's Beauty (schoolless area subspell carrying both humanoid slay and
  blindness: permanent blindness and humanoid death on failed save, 3 rounds blind on
  successful save).
- Descriptions that named the old behaviour are updated (English).
- Additional decided spell changes (`cbmagic_more.tpa`): new priest spells Protection From
  Cold (level 3, `CLERIC_CBMAGIC_PROTECTION_FROM_COLD`, built like Priest level 3
  Protection From Fire) and Protection From Acid (level 4,
  `CLERIC_CBMAGIC_PROTECTION_FROM_ACID`, built like Priest level 4 Protection From
  Lightning) for clerics and druids via `ADD_SPELL`; Dispelling Screen replacing Spell
  Immunity (`SPWI510`, `SCRL6S`, and redirecting `SPWI590`..`SPWI597`, lasting 5 turns in a
  15-ft party area to absorb one Dispel Magic or one Breach, removed by Pierce Shield and
  Spellstrike); Nahal's Reckless Dweomer (`SPWI124`) without Aura Cleansing (ability
  target 7 -> 5 so it respects the round aura timer); Improved Haste (`SPWI613`, `SCRL7Q`)
  rebuilt as a 1-turn party buff in a 15-ft radius without `opcode 16` (+6 movement rate, +1
  APR, +2 THAC0/AC/Save vs. Breath, dispellable, cures and grants immunity to Slow); and
  SCS-style mutual cancellation between Haste and Slow across spells and items while keeping
  vanilla Haste's bonus, duration, and fatigue untouched.
- Installer frame for BG2:EE and EET, shared library, and the exported list of decided
  changes (`docs/build-list.json`) with its generator. With Spell Revisions installed the
  installer warns that the two do not go together.
