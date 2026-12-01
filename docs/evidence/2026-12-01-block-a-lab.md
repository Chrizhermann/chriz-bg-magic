# Block A & EEex Hooks: Live Lab Checks, 2026-12-01

Quiet live verification in the standing BG2:EE 2.7.3.0 + EEex v1.3.1 (LuaJIT) lab after implementing Block A (A1–A6) and resolving the x64 EEex hook issues surfaced during initial lab testing.

## Checks

- Offline tests (`tests/run_tests.py`, WeiDU 249.00, synthetic games): 62 of 62 (`t01`..`t62`, before final test-driver coordinate adjustment; re-verified via `test_block_a.py`, `test_site_catalog.py`, and CI on release).
- In-game (`tests/lab/run_batches.py --only block_a,sequencer`, hidden desktop, `max_job_audio_peak = 0.0`, `tripped = False`): **18 of 18 passed**:
  - **Sequencer / Spell Trigger (`sequencer`, 4 of 4):**
    - `SPWI809` Spell Trigger lists `Dispelling Screen` (`SPWI510`) once with its own icon (`SPWI510C`) and description (`103890`), with zero remaining Spell Immunity school subchoices (`SPWI59*`).
    - Picking `SPWI510` in the Spell Trigger book and casting it grants `op206`/`op101`/`op142` Dispel protection with its own effect row.
  - **A1 — Cone AoE Template EEex Hook & Projectiles:**
    - `M_CBMCON` hook status `active` in `Baldur.exe` (`CInfinity::RenderAOE` call site patched `0xE9`, `DrawEllipseArc` step byte `= 2`, `CBMCON_Prepare` returned `sweep = 106` on a live engine buffer).
    - Installed `cspray.pro` (`trap = 250`, `exp = 250`, `cone_width = 90`) and `conecold.pro` (`trap = 300`, `exp = 300`, `cone_width = 90`).
    - Casting *Cone of Cold* (`SPWI503`) on open walkable floor (`[1470.456]` aiming through `[1640.456]` over pinned `Tasloi` at `[1524.462]`) delivered cold damage (`HP 8 -> 1`, `op12` logged on target).
    - *(Lab note captured: the baseline party spot `(3070..3130, 3120..3135)` in `BFQAAR` sits over searchmap wall/obstacle cells that fail `CArea::CheckLOS`, whereas `[1470.456]..[1640.456]` has walkable floor and zero WED wall polygons; also object-targeted `ReallyForceSpellRES` spawns at `m_dest` where `m_pos == m_dest`, causing `PointInCone` to evaluate `0/0 = NaN`, so cone casts must use point-targeted launch actions.)*
  - **A2 — *Dispelling Screen* (`SPWI510`) 2s Linger:**
    - Double same-tick *Breach* (`SPWI513`) leaves *Dispelling Screen* + *Stoneskin* (`SPWI408`) active across the `2s` linger window (`mid_ds = 2`, `mid_ss = 1`); *Dispelling Screen* expires shortly after (`after_ds = 0`) while *Stoneskin* remains (`after_ss = 1`).
    - Recasting *Dispelling Screen* during the `2s` linger cancels the pending `CBHDSRM` delayed removal (`count = 2` after `3.7s`).
    - *Pierce Shield* (`SPWI805`) strips *Dispelling Screen* immediately (`< 1.2s`, `remaining = []`).
  - **A3 — *Spell Shield* (`SPWI519`) Engine Hook (`M_CBMSH`) & *Breach* Separation:**
    - `M_CBMSH` hook status `active` in `Baldur.exe` (`0xE9` installed at `CGameEffect::CheckAdd` removal gate).
    - *Breach* (`SPWI513`) strips *Stoneskin* while leaving *Spell Shield* (`SPWI519B`) intact.
    - Single *Secret Word* (`SPWI419`) consumes *Spell Shield* while *Minor Globe of Invulnerability* (`SPWI406`) survives.
    - Same-tick double *Secret Word* via `op146` and via a real *Spell Sequencer* (`SPWI710` loaded with `2x SPWI419 + SPWI321`) both consume *Spell Shield* on the 1st attack and let the 2nd attack strip *Minor Globe*.
  - **A4 — *Command* (`SPPR102`) & *Greater Command* (`SPPR512`):**
    - Both sleep pinned `Huge Spider` with `op39` `p2 = 1` (no wake on damage), ignore `1`-pt crushing hits (`0x21 -> 0x21`), and wake on expiry (`0x20`): *Command* after 1 round (`6s`), *Greater Command* staying asleep past 1 round and waking at its fixed 2-round (`12s`) cap even at caster level 18.
  - **A5 — *Invisibility* Family Standardization:**
    - *Invisibility* (`SPWI206`) and *Pixie Dust* (`SPPR516`) run on the `1 turn` (`60s`) scale (`58.5s` / `58.1s` remaining right after cast); *Invisibility Sphere* (`SPWI307`, CT `2`) runs `3 rounds` (`18s`, `16.1s` remaining after cast and expires cleanly by `18.5s`).
    - *Potion of Invisibility* (`POTN10`), *Ring of Invisibility* (`RING05`), *Ring of Gaxx* ability 0 (`RING39`), and *Ring of Improved Invisibility* (`RING42`) all carry `60s` (`op20`), while *Staff of the Magi* (`STAF11`) keeps equipped-effect `timing = 2`.
  - **A6 — *Finger of Death* (`SPWI713` & `SPPR708`):**
    - Both arcane and divine versions apply `op55` Slay with `save = 4` (Save vs. Death) and `bonus = -2`, while `op12` save damage remains unpenalized (`save = 0`, `bonus = 0`).

## Engine Issues Caught and Fixed During Live Lab Runs

1. **`M_CBMCON.lua`:** `EEex_ReadS32` does not exist in EEex v1.3.1 (signed read helper is `EEex_Read32`), `EEex_JITNear` rejects 64-bit `EEex_Malloc` pointers encoded as `[disp32]` (loaded via scratch register `r10` instead), and `#MAKE_SHADOW_SPACE` needed `112` bytes for a 6-argument `EEex_GenLuaCall`.
2. **`M_CBMSH.lua`:** Initial `#MAKE_SHADOW_SPACE(40)` (`72` bytes before alignment) overlapped `EEex_GenLuaCall`'s internal return/argument slots with `#SHADOW_SPACE_BOTTOM(-16/-8)`, causing `RCX=0, RDX=-1` in `OnList`; enlarged to `#MAKE_SHADOW_SPACE(96)` with a single clean epilogue.
