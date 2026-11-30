"""Tests for Block A changes (A1-A6): cone templates, Dispelling Screen linger, Spell Shield, Command, Invisibility, Finger of Death."""
import importlib
import json
import os
import struct
from pathlib import Path

import fakegame as fg
import fixtures as fx
import ie
from harness import check, test
from test_resources import definitions

REPO_ROOT = Path(__file__).resolve().parent.parent
LAB_EXE = Path(os.environ.get("BG_BALDUR_EXE") or (Path.home() / "CEBG-Tests" / "Magic-Lab-20261104" / "bg2ee" / "Baldur.exe"))


@test
def block_a_definitions_and_projectiles(work, weidu):
    defs = definitions()

    # A1: Cone projectiles & Color Spray range
    cspray = (fg.MOD / "files" / "cspray.pro").read_bytes()
    conecold = (fg.MOD / "files" / "conecold.pro").read_bytes()
    check(struct.unpack_from("<HH", cspray, 0x204) == (250, 250), "cspray.pro trap == explosion == 250")
    check(struct.unpack_from("<H", cspray, 0x224)[0] == 90, "cspray.pro cone_width == 90")
    check(struct.unpack_from("<HH", conecold, 0x204) == (300, 300), "conecold.pro trap == explosion == 300")
    check(struct.unpack_from("<H", conecold, 0x224)[0] == 90, "conecold.pro cone_width == 90")
    check(defs["spwi105.spl"]["abilities"][0]["range"] == 15, "Color Spray 15-ft. range")
    scrl70_rng = struct.unpack_from("<H", bytes.fromhex(defs["scrl70.itm"]["abilities"][0]["raw_00"]), 0x0E)[0]
    check(scrl70_rng == 15, "SCRL70 Color Spray scroll range 15")

    # A2: Dispelling Screen 2s linger & immediate Pierce Shield / Spellstrike
    sp510_fx = defs["spwi510.spl"]["abilities"][0]["effects"]
    check(any(e["opcode"] == 321 and e["resource"].upper() == "CBHDSRM" for e in sp510_fx),
          "Dispelling Screen cancels pending CBHDSRM on refresh")
    check(any(e["opcode"] == 328 and e["p2"] == {"state": "CBM_DISPEL_SCREEN"} and e["duration"] == 300
              for e in sp510_fx), "Dispelling Screen sets CBM_DISPEL_SCREEN")
    cbh_fx = defs["cbhdsrm.spl"]["abilities"][0]["effects"]
    check([(e["opcode"], e["timing"], e["duration"], e["resource"].upper()) for e in cbh_fx] == [
        (321, 1, 0, "CBHDSRM"),
        (146, 4, 2, "SPWI513C"),
    ], "CBHDSRM delays SPWI513C by 2 seconds without stacking")

    for breaker in ("spwi513.spl", "spwish26.spl", "spwish38.spl", "spwi302.spl", "spwi326.spl", "sppr303.spl", "carsomyr.itm", "staf11.itm"):
        fx_all = [e for ab in defs[breaker]["abilities"] for e in ab["effects"]]
        check(any(e["opcode"] == 326 and e["p1"] == {"state": "CBM_DISPEL_SCREEN"} and e["resource"].upper() == "CBHDSRM"
                  for e in fx_all), f"{breaker}: uses 2s linger CBHDSRM")
        check(not any(e["opcode"] == 221 and e["p2"] == {"sectype": "cbm_DispelScreen"} for e in fx_all),
              f"{breaker}: no instant op221 cbm_DispelScreen removal")
    for instant_pierce in ("spwi805.spl", "spwi903.spl"):
        fx_all = [e for ab in defs[instant_pierce]["abilities"] for e in ab["effects"]]
        check(any(e["opcode"] == 221 and e["p2"] == {"sectype": "cbm_DispelScreen"} and e["timing"] == 1
                  for e in fx_all), f"{instant_pierce}: stays immediate 0s against Dispelling Screen")

    # A3: Breach separated from Spell Shield; Spell Shield + antimagic spells
    for breach in ("spwi513.spl", "spwish26.spl", "spwish38.spl"):
        check(defs[breach]["header"]["sectype"] == 0, f"{breach}: sectype 0 (not intercepted by Spell Shield)")
    for ab in defs["spwi519.spl"]["abilities"]:
        check(ab["effects"][0]["opcode"] == 321 and ab["effects"][0]["resource"].upper() == "SPWI519",
              "Spell Shield refreshes itself")
        op226 = [e for e in ab["effects"] if e["opcode"] == 226]
        check(len(op226) == 1 and (op226[0]["p1"], op226[0]["p2"], op226[0]["resource"].upper()) == (1, 4, "SPWI519B"),
              "Spell Shield uses 1-charge op226 for MAGICATTACK")
    check("does not block Breach or Lower Resistance" in defs["spwi519.spl"]["header"]["description"]["text"],
          "Spell Shield description honest")
    for anti in ("spwi321.spl", "spwi419.spl", "spwi608.spl", "spwi704.spl", "spwi705.spl", "spwi805.spl", "spwi903.spl", "spin550.spl", "spin992.spl"):
        check(defs[anti]["header"]["sectype"] == 4, f"{anti}: MAGICATTACK sectype 4")

    # A4: Command & Greater Command do not wake on damage; Greater Command fixed 2 rounds
    for ab in defs["sppr102.spl"]["abilities"]:
        check(all(e["p2"] == 1 and e["duration"] == 6 for e in ab["effects"] if e["opcode"] == 39),
              "Command op39 p2=1 (no wake on damage)")
    check("cannot be awakened by taking damage" in defs["sppr102.spl"]["header"]["description"]["text"],
          "Command description")
    gc = defs["sppr512.spl"]
    check(len(gc["abilities"]) == 1, "Greater Command collapsed to 1 fixed ability")
    gc_ab = gc["abilities"][0]
    check((gc_ab["min_level"], gc_ab["casting_time"], gc_ab["range"], gc_ab["projectile"]) == (1, 1, 35, 170),
          "Greater Command header stats")
    check([e["p2"] for e in gc_ab["effects"] if e["opcode"] == 39] == [1], "Greater Command op39 p2=1")
    check({e["duration"] for e in gc_ab["effects"] if e["opcode"] in (39, 174)} == {12}, "Greater Command 2 rounds (12s)")

    # A5: Invisibility family durations & Staff of the Magi unchanged
    w206 = defs["spwi206.spl"]["abilities"][0]["effects"]
    check([e["duration"] for e in w206 if e["opcode"] == 20] == [60], "Invisibility 1 turn")
    check([e["duration"] for e in w206 if e["opcode"] == 326] == [59], "Invisibility expiry sound 59s")
    check("1 turn" in defs["spwi206.spl"]["header"]["description"]["text"], "Invisibility description")
    w307_ab = defs["spwi307.spl"]["abilities"][0]
    check(w307_ab["casting_time"] == 2, "Invisibility Sphere CT 2")
    check([e["duration"] for e in w307_ab["effects"] if e["opcode"] == 20] == [18], "Invisibility Sphere 3 rounds")
    check([e["duration"] for e in w307_ab["effects"] if e["opcode"] == 326] == [17], "Invisibility Sphere expiry 17s")
    p516 = defs["sppr516.spl"]["abilities"][0]["effects"]
    check(any(e["opcode"] == 321 and e["resource"].upper() == "SPPR516" for e in p516), "Pixie Dust refreshes")
    check([e["duration"] for e in p516 if e["opcode"] == 20] == [60], "Pixie Dust 1 turn")
    for itm_name in ("potn10.itm", "ring05.itm", "ring42.itm"):
        itm_durs = [e["duration"] for ab in defs[itm_name]["abilities"] for e in ab["effects"] if e["opcode"] == 20]
        check(itm_durs == [60], f"{itm_name}: invisibility 1 turn")
        check("1 turn" in defs[itm_name]["header"]["description_identified"]["text"], f"{itm_name}: description")
    check([e["duration"] for e in defs["ring39.itm"]["abilities"][0]["effects"] if e["opcode"] == 20] == [60],
          "Ring of Gaxx invisibility 1 turn")
    check("Invisibility once per day\n  Duration: 1 turn" in defs["ring39.itm"]["header"]["description_identified"]["text"],
          "Ring of Gaxx description")
    staf11_eq = [e for e in defs["staf11.itm"]["casting"] if e["opcode"] == 20]
    check(len(staf11_eq) == 1 and staf11_eq[0]["timing"] == 2, "Staff of the Magi equipped invisibility unchanged")

    # A6: Finger of Death -2 Save vs. Death
    for name in ("spwi713.spl", "sppr708.spl"):
        for ab in defs[name]["abilities"]:
            for e in ab["effects"]:
                if e["save"] == 4:
                    check(e["bonus"] == -2, f"{name}: save vs death must carry -2 penalty")
                if e["opcode"] == 12:
                    check((e["save"], e["bonus"]) == (0, 0), f"{name}: save damage unaffected")
        check("Save vs. Death at -2" in defs[name]["header"]["description"]["text"]
              or "saves vs. Death at -2" in defs[name]["header"]["description"]["text"], f"{name}: text updated")


@test
def block_a_eeex_hooks_and_lua_runtime(work, weidu):
    cone_src = (fg.MOD / "lua" / "M_CBMCON.lua").read_text(encoding="utf-8")
    shield_src = (fg.MOD / "lua" / "M_CBMSH.lua").read_text(encoding="utf-8")
    suite = (Path(__file__).parent / "block_a_runtime.lua").read_text(encoding="utf-8")

    for implementation in ("lupa.lua53", "lupa.luajit21"):
        runtime = importlib.import_module(implementation).LuaRuntime()
        count = runtime.execute(suite)(cone_src, shield_src)
        check(count >= 40, f"{implementation}: only {count} Block A Lua checks ran")

    # Verify DB pattern structure and exact unique matches against standing 2.7.3.0 Baldur.exe if present.
    patterns = []
    for db_name in ("CBMCON.db", "CBMSH.db"):
        for line in (fg.MOD / "eeex" / db_name).read_text(encoding="utf-8").splitlines():
            if line.startswith("Pattern="):
                patterns.append((db_name, line.split("=", 1)[1].strip()))
    check(len(patterns) == 3, f"expected 3 EEex DB patterns, got {len(patterns)}")

    if LAB_EXE.is_file():
        exe_bytes = LAB_EXE.read_bytes()
        for db_name, pat_hex in patterns:
            raw = bytes.fromhex(pat_hex)
            matches = exe_bytes.count(raw)
            check(matches == 1, f"{db_name}: pattern matched {matches} times in Baldur.exe (expected 1)")

    # Verify WeiDU installs EEex hooks cleanly with EEex and skips cleanly without EEex;
    # also verifies We Overwrite repairs an SCS-corrupted SPWI419/SPWI519.
    corrupt_spwi519 = ie.make_spl(1, 5, [{"effects": []}])
    corrupt_spwi419 = ie.make_spl(4, 4, [{"effects": []}])
    g = fg.FakeGame(work / "with_eeex", weidu, biff=fx.game(**{
        "SPWI519.SPL": corrupt_spwi519,
        "SPWI419.SPL": corrupt_spwi419,
    }), override={"M___EEex.lua": b"-- synthetic EEex bootstrap\n"})
    (Path(g.root) / "EEex_scripts" / "extra_pattern_dbs").mkdir(parents=True)
    check("SUCCESSFULLY INSTALLED" in g.install(), "Block A install with EEex succeeds")
    check((Path(g.root) / "override" / "M_CBMCON.lua").is_file(), "M_CBMCON.lua installed")
    check((Path(g.root) / "override" / "M_CBMSH.lua").is_file(), "M_CBMSH.lua installed")
    check((Path(g.root) / "EEex_scripts" / "extra_pattern_dbs" / "CBMCON.db").is_file(), "CBMCON.db installed")
    check((Path(g.root) / "EEex_scripts" / "extra_pattern_dbs" / "CBMSH.db").is_file(), "CBMSH.db installed")
    # Corrupted SPWI519/SPWI419 must be overwritten with our definitions
    sp519_installed = g.spl("SPWI519")
    check(any(e["opcode"] == 226 for e in sp519_installed["abilities"][0]["effects"]),
          "SPWI519 overwritten with op226")
    sp419_raw = g.file("override/SPWI419.SPL")
    sp419_installed = g.spl("SPWI419")
    check(sp419_raw[0x27] == 4 and len(sp419_installed["abilities"][0]["effects"]) >= 4,
          "SPWI419 overwritten cleanly")
    check("SUCCESSFULLY REMOVED" in g.uninstall(), "Block A uninstall with EEex succeeds")
    check(not (Path(g.root) / "override" / "M_CBMCON.lua").exists(), "M_CBMCON.lua removed on uninstall")
    check(not (Path(g.root) / "override" / "M_CBMSH.lua").exists(), "M_CBMSH.lua removed on uninstall")

    g_no = fg.FakeGame(work / "no_eeex", weidu, biff=fx.game())
    check("SUCCESSFULLY INSTALLED" in g_no.install(), "Block A install without EEex succeeds")
    check(not (Path(g_no.root) / "override" / "M_CBMCON.lua").exists(), "M_CBMCON.lua omitted without EEex")
    check(not (Path(g_no.root) / "override" / "M_CBMSH.lua").exists(), "M_CBMSH.lua omitted without EEex")
