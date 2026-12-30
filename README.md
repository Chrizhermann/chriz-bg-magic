# Chriz BG Magic

Christopher Hermann's own spell mod for **Baldur's Gate II: Enhanced Edition** and the **Enhanced
Edition Trilogy (EET)** (`v0.2.7`, targeting `2.7.3.0`). Only explicitly decided changes are
made—everything else stays as in the base game, while real bugs and logic errors get fixed.

> **[Interactive Spell Catalog & INI Configurator — bg.chrizfader.org/magic](https://bg.chrizfader.org/magic)**
> · **[Latest Release](https://github.com/Chrizhermann/chriz-bg-magic/releases/latest)**

![Chriz BG Magic Interactive Spell Catalog and INI Configurator](docs/images/magic-configurator.png)

---

## Part 1 — For Players

### Highlights

- **Mislead:** Your double can move but cannot sing or attack. The spell lasts 4 rounds.
  With EEex, recasting replaces your previous double. Keep it within 45 ft. and in sight.
  A red pulse warns you at 35 ft. or when you lose sight of each other.
- **Vanilla Unless Reworked:** Unlike Spell Revisions, unmodified spells stay vanilla; only curated
  adjustments, balance updates, and bug fixes are applied.
- **Typed Non-Stacking Buffs & Families:** Prevents excessive buff stacking through typed bonuses
  (*Morale*, *Favor*, *Luck*, *Dodge*, *Deflection*, *Curse*), exclusive *Transformation* and
  *Regeneration* families, and a `+1` extra-attack cap across *Haste*, *Improved Haste*, and
  *Righteous Wrath of the Faithful* (with EEex).
- **Bug Fixes & Consistency:** Saving-throw alignment (breath saves for area blasts, damage wakes
  sleepers), AoE bypassing *Mirror Image*, *Dispelling Screen* replacing *Spell Immunity*,
  *Pierce Magic* percentage MR reduction, strength-floor buffs that never lower high Strength,
  non-fatiguing *Lesser Restoration*, normalized *Polymorph Self* / *Shapechange* / *Simulacrum* /
  celestial rules, and synchronized spell & scroll descriptions.
- **Petrified / Imprisoned Protagonist Recovery:** With EEex, petrification or imprisonment on the
  main character no longer ends the game immediately—companions keep fighting, carry the
  statue/prisoner between areas, and rescue Player 1 with *Stone to Flesh* or *Freedom* (losing
  only if the whole party falls or reaches a true dead end without a cure).
- **New Divine Spells:** Adds 6 optional Icewind Dale and classic D&D divine spells—*Faerie Fire*
  (Druid 1), *Icelance* (Druid 3), *Protection from Cold* (Divine 3), *Protection from Acid*
  (Divine 4), *Mass Regenerate* (Divine 5), and *Conjure Air Elemental* (Druid 6).

> [!IMPORTANT]
> **Do NOT install Chriz BG Magic together with Spell Revisions.** It replaces Spell Revisions, the
> two mods are incompatible, and the installer warns if Spell Revisions is detected.

### Simple Install & Configuration (`chriz-bg-magic.ini`)

1. Download `chriz-bg-magic-v*.zip` from
   **[Latest Release](https://github.com/Chrizhermann/chriz-bg-magic/releases/latest)** (EEex
   `v1.3.1` recommended for typed bonuses, Pierce Magic MR scaling, Strength floors, and Player 1
   recovery).
2. Extract into your BG2:EE or EET game folder (next to `chitin.key`).
3. Optional: Configure toggles and numeric knobs at
   **[bg.chrizfader.org/magic](https://bg.chrizfader.org/magic)** and save `chriz-bg-magic.ini`
   into your game folder (next to `chitin.key`, so updates keep your choices) or edit
   `chriz-bg-magic/chriz-bg-magic.ini`. Tier 1 fixes stay active automatically; Tier 2
   (`[systems]`, `[new_spells]`, `[reworks]`) and Tier 3 (`[tuning]`) customize optional changes.
4. Run `setup-chriz-bg-magic.exe` (or `weidu setup-chriz-bg-magic.tp2`) and reinstall after
   editing `chriz-bg-magic.ini` or adding/removing EEex.

---

## Part 2 — Bonus System Rules, Architecture & License

### Spell Bonus Types & Exclusive Families

Selected spell bonuses carry one of six types (**Morale**, **Favor**, **Luck**, **Dodge**,
**Deflection**, **Curse**). For each statistic, one type contributes only its strongest bonus and
strongest penalty; different types combine, untyped equipment still adds normally, and a weaker
spell resumes when a stronger one expires. Comparing bonus types, capping extra attacks
(*Righteous Wrath of the Faithful*, *Haste*, *Improved Haste*), Strength floors, and *Pierce
Magic*'s percentage MR cut require **EEex (`v1.3.1`)**; without EEex, self-refresh and exclusive
families (**Transformation**, **Regeneration**, and *Champion's Strength* overriding *Draw Upon
Divine Might*) still work.

### We Overwrite & Architecture

- **We Overwrite:** Every spell, item, and effect owned by the mod is written whole—never gated on
  prior mod edits, descriptions, or effect counts. Install after any mod whose version of these
  spells you want replaced.
- **Declarative Definitions:** Resources live in `defs/*.json` (with non-EEex variants in
  `defs/without-eeex/`) and compile cleanly via `python tools/build_resources.py`.
- **Specifications:** Plain-English component spec in [docs/components.md](docs/components.md),
  decided build status in [docs/build-list.json](docs/build-list.json), and history in
  [CHANGELOG.md](CHANGELOG.md).

### Tests

`python tests/run_tests.py --weidu <path to weidu.exe>` runs offline WeiDU install/uninstall
tests against synthetic game folders. The suite uses Pillow, Python `lupa` with `lua53` and
`luajit21`, and `ffmpeg` on the system path. No real game files are needed.

### Credits & License

Some ideas were inspired by [Spell Revisions](https://github.com/Gibberlings3/SpellRevisions)
by Demivrgvs and the Gibberlings Three team, and EEex features rely on **EEex** by Bubb.
Chriz BG Magic is an independent mod with no affiliation and copies nothing of substance.

Licensed under the **[MIT License](LICENSE)**.
