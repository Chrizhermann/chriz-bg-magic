"""Tests for the Mislead (SPWI607 / MISLEAD.SPL) rework: Lua runtime + real WeiDU installs."""
import importlib
import struct
from pathlib import Path

import fakegame as fg
import fixtures as fx
import ie
from harness import check, test

EEEX = {"M___EEex.lua": b"-- synthetic EEex bootstrap\n"}


def _make_dw_misld(name_ref):
    return ie.make_spl(
        1, 6,
        [{"target": 5, "casting_time": 1, "effects": [
            fx.fx(opcode=236, target=1, power=6, p2=1, duration=72),
            fx.fx(opcode=20, target=1, power=6, p2=1, duration=72),
        ]}],
        name=name_ref,
        desc=1,
        school=5,
    )


def _make_scrl7k():
    return ie.make_itm(
        [[fx.fx(opcode=147, target=1, timing=1, resource="SPWI607")]],
        desc=1,
    )


@test
def mislead_lua_runtime_and_installer(work, weidu):
    lua_src = (fg.MOD / "lua" / "M_CBMMSL.lua").read_text(encoding="utf-8")
    suite = (Path(__file__).parent / "mislead_runtime.lua").read_text(encoding="utf-8")
    for impl in ("lupa.lua53", "lupa.luajit21"):
        runtime = importlib.import_module(impl).LuaRuntime()
        count = runtime.execute(suite)(lua_src)
        check(count >= 30, f"{impl}: only {count} Mislead runtime checks ran")

    # 1. Install WITH EEex, SCRL7K.ITM, and SCS DW#MISLD.SPL.
    biff = fx.game(
        SCRL7K_ITM=_make_scrl7k(),
        **{"DW#MISLD_SPL": _make_dw_misld(7)},
    )
    g = fg.FakeGame(work / "eeex", weidu, tlk=fx.tlk(["old", "other", "a", "b", "c", "d", "e", "ProtMagicName"]),
                    biff=biff, override=EEEX)
    before = g.tree()
    out = g.install()
    check(fg.installed_ok(out) and not fg.with_warnings(out), out)

    sp = g.spl("SPWI607")
    check(len(sp["abilities"]) == 1, "SPWI607 single fixed-duration ability")
    fx_607 = sp["abilities"][0]["effects"]
    check(fx_607[0]["opcode"] == 321 and fx_607[0]["resource"].upper() == "SPWI607" and fx_607[0]["p2"] == 2,
          f"SPWI607 leading self-refresh: {fx_607[0]}")
    check({e["opcode"]: e["duration"] for e in fx_607 if e["opcode"] in (233, 236, 20)} == {233: 24, 236: 24, 20: 24},
          "SPWI607 4-round (24s) durations")
    desc_607 = g.tlk(sp["desc"])
    check("Duration: 4 rounds" in desc_607 and "45 ft." in desc_607 and "35 ft." in desc_607
          and "line of sight" in desc_607 and "replaces any existing Mislead double" in desc_607,
          f"SPWI607 EEex desc: {desc_607}")
    check(g.itm_descs("SCRL7K")[1] == sp["desc"], "SCRL7K description synced to SPWI607")

    msl = g.spl("MISLEAD")
    fx_msl = msl["abilities"][0]["effects"]
    disabled_btns = sorted(e["p2"] for e in fx_msl if e["opcode"] == 144)
    check(disabled_btns == list(range(15)), f"MISLEAD disabled buttons: {disabled_btns}")
    check(all(e["timing"] == 9 and e["dispel"] == 0 for e in fx_msl if e["opcode"] in (144, 101, 206, 172, 1)),
          "MISLEAD clone restrictions permanent and undispellable")
    check(any(e["opcode"] == 101 and e["p2"] == 251 for e in fx_msl), "MISLEAD blocks op251 Bard Song")
    check(fx_msl[-1]["opcode"] == 402 and fx_msl[-1]["resource"].upper() == "CBMMISLD",
          f"MISLEAD trailing op402: {fx_msl[-1]}")
    check(g.file("override/M_CBMMSL.lua") is not None, "M_CBMMSL.lua installed with EEex")

    dw_bytes = g.file("override/dw#misld.spl")
    check(dw_bytes is not None, "DW#MISLD.SPL updated")
    check(struct.unpack_from("<i", dw_bytes, 0x08)[0] == 7, "DW#MISLD keeps original name strref")
    check(struct.unpack_from("<i", dw_bytes, 0x50)[0] == -1, "DW#MISLD clears description strref")
    dw_fx = ie.parse_spl(dw_bytes)["abilities"][0]["effects"]
    check({e["opcode"]: e["duration"] for e in dw_fx if e["opcode"] in (233, 236, 20)} == {233: 24, 236: 24, 20: 24},
          "DW#MISLD 24s durations")
    check(dw_fx[0]["opcode"] == 321 and dw_fx[0]["resource"].upper() == "DW#MISLD", "DW#MISLD self-refresh")
    check(not any(e["opcode"] in (139, 215) for e in dw_fx), "DW#MISLD omits op139/op215")

    installed = g.tree()
    out2 = g.install()
    check(fg.installed_ok(out2) and not fg.with_warnings(out2), out2)
    check(g.tree() == installed, "Mislead second install is idempotent")
    out_rm = g.uninstall()
    check("SUCCESSFULLY REMOVED" in out_rm, out_rm)
    check(g.tree() == before, "Mislead uninstall restores exact original tree")

    # 2. Install WITHOUT EEex.
    g_no = fg.FakeGame(work / "no_eeex", weidu, tlk=fx.tlk(), biff=fx.game(SCRL7K_ITM=_make_scrl7k()))
    out_no = g_no.install()
    check(fg.installed_ok(out_no) and not fg.with_warnings(out_no), out_no)
    sp_no = g_no.spl("SPWI607")
    fx_no = sp_no["abilities"][0]["effects"]
    check({e["opcode"]: e["duration"] for e in fx_no if e["opcode"] in (233, 236, 20)} == {233: 24, 236: 24, 20: 24},
          "without EEex: SPWI607 still 24s")
    desc_no = g_no.tlk(sp_no["desc"])
    check("Duration: 4 rounds" in desc_no and "45 ft." not in desc_no and "warning" not in desc_no,
          f"without EEex: SPWI607 omits EEex-only claims: {desc_no}")
    check(g_no.itm_descs("SCRL7K")[1] == sp_no["desc"], "without EEex: SCRL7K synced")
    msl_no_fx = g_no.spl("MISLEAD")["abilities"][0]["effects"]
    check(sorted(e["p2"] for e in msl_no_fx if e["opcode"] == 144) == list(range(15)),
          "without EEex: MISLEAD disables buttons 0..14")
    check(not any(e["opcode"] == 402 for e in msl_no_fx), "without EEex: MISLEAD omits op402")
    check(g_no.file("override/M_CBMMSL.lua") is None, "without EEex: M_CBMMSL.lua absent")

    # 3. Install WITH rework_mislead = 0.
    sent_607 = ie.make_spl(1, 6, [{"target": 5, "effects": [fx.fx(opcode=236, p2=1, duration=72)]}], desc=1)
    sent_msl = ie.make_spl(1, 9, [{"target": 5, "effects": [fx.fx(opcode=144, p2=1, timing=9)]}])
    sent_dw = _make_dw_misld(7)
    sent_scrl = _make_scrl7k()
    g_off = fg.FakeGame(
        work / "off", weidu,
        tlk=fx.tlk(["old", "other", "a", "b", "c", "d", "e", "ProtMagicName"]),
        biff=fx.game(SPWI607_SPL=sent_607, MISLEAD_SPL=sent_msl, SCRL7K_ITM=sent_scrl, **{"DW#MISLD_SPL": sent_dw}),
        override=EEEX,
    )
    (g_off.root / "chriz-bg-magic.ini").write_text("[reworks]\nrework_mislead = 0\n", encoding="utf-8")
    out_off = g_off.install()
    check(fg.installed_ok(out_off) and not fg.with_warnings(out_off), out_off)
    check(ie.Game(g_off.root).get("SPWI607", "SPL") == sent_607, "rework_mislead=0 leaves SPWI607 untouched")
    check(ie.Game(g_off.root).get("MISLEAD", "SPL") == sent_msl, "rework_mislead=0 leaves MISLEAD untouched")
    check(ie.Game(g_off.root).get("SCRL7K", "ITM") == sent_scrl, "rework_mislead=0 leaves SCRL7K untouched")
    check(ie.Game(g_off.root).get("DW#MISLD", "SPL") == sent_dw, "rework_mislead=0 leaves DW#MISLD untouched")
    check(g_off.file("override/M_CBMMSL.lua") is None, "rework_mislead=0 omits M_CBMMSL.lua")
