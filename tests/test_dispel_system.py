"""Offline Lua 5.3 / LuaJIT 2.1 and WeiDU tests for the Protection & Counter System:
- Dispelling Screen 3s linger + blocking Lesser Breach (CBMLBRB)
- Unified functional-group Dispel / Remove Magic / Inquisitor / Yeslick (M_CBMDIS.lua)
- Level-3 Lesser Breach (WIZARD_CBMAGIC_LESSER_BREACH / CBMSLBR)
- LICH.ITM Level-5 Breach pass-through while preserving L1-4 spell-level blocks
- Arrows of Dispelling (400 gp, outside-in tier group removal)
"""
import importlib
import struct
from pathlib import Path

import fakegame as fg
import fixtures as fx
import ie
from harness import check, test

EEEX_LUA = {"M___EEex.lua": b"-- synthetic EEex bootstrap\n"}


def _effect(opcode, **kw):
    return {**ie.FX_DEFAULTS, "opcode": opcode, **kw}


def _make_itm_equipped(effects):
    head = bytearray(0x72)
    head[0:8] = b"ITM V1  "
    struct.pack_into("<i", head, 0x08, -1)
    struct.pack_into("<i", head, 0x0C, -1)
    struct.pack_into("<i", head, 0x50, -1)
    struct.pack_into("<i", head, 0x54, -1)
    struct.pack_into("<I", head, 0x64, 0x72)
    struct.pack_into("<H", head, 0x68, 0)
    struct.pack_into("<I", head, 0x6A, 0x72)
    struct.pack_into("<H", head, 0x6E, 0)
    struct.pack_into("<H", head, 0x70, len(effects))
    return bytes(head + b"".join(ie.pack_fx(**e) for e in effects))


def _parse_itm(data):
    if data[:8] != b"ITM V1  ":
        raise ValueError("not ITM V1")
    price, = struct.unpack_from("<I", data, 0x34)
    ab_off, = struct.unpack_from("<I", data, 0x64)
    ab_cnt, = struct.unpack_from("<H", data, 0x68)
    fx_off, = struct.unpack_from("<I", data, 0x6A)
    eq_first, eq_cnt = struct.unpack_from("<HH", data, 0x6E)
    equipped = [ie.unpack_fx(data, fx_off + (eq_first + i) * 48) for i in range(eq_cnt)]
    abilities = []
    for i in range(ab_cnt):
        o = ab_off + i * 0x38
        n, first = struct.unpack_from("<HH", data, o + 0x1E)
        abilities.append([ie.unpack_fx(data, fx_off + (first + j) * 48) for j in range(n)])
    return {"price": price, "equipped": equipped, "abilities": abilities}


def _make_empty_sto():
    head = bytearray(0x9C)
    head[:8] = b"STORV1.0"
    for field in (0x2C, 0x34, 0x4C, 0x70):
        struct.pack_into("<I", head, field, 0x9C)
    return bytes(head)


def _store_items(data):
    sale_off, sale_cnt = struct.unpack_from("<II", data, 0x34)
    out = []
    for i in range(sale_cnt):
        row = data[sale_off + i * 28 : sale_off + (i + 1) * 28]
        out.append(row[:8].split(b"\0", 1)[0].decode("ascii").upper())
    return out


def _ids_map(g):
    out = {}
    for line in ie.Game(g.root).get("SPELL", "IDS").decode("ascii").splitlines():
        parts = line.split()
        if len(parts) >= 2:
            try:
                out[parts[1].upper()] = int(parts[0], 0)
            except ValueError:
                pass
    return out


def _spl_resref(num):
    prefixes = {1: "SPPR", 2: "SPWI", 3: "SPIN", 4: "SPCL"}
    return f"{prefixes[num // 1000]}{num % 1000:03d}"


def _spl_ab_meta(data):
    ab_off, = struct.unpack_from("<I", data, 0x64)
    ab_cnt, = struct.unpack_from("<H", data, 0x68)
    out = []
    for i in range(ab_cnt):
        o = ab_off + i * 0x28
        out.append({
            "min_level": struct.unpack_from("<H", data, o + 0x10)[0],
            "casting_time": struct.unpack_from("<H", data, o + 0x12)[0],
            "projectile": struct.unpack_from("<H", data, o + 0x26)[0],
        })
    return out


def _base_dispel_biff():
    lich_itm = _make_itm_equipped([
        _effect(102, p1=1, timing=2),
        _effect(102, p1=2, timing=2),
        _effect(102, p1=3, timing=2),
        _effect(102, p1=4, timing=2),
        _effect(102, p1=5, timing=2),
        _effect(206, resource="SPWI513", timing=2),
        _effect(101, p2=24, timing=2),
    ])
    arow07_itm = ie.make_itm([[_effect(58, target=2, p1=0, p2=0, timing=1)]])
    return fx.game(LICH_ITM=lich_itm, AROW07_ITM=arow07_itm)


@test
def dispel_lua_runtime_rules(work, weidu):
    dispel_src = (fg.MOD / "lua" / "M_CBMDIS.lua").read_text(encoding="utf-8")
    suite = (Path(__file__).parent / "dispel_runtime.lua").read_text(encoding="utf-8")
    for impl in ("lupa.lua53", "lupa.luajit21"):
        runtime = importlib.import_module(impl).LuaRuntime()
        count = runtime.execute(suite)(dispel_src)
        check(count >= 30, f"{impl}: only {count} dispel Lua checks ran")


@test
def dispel_system_weidu_variants(work, weidu):
    # 1. With EEex (default INI): full M_CBMDIS.lua runtime, Lesser Breach, 1.5x Inquisitor, Lich fix, AROW07 400 gp.
    stores = {"STO0703.STO": _make_empty_sto(), "RIBALD.STO": _make_empty_sto()}
    g_eeex = fg.FakeGame(
        work / "with_eeex",
        weidu,
        tlk=fx.tlk(),
        biff=_base_dispel_biff(),
        override={**EEEX_LUA, **stores},
    )
    out = g_eeex.install()
    check(fg.installed_ok(out) and not fg.with_warnings(out), f"EEex dispel install failed:\n{out}")

    lua_path = Path(g_eeex.root) / "override" / "M_CBMDIS.lua"
    check(lua_path.is_file(), "M_CBMDIS.lua not installed with EEex")
    lua_txt = lua_path.read_text(encoding="utf-8")
    check("%CBM_" not in lua_txt, "Unresolved %CBM_*% placeholder left in M_CBMDIS.lua")
    msectype_rows = [ln.split()[0] for ln in ie.Game(g_eeex.root).get("MSECTYPE", "2DA").decode("latin-1").splitlines()[3:] if ln.strip()]
    exp_haste = msectype_rows.index("cbm_Haste")
    exp_slow = msectype_rows.index("cbm_Slow")
    check(f"local SECTYPE_HASTE = {exp_haste}" in lua_txt and f"local SECTYPE_SLOW = {exp_slow}" in lua_txt,
          f"M_CBMDIS.lua sectype mismatch (expected {exp_haste}/{exp_slow}):\n{lua_txt[:400]}")
    check("MSECTYPE.IDS" not in out, f"WeiDU tried to look up nonexistent MSECTYPE.IDS:\n{out}")

    for res in ("SPWI302", "SPWI326", "SPPR303", "OHBWI302", "SPIN112", "SPCL231"):
        fx_list = g_eeex.spl(res)["abilities"][0]["effects"]
        check(any(e["opcode"] == 402 and e["resource"] == "CBMDISP" for e in fx_list),
              f"{res} missing op402 CBMDISP")
        check(not any(e["opcode"] == 58 for e in fx_list), f"{res} still has op58 with EEex")

    # Inquisitor SPCL231: 1..30 abilities, floor(1.5 * L), enemy-only projectile 177
    inq = g_eeex.spl("SPCL231")
    inq_meta = _spl_ab_meta(ie.Game(g_eeex.root).get("SPCL231", "SPL"))
    check(len(inq["abilities"]) == 30, f"SPCL231 expected 30 abilities, got {len(inq['abilities'])}")
    for lvl in range(1, 31):
        check(inq_meta[lvl - 1]["min_level"] == lvl, f"SPCL231 ab {lvl} min_level mismatch")
        check(inq_meta[lvl - 1]["projectile"] == 177, f"SPCL231 ab {lvl} projectile != 177")
        p1s = [e["p1"] for e in inq["abilities"][lvl - 1]["effects"] if e["opcode"] == 402]
        check(p1s == [(3 * lvl) // 2], f"SPCL231 lvl {lvl} p1={p1s}, expected {(3 * lvl) // 2}")

    # Yeslick SPIN112: enemy-only projectile 177 and caster-level (p1=0)
    yes_meta = _spl_ab_meta(ie.Game(g_eeex.root).get("SPIN112", "SPL"))
    check(yes_meta[0]["projectile"] == 177, f"SPIN112 projectile != 177: {yes_meta}")
    check([e["p1"] for e in g_eeex.spl("SPIN112")["abilities"][0]["effects"] if e["opcode"] == 402] == [0],
          "SPIN112 op402 p1 != 0")

    # Arrow of Dispelling: 400 gp and op402 CBMAROW
    arow = _parse_itm(ie.Game(g_eeex.root).get("AROW07", "ITM"))
    check(arow["price"] == 400, f"AROW07 price != 400: {arow['price']}")
    check(any(e["opcode"] == 402 and e["resource"] == "CBMAROW" for e in arow["abilities"][0]),
          "AROW07 missing op402 CBMAROW")

    # Lesser Breach: added to SPELL.IDS, stocked as CBMSLBR, CT 3, power 3, sectype 0, absorbed by SPWI510
    spells = _ids_map(g_eeex)
    check("WIZARD_CBMAGIC_LESSER_BREACH" in spells, "WIZARD_CBMAGIC_LESSER_BREACH missing in SPELL.IDS")
    lb_res = _spl_resref(spells["WIZARD_CBMAGIC_LESSER_BREACH"])
    lb_raw = ie.Game(g_eeex.root).get(lb_res, "SPL")
    lb_spl = ie.parse_spl(lb_raw)
    lb_meta = _spl_ab_meta(lb_raw)
    check(lb_raw[0x27] == 0 and lb_spl["level"] == 3, "Lesser Breach header sectype/level mismatch")
    check(lb_meta[0]["casting_time"] == 3, f"Lesser Breach CT != 3: {lb_meta}")
    check(any(e["opcode"] == 146 and e["resource"] == "CBMLBRB" for e in lb_spl["abilities"][0]["effects"]),
          "Lesser Breach does not call CBMLBRB")
    check(any(e["opcode"] == 326 and e["resource"] == "CBHDSRM" for e in lb_spl["abilities"][0]["effects"]),
          "Lesser Breach does not trigger CBHDSRM screen linger")

    cbmlbrb_raw = ie.Game(g_eeex.root).get("CBMLBRB", "SPL")
    cbmlbrb = ie.parse_spl(cbmlbrb_raw)
    check(cbmlbrb_raw[0x27] == 0, "CBMLBRB sectype != 0")
    cbmlbrb_fx = cbmlbrb["abilities"][0]["effects"]
    check(any(e["opcode"] == 402 and e["power"] == 3 and e["resource"] == "CBMLBRC" for e in cbmlbrb_fx),
          f"CBMLBRB missing power=3 op402 CBMLBRC: {cbmlbrb_fx}")

    scroll = _parse_itm(ie.Game(g_eeex.root).get("CBMSLBR", "ITM"))
    check(any(e["opcode"] == 146 and e["resource"] == lb_res for e in scroll["abilities"][0]),
          "CBMSLBR does not cast Lesser Breach")
    check(any(e["opcode"] == 147 and e["resource"] == lb_res for e in scroll["abilities"][1]),
          "CBMSLBR does not teach Lesser Breach")
    for sto_name in ("STO0703", "RIBALD"):
        items = _store_items(ie.Game(g_eeex.root).get(sto_name, "STO"))
        check("CBMSLBR" in items, f"CBMSLBR not stocked in {sto_name}: {items}")

    # Dispelling Screen absorbs Lesser Breach and uses 3s linger
    sp510_fx = g_eeex.spl("SPWI510")["abilities"][0]["effects"]
    check(any(e["opcode"] == 206 and e["resource"] == "CBMLBRB" for e in sp510_fx),
          "SPWI510 missing op206 CBMLBRB")
    cbh_fx = g_eeex.spl("CBHDSRM")["abilities"][0]["effects"]
    check(any(e["opcode"] == 146 and e["duration"] == 3 and e["resource"] == "SPWI513C" for e in cbh_fx),
          "CBHDSRM missing 3s linger on SPWI513C")

    # LICH.ITM keeps L1-4 op102 (blocks Lesser Breach!) & real op101 immunities, removes p1=5 & preserves Breach
    lich = _parse_itm(ie.Game(g_eeex.root).get("LICH", "ITM"))
    op102_lvls = sorted(e["p1"] for e in lich["equipped"] if e["opcode"] == 102)
    check(op102_lvls == [1, 2, 3, 4], f"LICH.ITM op102 levels mismatch: {op102_lvls}")
    check(not any(e["opcode"] == 206 and e["resource"] == "SPWI513" for e in lich["equipped"]),
          "LICH.ITM still has op206 SPWI513")
    check(any(e["opcode"] == 101 and e["p2"] == 55 for e in lich["equipped"]),
          "LICH.ITM lost unrelated op101 slay immunity")

    uout = g_eeex.uninstall()
    check("SUCCESSFULLY REMOVED" in uout, f"EEex uninstall failed:\n{uout}")
    check(not lua_path.exists(), "M_CBMDIS.lua left behind after uninstall")

    # 2. Without EEex and with INI group_dispel_system = 0: classic op58 / op230 fallbacks
    for label, ov, ini_lines in (
        ("no_eeex", stores, []),
        ("ini_disabled", {**EEEX_LUA, **stores}, ["[toggles]", "group_dispel_system = 0"]),
    ):
        g_fb = fg.FakeGame(work / label, weidu, tlk=fx.tlk(), biff=_base_dispel_biff(), override=ov)
        if ini_lines:
            (Path(g_fb.root) / "chriz-bg-magic.ini").write_text("\n".join(ini_lines) + "\n", encoding="utf-8")
        fb_out = g_fb.install()
        check(fg.installed_ok(fb_out) and not fg.with_warnings(fb_out), f"{label} install failed:\n{fb_out}")
        check(not (Path(g_fb.root) / "override" / "M_CBMDIS.lua").exists(),
              f"{label}: M_CBMDIS.lua must not be installed")
        for res in ("SPWI302", "SPCL231", "SPIN112"):
            fb_fx = g_fb.spl(res)["abilities"][0]["effects"]
            check(any(e["opcode"] == 58 for e in fb_fx) and not any(e["opcode"] == 402 for e in fb_fx),
                  f"{label}: {res} should use op58 fallback")
        fb_inq = g_fb.spl("SPCL231")
        check([e["p1"] for e in fb_inq["abilities"][29]["effects"] if e["opcode"] == 58] == [45],
              f"{label}: SPCL231 lvl 30 fallback p1 != 45")
        fb_arow = _parse_itm(ie.Game(g_fb.root).get("AROW07", "ITM"))
        check(fb_arow["price"] == 400, f"{label}: AROW07 price != 400")
        op230_p2 = sorted(e["p2"] for e in fb_arow["abilities"][0] if e["opcode"] == 230)
        check(len(op230_p2) == 2 and not any(e["opcode"] == 402 for e in fb_arow["abilities"][0]),
              f"{label}: AROW07 should use 2x op230 fallback: {fb_arow['abilities'][0]}")
        fb_lb = g_fb.spl("CBMLBRB")["abilities"][0]["effects"]
        check(any(e["opcode"] == 230 and e["power"] == 3 for e in fb_lb)
              and not any(e["opcode"] == 402 for e in fb_lb),
              f"{label}: CBMLBRB should use op230 fallback")

    # 3. INI toggle new_lesser_breach = 0 omits WIZARD_CBMAGIC_LESSER_BREACH & store scroll
    g_nolb = fg.FakeGame(work / "no_lb", weidu, tlk=fx.tlk(), biff=_base_dispel_biff(), override={**EEEX_LUA, **stores})
    (Path(g_nolb.root) / "chriz-bg-magic.ini").write_text("[toggles]\nnew_lesser_breach = 0\n", encoding="utf-8")
    nolb_out = g_nolb.install()
    check(fg.installed_ok(nolb_out) and not fg.with_warnings(nolb_out), f"no_lb install failed:\n{nolb_out}")
    check("WIZARD_CBMAGIC_LESSER_BREACH" not in _ids_map(g_nolb),
          "WIZARD_CBMAGIC_LESSER_BREACH added despite new_lesser_breach = 0")
    check("CBMSLBR" not in _store_items(ie.Game(g_nolb.root).get("STO0703", "STO")),
          "CBMSLBR stocked despite new_lesser_breach = 0")
