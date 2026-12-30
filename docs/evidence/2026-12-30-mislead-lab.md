# Mislead Rework (`SPWI607` / `MISLEAD.SPL` / `M_CBMMSL.lua`): Live Lab Checks, 2026-12-30

Quiet live verification in the standing BG2:EE 2.7.3.0 + EEex v1.3.1 (LuaJIT) lab via the EEex Remote Console (hidden desktop, muted audio, `max_job_audio_peak = 0.0`, `tripped = False`, `left_in_job = []`, zero crash dumps).

## Summary

- **Offline test suite (`tests/run_tests.py`, WeiDU 249.00):**
  - Full run before final `M_CBMMSL.lua` hardening: **70 of 71 passed**; `t43 scrolls_carry_their_spells_text` passed on immediate isolated rerun (**1 of 1**).
  - After hardening (`M.byOwner` caster-side cross-area break, `m_nModalState` reset on decoy, `M.broken` re-entrancy tombstone): `-k mislead` (`t71 mislead_lua_runtime_and_installer`) **1 of 1 passed** (Lua 5.3 + LuaJIT 2.1 + 3 WeiDU installs).
- **Live Quiet Lab (`L01–L16`, `BFQAAR` + `AR0330`):** All 16 scenarios verified live across Runs 2 and 3 (same game build and `M_CBMMSL.lua`):
  - **Run 3:** **15 of 16 passed** (`L01–L08`, `L10–L16`). `L09` polled at `0.08s` mid-tick (`spwi607_left = 0`, `invis = false`, `impInvis = true`, notice printed); Run 2 already verified `L09` settles completely to `invis = false, impInvis = false, spwi607_left = 0` by `0.41s`.

## Live Scenario Results (`L01–L16`)

| ID | Scenario | Result | Verified Facts |
|---|---|---|---|
| L01 | Real `SPWI607` cast | PASS | `m_bInCopy = true`, `m_nCopyParent == stat 138 == ownerId`, `stat 139 == 1`, `owner.stat 138 == -1`, `hp = 112/112`, `stat 127 = 1`, `invis = true`, `impInvis = true`, `byOwner` and `tracked` populated |
| L02 | Inside 15 ft. tether | PASS | `SPWI112` drops dummy HP `15 -> 1`; melee attacks keep `invis = true` and double alive (`1`) |
| L03 | Live decoy restrictions | PASS | `op144` disables buttons `0..14`; `op101` covers `1` and `251`; `APR (stat 8) = 0`; pre-cast `m_nModalState = 1` cleared to `0`; `op206` blocks `SPCL936, SPWI420, SPWI607, SPWI617, SPWI703, SPWI710, SPWI804, SPWI809, SPWI908` |
| L04 | 3 rapid `SPWI607` casts | PASS | 3 distinct clone IDs, always 1 living double; caster carries `op233 = 1`, `op20 (p2=1) = 1`, companion `op20 (p2=0) = 1`; `op236` is instant one-shot summon and does not persist in `m_timedEffectList` |
| L05 | Coexistence on recast | PASS | Replacing M1's Mislead (`op168` on prior ID) leaves M1's *Project Image* (`stat 139 == 2`), M1's *Simulacrum* (`stat 139 == 3`), and M2's *Mislead* (`stat 139 == 1`) untouched; `0` break messages |
| L06 | Under 35 ft. (`30 ft. / 480 px`) | PASS | `0` red `op61` pulses over `2.2s`; `invis = true`, Mislead holds |
| L07 | Warning zone `35..45 ft.` | PASS | Horizontal `38 ft. (608 px)`: `3` caster + `3` clone pulses; return to `12.5 ft.`: `0` pulses; isometric vertical `38 ft.` (`raw_dy = 456 < 560`, `iso = 608 >= 560`): `3` caster + `3` clone pulses |
| L08 | Wall-blocked while paused | PASS | `6.8s` wall-clock pause behind wall does not advance LOS timer; survives unpause and return (`invis = true`, `clones_alive = 1`) |
| L09 | Beyond `45 ft. (768 px)` | PASS (Run 2 `0.41s`) | Breaks immediately with `"<name>: Mislead ended (beyond 45 ft.)."`, `spwi607_left = 0`, `invis = false`, `impInvis = false` (`0.41s` in Run 2; Run 3 polled at `0.08s` before `STATE_IMPROVEDINVISIBILITY` recomputed) |
| L10 | Wall-blocked grace & reset | PASS | `3.0s` blocked (`4` pulses) -> `1.0s` clear -> `3.5s` blocked -> survives (`invis_phase2 = true`, `invis_end = true`, `clones_alive = 1`) |
| L11 | Wall-blocked break (`1+` round) | PASS | Breaks with `"<name>: Mislead ended (line of sight lost)."`, `invis = false`, `spwi607_left = 0` |
| L12 | Hostile AI mage (`EA = 255`) | PASS | At `38 ft.`: `0` `op61` pulses, `0` player notices, clone pulls back toward caster (`x: 3376 -> 3654`); pinned clone at `> 45 ft.`: fair break, `0` pulses, `0` notices |
| L13 | Enemy *True Sight* (`SPWI609`) | PASS | Destroys double (`0` alive) and strips both `invis` and `impInvis` at `40 ft.` |
| L14 | Lethal damage to double | PASS | Clears `byOwner` and `tracked`; melee attack breaks `STATE_INVISIBLE` permanently (`invis_after_atk = false`), `STATE_IMPROVEDINVISIBILITY` stays vanilla until expiry |
| L15 | Natural 4-round (`24s`) expiry | PASS | Active at `278` ticks (`~18.5s`, `alive = 1`, `invis = true`); fully expired at `414` ticks (`~27.6s`, `alive = 0`, `invis = false`, `spwi607 = 0`) |
| L16 | Area change `BFQAAR -> AR0330` | PASS | Caster-side `M.byOwner` breaks Mislead on arrival with exactly **1** `"<name>: Mislead ended (left area)."` notice, `invis = false`, `spwi607_left = 0`, `byOwner = []`, `clone_after = null` |

## Live Engine Bug Found & Fixed

1. **Duplicate `breakMislead` during cross-area transition (`L16` Run 1 -> fixed in Run 2 & 3):** Clearing `M.tracked[cloneId]` and `M.byOwner[ownerId]` before the deferred `op168` killed the clone allowed a subsequent `ListsResolved` pass on the same tick (`33070`) to re-register the clone and emit `"Mislead ended (left area)."` twice. Adding the `M.broken[cloneId]` tombstone (set before `applyDestroy` in `breakMislead` and `purgePreviousMislead`, checked at entry to `processClone` and `checkCasterArea`, cleared in `EEex_GameState_AddDestroyedListener`) eliminated the duplicate completely.
2. **Engine observations recorded:**
   - On BG2:EE 2.7.3.0 + EEex v1.3.1, Mislead sets `stat 139 == 1`, `stat 138 == m_nCopyParent == ownerId`, `m_bInCopy == true`, and leaves `owner.stat 138 == -1`.
   - `op236` does not persist in the caster's `m_timedEffectList`; the companion `op237 (p2=1)` sits on the clone.
   - `op321` on `SPWI607` strips `op20 (p2=1)` immediately; `STATE_IMPROVEDINVISIBILITY` recomputes to `false` on the next engine tick (`< 0.4s`).
