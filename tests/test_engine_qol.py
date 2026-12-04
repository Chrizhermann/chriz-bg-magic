"""Tests for Engine-QoL upgrades: ranged depletion safety & interrupted item round refund."""
import importlib
import os
from pathlib import Path

import fakegame as fg
import fixtures as fx
from harness import check, test

LAB_EXE = Path(os.environ.get("BG_BALDUR_EXE") or (Path.home() / "CEBG-Tests" / "Magic-Lab-20261104" / "bg2ee" / "Baldur.exe"))


@test
def engine_qol_lua_patterns_and_installer(work, weidu):
    rng_src = (fg.MOD / "lua" / "M_CBMRNG.lua").read_text(encoding="utf-8")
    use_src = (fg.MOD / "lua" / "M_CBMUSE.lua").read_text(encoding="utf-8")
    suite = (Path(__file__).parent / "engine_qol_runtime.lua").read_text(encoding="utf-8")

    for implementation in ("lupa.lua53", "lupa.luajit21"):
        runtime = importlib.import_module(implementation).LuaRuntime()
        count = runtime.execute(suite)(rng_src, use_src)
        check(count >= 14, f"{implementation}: only {count} Engine-QoL Lua checks ran")

    # Verify CBMRNG.db (11 patterns) and CBMUSE.db (4 patterns) against 2.7.3.0 Baldur.exe if present.
    patterns = []
    for db_name, expected in (("CBMRNG.db", 11), ("CBMUSE.db", 4)):
        db_pats = []
        blocks = (fg.MOD / "eeex" / db_name).read_text(encoding="utf-8").split("[")
        for blk in blocks[1:]:
            lines = blk.splitlines()
            name = lines[0].rstrip("]")
            pat = next((l.split("=", 1)[1].strip() for l in lines if l.startswith("Pattern=")), None)
            ops = next((l.split("=", 1)[1].strip() for l in lines if l.startswith("Operations=")), "")
            check(pat is not None, f"{db_name}:{name} missing Pattern")
            add_off = 0
            if ops.startswith("ADD "):
                add_off = int(ops.split()[1])
            db_pats.append((db_name, name, pat, add_off))
        check(len(db_pats) == expected, f"{db_name}: expected {expected} patterns, got {len(db_pats)}")
        patterns.extend(db_pats)

    if LAB_EXE.is_file():
        exe_bytes = LAB_EXE.read_bytes()
        for db_name, name, pat_hex, add_off in patterns:
            raw = bytes.fromhex(pat_hex)
            matches = exe_bytes.count(raw)
            check(matches == 1, f"{db_name}:{name}: matched {matches} times in Baldur.exe (expected 1)")
            idx = exe_bytes.find(raw)
            check(exe_bytes[idx + add_off] == 0xE8, f"{db_name}:{name}: target opcode is not 0xE8")

    # 1. FakeGame with EEex installs M_CBMRNG.lua, M_CBMUSE.lua, CBMRNG.db, CBMUSE.db and uninstalls cleanly
    g = fg.FakeGame(work / "with_eeex", weidu, biff=fx.game(),
                    override={"M___EEex.lua": b"-- synthetic EEex bootstrap\n"})
    (Path(g.root) / "EEex_scripts" / "extra_pattern_dbs").mkdir(parents=True)
    check("SUCCESSFULLY INSTALLED" in g.install(), "Engine-QoL install with EEex succeeds")
    for rel in (
        "override/M_CBMRNG.lua",
        "override/M_CBMUSE.lua",
        "EEex_scripts/extra_pattern_dbs/CBMRNG.db",
        "EEex_scripts/extra_pattern_dbs/CBMUSE.db",
    ):
        check((Path(g.root) / rel).is_file(), f"{rel} installed with EEex")
    check("SUCCESSFULLY REMOVED" in g.uninstall(), "Engine-QoL uninstall succeeds")
    for rel in (
        "override/M_CBMRNG.lua",
        "override/M_CBMUSE.lua",
        "EEex_scripts/extra_pattern_dbs/CBMRNG.db",
        "EEex_scripts/extra_pattern_dbs/CBMUSE.db",
    ):
        check(not (Path(g.root) / rel).exists(), f"{rel} removed on uninstall")

    # 2. FakeGame without EEex omits all 4 files cleanly
    g_no = fg.FakeGame(work / "no_eeex", weidu, biff=fx.game())
    check("SUCCESSFULLY INSTALLED" in g_no.install(), "Engine-QoL install without EEex succeeds")
    check(not (Path(g_no.root) / "override" / "M_CBMRNG.lua").exists(), "M_CBMRNG omitted without EEex")
    check(not (Path(g_no.root) / "override" / "M_CBMUSE.lua").exists(), "M_CBMUSE omitted without EEex")

    # 3. INI toggles disable CBMRNG and CBMUSE individually while keeping M_CBMCON and M_CBMSH
    g_ini = fg.FakeGame(
        work / "ini_disabled", weidu, biff=fx.game(),
        override={"M___EEex.lua": b"-- synthetic EEex bootstrap\n"},
        files={"chriz-bg-magic.ini": b"[systems]\nranged_weapon_safety = 0\nitem_round_cancel_refund = 0\n"},
    )
    (Path(g_ini.root) / "EEex_scripts" / "extra_pattern_dbs").mkdir(parents=True)
    check("SUCCESSFULLY INSTALLED" in g_ini.install(), "Engine-QoL install with INI disabled succeeds")
    check(not (Path(g_ini.root) / "override" / "M_CBMRNG.lua").exists(), "M_CBMRNG omitted when INI = 0")
    check(not (Path(g_ini.root) / "override" / "M_CBMUSE.lua").exists(), "M_CBMUSE omitted when INI = 0")
    check(not (Path(g_ini.root) / "EEex_scripts" / "extra_pattern_dbs" / "CBMRNG.db").exists(), "CBMRNG.db omitted when INI = 0")
    check(not (Path(g_ini.root) / "EEex_scripts" / "extra_pattern_dbs" / "CBMUSE.db").exists(), "CBMUSE.db omitted when INI = 0")
    check((Path(g_ini.root) / "override" / "M_CBMCON.lua").is_file(), "M_CBMCON still installed")
    check((Path(g_ini.root) / "override" / "M_CBMSH.lua").is_file(), "M_CBMSH still installed")
