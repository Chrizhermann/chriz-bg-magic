# Engine-QoL Upgrades & Block A Re-Verification: Live Lab Checks, 2026-12-02

Quiet live verification in the standing BG2:EE 2.7.3.0 + EEex v1.3.1 (LuaJIT) lab on branch `feat/engine-qol` after removing all temporary debug state and installing cleanly via WeiDU.

## Checks

- **Offline Suites (`tests/run_tests.py`, WeiDU 249.00, synthetic games):**
  - `-k block_a`: **2 of 2 passed** (`t61 block_a_definitions_and_projectiles`, `t62 block_a_eeex_hooks_and_lua_runtime`)
  - `-k engine_qol`: **1 of 1 passed** (`t63 engine_qol_lua_patterns_and_installer` — Lua 5.3 + LuaJIT 2.1 runtime logic tests, 11 `CBMRNG.db` + 4 `CBMUSE.db` unique `0xE8` `Baldur.exe 2.7.3.0` pattern checks, FakeGame with/without EEex + INI toggle isolation)
  - `-k ini`: **9 of 9 passed** (`t31`, `t32`, `t48`, `t53`, `t57`–`t61`)
  - `-k site_catalog`: **1 of 1 passed** (`t56 test_site_catalog`)
- **Live Quiet Lab (`tests/lab/run_batches.py --only block_a,qol`, hidden desktop, `max_job_audio_peak = 0.0`, `tripped = False`, zero crash dumps):** **24 of 24 passed**:
  - **Block A (`block_a`, 14 of 14):**
    - `CBMCON` & `CBMSH` hooks `active` (`0xE9` call hooks patched cleanly, `DrawEllipseArc` step `= 2`).
    - **A1:** `cspray.pro` (`250/250`, `90°`), `conecold.pro` (`300/300`, `90°`), *Cone of Cold* (`SPWI503`) hits pinned cone target (`HP 8 -> 1`).
    - **A2:** *Dispelling Screen* (`SPWI510`) lingers `~2s` against double same-tick *Breach* (`mid_ds = 2`, `mid_ss = 1`, `after_ds = 0`, `after_ss = 1`); recast cancels pending removal (`count = 2`); *Pierce Shield* strips immediately.
    - **A3:** *Breach* bypasses *Spell Shield* (`SPWI519`); single *Secret Word* consumes *Spell Shield* while *Minor Globe* survives (`3`); same-tick `op146` double *Secret Word* and real *Spell Sequencer* (`2x Secret Word`) strip both cleanly.
    - **A4:** *Command* (`1 round`) and *Greater Command* (`2 rounds`, fixed `12s` cap at L18) refuse wake-on-damage (`0x21 -> 0x21`) and wake on expiry (`0x20`).
    - **A5:** *Invisibility* / *Pixie Dust* (`60s`), *Invisibility Sphere* (`CT 2`, `18s`), *Potion of Invisibility* / rings (`60s`), *Staff of the Magi* (`timing = 2` untouched).
    - **A6:** Arcane & divine *Finger of Death* apply `op55` Slay at `Save vs. Death -2` while save damage remains unpenalized (`0`).
  - **Engine-QoL Upgrades (`qol`, 10 of 10):**
    - **Hook activation:** `CBMCON`, `CBMSH`, `CBMRNG`, `CBMUSE` all report `active`.
    - **QoL 1a (`M_CBMRNG` last-charge depletion):** *Melf's Minute Meteors* (`SPWI325`) last charge depletes mid-attack -> switches to `STAF01` (`slot 35`), avoids `SLOT_FIST`, and halts active `Attack` in place (`x = 3856`, `action_id = 0`).
    - **QoL 1b (`M_CBMRNG` `opcode 112` expiry/removal mid-attack):** Removing `MELFMET` during `Attack` switches to `STAF01` (`slot 35`), executes the engine's `DropPath` + `DropSearchRequest` + `ClearActions` + `SetCurrAction(&noAction)` stop sequence, and halts in place (`x = 3856`, `action_id = 0`).
    - **QoL 1c (`M_CBMRNG` quiver exhaustion):** Depleting `BULL01` (`SLOT_AMMO0 = 11`) auto-advances to `BULL02` (`SLOT_AMMO1 = 12`) after `CheckIfUsedUp`, consumes `BULL02`, then equips melee `STAF01` (`slot 36`) and halts in place (`x = 3856`, `action_id = 0`).
    - **QoL 1d (`M_CBMRNG` Quick Weapon target preservation):** Clicking Quick Weapon (`buttonType 28`, `DAGG05` in `SLOT_WEAPON1`) mid-attack preserves the active `Attack` target (`selected: 11 -> 36`, `action_id = 3`, `actee_id` unchanged).
    - **QoL 2a (`M_CBMUSE` `UseItem` cancel refund):** Interrupting `WAND03` (`op34`) windup preserves `5` charges and refunds personal round (`cast_timer: 1 -> -1`).
    - **QoL 2b (`M_CBMUSE` `UseItemPoint` cancel refund):** Interrupting `WAND05` (`op97`) windup preserves `5` charges and refunds personal round (`cast_timer: 0 -> -1`).
    - **QoL 2c (`M_CBMUSE` anti-exploit):** Cancelling a fresh item windup while on an existing personal round cooldown (`cast_timer = 15`) leaves the active cooldown intact (`cast_timer = 21`).
    - **QoL 3a (`M_CBMCON` 4:3 isometric South cone):** Due-South *Cone of Cold* hits target at `40.7°` isometric ground angle (`[3936, 1956]`, `HP 8 -> 1`) and spares target outside `45°` half-angle (`[3984, 1932]`, `HP 8 -> 8`).
    - **QoL 3b (`M_CBMCON` point-blank forward grace):** Due-East *Cone of Cold* catches point-blank melee target (`[3888, 1872]`, `HP 8 -> 1`) via the `24 px` virtual apex setback while sparing target behind caster (`[3808, 1884]`, `HP 8 -> 8`).

## Engine Details Verified During `feat/engine-qol` Live Debugging

1. **`EEex_JITNear` 4KB page relocation guard (`with_jit_headroom`):** `EEex_Assembly_Private_AllocNearItr` scans pre-allocated near-code pages first; when a multi-hook module emits a hook larger than the remaining bytes on a small free chunk, `EEex_JITNear` retries on the next chunk and throws `LabelAlreadyBound` for assembly labels inside `EEex_GenLuaCall`. Pre-reserving undersized chunks temporarily (e.g. `2400` bytes) keeps each hook in a single JIT pass, and distinct `labelSuffix` values isolate `call_error` labels inside `EEex_HookBeforeAndAfterCallWithLabels`.
2. **Weapon removal (`opcode 111` / `112` / `123`) & synchronous attack stop:** `CreateMagicalWeapon` schedules a delayed `opcode 112` (`CGameEffectDestroyItem`), which calls `CItem::Unequip` (not `CGameSprite::Unequip`) after zeroing `m_items[slot]`; `CheckIfUsedUp` also takes two distinct post-fallback exits after `EquipMostDamagingMelee` / `EquipNextAmmo`. Halting an active `Attack` cleanly mirrors `CMessageStopActions::Run` (`DropPath` + `DropSearchRequest` + `vtable[0xD0](0)` + `vtable[0x118](&g_noAction)` + `[+0x4C24] = -1`).
3. **Actionbar Quick Weapon dispatch:** Quick Weapon buttons (`buttonType 27..30`) route through `CInfButtonArray::PickQuickSlot` -> `CGameSprite::SetSelectedWeaponButton` (reading `m_quickWeapons` at `sprite + 0x371C`), whereas `CGameSprite::ReadyItem` serves Quick Item buttons (`buttonType 21..23`).
