# Protection & Counter System Live Lab Verification (2026-12-02)

Verified `feat/protection-counter-system` (`chriz-bg-magic`) together with `feat/dispel-arrows-balance` (`chriz-bg-rebalance` Component `371`, commit `f7bd017`) in the quiet standing Magic-Lab (`BG2:EE 2.7.3.0`, `EEex v1.3.1` with LuaJIT).

## Scope Covered

- Unified functional-group Dispel / Remove Magic (`M_CBMDIS.lua` + `CBMDISP` opcode 402), fixed `1.5x` Inquisitor `SPCL231` (enemy-only projectile `177`) & Yeslick `SPIN112`, clamped `50 + 5 * (dispelLevel - groupLevel)` (`[10, 90]`, potion/item baseline `6`).
- `Dispelling Screen` (`SPWI510`) ~3s linger (`DISPEL_SCREEN_STATE = 247`, `CBHDSRM`) protecting against simultaneous/follow-up Dispels, Arrows of Dispelling, and Lesser Breach while allowing immediate strip by `Pierce Shield`.
- `Lesser Breach` (`SPWI323`, Level 3, casting time 3, power 3, `CBMLBRC`) outside-in combat protection stripping (`<= Level 6` only, leaving `Improved Mantle` L8 / `Fireshield` / `Spell Shield` intact; blocked by Lich `L1-4` immunity while Level-5 `Breach` passes).
- `Arrows of Dispelling` (`AROW07`, 400 gp price, opcode 402 `CBMAROW` stripping 1 non-debuff group outside-in `Tier 1 -> Tier 2 -> Tier 3`, plus `chriz-bg-rebalance` Component `371` scarcity across shops, enemy archers, and `RNDMAGIC.2DA`).

## Offline Verification & Binary Audit

- `chriz-bg-magic`: `t29` (`the_build_is_in_sync_with_defs`), `t56` (`test_site_catalog`), `t37` (`dispel_reaches_summoned_nishruu_and_hakeashar`), `t63` (`dispel_lua_runtime_rules`), `t64` (`dispel_system_weidu_variants`) — all passing (`0` failed).
- `chriz-bg-rebalance`: `tests/test_challenge_arrows_scarcity.py` and `tests/test_release_components.py` (`7 passed`).
- Real installed BG2:EE binary audit (prior to lab teardown):
  - `AROW07.ITM`: price `400`, ability 0 `op=402` -> `CBMAROW`, `op=326` -> `CBHDSRM`.
  - Curated stores: `SHOP05.STO` (5), `ribald.sto` (5 + `CBMSLBR`), `uddrow25.sto` (4 + `CBMSLBR`), `25spell.sto` (5 + `CBMSLBR`).
  - Enemy archers & loot tables: `DRAGBLAC`, `HDRAGRED`, `MGKETG02`, `PLMETG02`, `PLSHHG01` carrying `AROW07` qty `2` (flags `0x2`), `OHROVIDI` (`AROW06` cleared), `RNDMAGIC.2DA` `HIGH` row updated (`AROW06 -> AROW07*2`).
  - `M_CBMDIS.lua` substituted constants: `DISPEL_SCREEN_STATE = 247`, `SECTYPE_HASTE = 15`, `SECTYPE_SLOW = 16`.

## Live BG2:EE 2.7.3.0 + EEex v1.3.1 Lab Results (`block_a,dispel_counter`)

Command: `tests/lab/run_batches.py --only "block_a,dispel_counter"` (`21 of 21 checks passed; error: None; lab run {'tripped': False, 'max_job_audio_peak': 0.0, 'left_in_job': []}`).

| Check | Result | Verified Behaviour |
|---|---|---|
| `block_a` (`A1`–`A6`) | `14/14 ok` | EEex hooks (`CBMCON`, `CBMSH`), cone projectiles, `Dispelling Screen` 3s linger & recast cancel & `Pierce Shield` strip, `Spell Shield` + sequencer consumption, `Command` / `Greater Command`, `Invisibility` / `Sphere` / item durations, `Finger of Death` save penalty |
| `DC1` | `ok` | `CBMDispel` LuaJIT module & `CBMDISP` / `CBMAROW` / `CBMLBRC` registered; `dispelChance` `(50, 90, 10, 70)`; `SPCL231` 30 headers (`L1=1`, `L20=30`, `L30=45`, proj `177`); `AROW07` `400 gp` + `op402`; `SPWI323` (`L3`, `CT 3`) |
| `DC2` | `ok` | `Dispelling Screen` absorbs `Lesser Breach` during ~3s linger; `Stoneskin` & `Bless` survive |
| `DC3` | `ok` | `Dispel Magic` (`SPWI326`) strips `FAVOR` (`SPPR101` + `SPPR203D`) atomically as one group while sparing `Spell Shield` |
| `DC4` | `ok` | Inquisitor `SPCL231` & Yeslick `SPIN112` trigger `op=402 CBMDISP` on enemy (`spidhu01`) while sparing adjacent ally (`proj 177`) |
| `DC5` | `ok` | `Lesser Breach` strips `Stoneskin` (L4) then `Spirit Armor` (L4) outside-in beneath L8 `Improved Mantle`, sparing `Improved Mantle`, `Spell Shield`, and `Fireshield` |
| `DC6` | `ok` | `LICH01` blocks L3 `Lesser Breach` (L1–4 immunity) while L5 `Breach` (`SPWI513`) strips `PFMW` and `Stoneskin` |
| `DC7` | `ok` | Real fired `AROW07` shots (`MGKETG02` + `BOW01` -> `Dawnbringer Alvanna`) strip outside-in (`SPWI408` Tier 1 -> `SPWI418` Tier 2 -> `SPWI305A` Tier 3), while sparing `SPPR113` Doom (debuff) and `SPWI519` Spell Shield |

## Real Bugs Caught & Fixed During Verification

1. **`MSECTYPE.2DA` vs missing `MSECTYPE.IDS` (`lib/cbmagic_dispel.tpa`):** BG2:EE exposes secondary types in `MSECTYPE.2DA` (not `MSECTYPE.IDS`), and `READ_2DA_ENTRIES_NOW rows 2` shifts row indices by +1 due to the `RES_REF` row; anchored indices to `None` (`r - cbm_ms_base`) yielding exact `SECTYPE_HASTE = 15`, `SECTYPE_SLOW = 16`.
2. **Same-tick `op402` re-entry guard (`lua/M_CBMDIS.lua`):** Added `claimOp402(effect)` checking `m_done` and same-tick `EEex_UDToPtr` so `timing=1` opcode 402 effects fire once per application.
3. **Cross-pass `CGameEffect` userdata identity (`lua/M_CBMDIS.lua`):** For mixed-dispellability spells (such as `SPWI305A` Haste, which mixes dispellable `op=16` with undispellable `op=93`), separate `EEex_Utility_IterateCPtrList` calls allocate distinct Lua userdata wrappers for the same native effect. Added `effectIdentity(ef)` (`EEex_UDToPtr`) for `targetEffectSet` and covered it in `tests/dispel_runtime.lua`.
4. **Derived `lich.itm` handling (`lib/cbmagic_fixes.tpa`, `tests/test_resources.py`):** Deduplicated `op206` guards while removing breach immunities on `lich.itm` and verified structural checks for derived binary outputs.
