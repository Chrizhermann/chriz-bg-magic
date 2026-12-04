"""Offline WeiDU and Lua tests for Packages B4, B5, and B6:
- B4: Improved Haste Option B (+2 APR primary target + +1 APR 15-ft. ally aura, Free Action immunity strip)
- B5a: Level-9 Spell Immunity (cbmsim9, cbmsim9.2da -> CBMSI90..97, CBMSIS9 in stores)
- B5b: Scroll-unlocked Innates/HLAs (M_CBMSCR.lua, HIDESPL, BGEE.LUA, LU*.2DA, WISH25.DLG, SPWISH16)
- B6: Celestials Phase 1 (shared CBMCELASK, 2 turns, cbmdevht.wav, rings, weapons, spellbooks)
"""
from __future__ import annotations

import importlib
import json
import struct
import wave
from pathlib import Path

import fakegame as fg
import fixtures as fx
import ie
from harness import check, test

EEEX_LUA = {"M___EEex.lua": b"-- synthetic EEex bootstrap\n"}


def _fx(opcode, **kw):
    return {**ie.FX_DEFAULTS, "opcode": opcode, **kw}


def _scroll_itm(resref, target=5, cast_level=10, desc=1):
    return ie.make_itm(
        [
            [_fx(146, target=target, p1=cast_level, p2=0, timing=1, resource=resref)],
            [_fx(147, target=1, p1=1, timing=1, resource=resref)],
        ],
        item_type=11,
        desc=desc,
        desc_unid=desc,
    )


def _empty_sto():
    head = bytearray(0x9C)
    head[:8] = b"STORV1.0"
    for off in (0x2C, 0x34, 0x4C, 0x70):
        struct.pack_into("<I", head, off, 0x9C)
    return bytes(head)


def _store_items(data):
    sale_off, sale_cnt = struct.unpack_from("<II", data, 0x34)
    return [
        data[sale_off + i * 28 : sale_off + i * 28 + 8].split(b"\0", 1)[0].decode("ascii").upper()
        for i in range(sale_cnt)
    ]


def _make_wish25_dlg():
    actions = [
        b"//SetupWishObject(LastTalkedToBy,1)",
        b"SetupWish(4,1)",
        b"SetupWish(3,1)",
        b"SetupWish(2,1)",
        b"SetupWish(1,1)",
    ]
    off_act = 0x34
    table_size = len(actions) * 8
    str_start = off_act + table_size
    blob = bytearray(str_start)
    blob[:8] = b"DLG V1.0"
    struct.pack_into("<11I", blob, 8, 0, off_act, 0, off_act, off_act, 0, off_act, 0, off_act, len(actions), 0)
    pos = str_start
    for i, act in enumerate(actions):
        struct.pack_into("<II", blob, off_act + i * 8, pos, len(act))
        pos += len(act)
    return bytes(blob) + b"".join(actions)


def _make_hidespl():
    return b"2DA V1.0\r\n0\r\n           IS_HIDDEN  IS_FINAL   IS_REMOVED\r\nSPWI966    1          0          0\r\n"


def _make_lu_table():
    lines = [
        "2DA V1.0",
        "*",
        "        ABILITY       ICON        STRREF    MIN_LEV   MAX_LEVEL  NUM_ALLOWED  PREREQUISITE EXCLUDED_BY   ALIGNMENT_RESTRICT",
        "1       GA_SPWI921     *          *         1         99         1            *            *             *",
        "2       *              *          *         *         *          *            *            *             *",
        "3       *              *          *         *         *          *            *            *             *",
    ]
    return "\r\n".join(lines).encode("latin-1") + b"\r\n"


@test
def endgame_b4_improved_haste_and_b5a_spell_immunity(work, weidu):
    defs = {p.stem.lower(): json.loads(p.read_text(encoding="utf-8")) for p in (fg.REPO / "defs").glob("*.json")}
    ih = defs["spwi613.spl"]
    au = defs["cbhi613a.spl"]
    check(len(au["abilities"]) == 9 and [a["min_level"] for a in au["abilities"]] == [1, 13, 14, 15, 16, 17, 18, 19, 20],
          "CBHI613A level breaks mismatch")
    for idx, (ab, aab) in enumerate(zip(ih["abilities"], au["abilities"])):
        check(ab["target"] == 1 and ab["projectile"] == 1, f"SPWI613 ab[{idx}] should be single-target (target=1, proj=1)")
        check(aab["target"] == 4 and aab["projectile"] == 158, f"CBHI613A ab[{idx}] should use 15-ft. ally aura (target=4, proj=158)")
        ops = {e["opcode"] for e in ab["effects"]} | {e["opcode"] for e in aab["effects"]}
        check(ops.isdisjoint({0, 36, 54}), f"Improved Haste ab[{idx}] kept THAC0/AC/Breath buff")
        op1 = [e for e in ab["effects"] if e["opcode"] == 1]
        aop1 = [e for e in aab["effects"] if e["opcode"] == 1]
        check(len(op1) == 1 and op1[0]["p1"] == 2 and op1[0]["special"] == 2 and op1[0]["resource"] == "CBTAPR",
              f"SPWI613 ab[{idx}] should grant +2 APR: {op1}")
        check(len(aop1) == 1 and aop1[0]["p1"] == 1 and aop1[0]["special"] == 1 and aop1[0]["resource"] == "CBTAPR",
              f"CBHI613A ab[{idx}] should grant +1 APR: {aop1}")
        check(any(e["opcode"] == 321 and e["resource"] == "CBHI613A" for e in ab["effects"]),
              f"SPWI613 ab[{idx}] missing op321 CBHI613A upgrade")
        check(any(e["opcode"] == 206 and e["p1"] == -1 and e["resource"] == "CBHI613A" for e in ab["effects"]),
              f"SPWI613 ab[{idx}] missing op206 CBHI613A primary guard")
        check(any(e["opcode"] == 146 and e["resource"] == "CBHI613A" for e in ab["effects"]),
              f"SPWI613 ab[{idx}] missing op146 CBHI613A")

    # Free Action items: droppable RING09 & SPER12 have op206 SPWI613 stripped while keeping SPWI305;
    # non-droppable boss ring HOLDRING keeps op206 SPWI613.
    def _equipped_itm(effects, flags=0x6C, item_type=10):
        head = bytearray(0x72)
        head[0:8] = b"ITM V1  "
        struct.pack_into("<ii", head, 0x08, -1, -1)
        struct.pack_into("<IH", head, 0x18, flags, item_type)
        struct.pack_into("<ii", head, 0x50, -1, -1)
        struct.pack_into("<IHIHH", head, 0x64, 0x72, 0, 0x72, 0, len(effects))
        return bytes(head) + b"".join(ie.pack_fx(**fx) for fx in effects)

    eq_fx = [
        _fx(206, target=1, timing=2, resource="SPWI305"),
        _fx(206, target=1, timing=2, resource="SPWI613"),
    ]
    ring09 = _equipped_itm(eq_fx, flags=0x6C)
    holdring = _equipped_itm(eq_fx, flags=0x68)
    potn45_raw = bytearray(ie.make_itm(
        [[
            _fx(101, target=1, p2=16, timing=0, duration=300),
            _fx(206, target=1, timing=0, duration=300, resource="SPWI613"),
        ]],
        item_type=9,
    ))
    struct.pack_into("<I", potn45_raw, 0x18, 0x6C)

    biff = fx.game(**{
        "HIDESPL_2DA": _make_hidespl(),
        "RING09_ITM": ring09,
        "SPER12_ITM": ring09,
        "HOLDRING_ITM": holdring,
        "POTN45_ITM": bytes(potn45_raw),
    })
    stores = {"RIBALD3.STO": _empty_sto(), "25SPELL.STO": _empty_sto()}
    g = fg.FakeGame(work / "si9", weidu, tlk=fx.tlk(), biff=biff, override={**EEEX_LUA, **stores})
    out = g.install()
    check(fg.installed_ok(out) and not fg.with_warnings(out), out)

    # Check SCRL7Q Ability 0 uses target 1 + op146, and CBHI613A landed cleanly
    sc7q = g.file("override/scrl7q.itm")
    ab_off = struct.unpack_from("<I", sc7q, 0x64)[0]
    fx_off = struct.unpack_from("<I", sc7q, 0x6A)[0]
    check(sc7q[ab_off + 0x0C] == 1, f"SCRL7Q ab0 target should be 1, got {sc7q[ab_off + 0x0C]}")
    sc7q_fx = ie.unpack_fx(sc7q, fx_off + struct.unpack_from("<H", sc7q, ab_off + 0x20)[0] * 48)
    check(sc7q_fx["opcode"] == 146 and sc7q_fx["target"] == 2 and sc7q_fx["resource"].upper() == "SPWI613",
          f"SCRL7Q ab0 fx mismatch: {sc7q_fx}")
    check(g.file("override/cbhi613a.spl") is not None, "cbhi613a.spl missing in override")

    # Verify droppable Free Action items had SPWI613 op206 stripped while preserving SPWI305 + HOLDRING
    def _eq_res(itm_name):
        raw = g.file(f"override/{itm_name}")
        fo = struct.unpack_from("<I", raw, 0x6A)[0]
        first, cnt = struct.unpack_from("<HH", raw, 0x6E)
        return [ie.unpack_fx(raw, fo + (first + i) * 48)["resource"].upper() for i in range(cnt)]

    for drop_itm in ("ring09.itm", "sper12.itm"):
        eq = _eq_res(drop_itm)
        check("SPWI613" not in eq and "SPWI305" in eq, f"{drop_itm} should keep SPWI305 and strip SPWI613: {eq}")
    potn45 = g.file("override/potn45.itm")
    p_ao, = struct.unpack_from("<I", potn45, 0x64)
    p_fo, = struct.unpack_from("<I", potn45, 0x6A)
    p_cnt, p_first = struct.unpack_from("<HH", potn45, p_ao + 0x1E)
    p_fx = [ie.unpack_fx(potn45, p_fo + (p_first + i) * 48) for i in range(p_cnt)]
    check(any(e["opcode"] == 101 and e["p2"] == 16 for e in p_fx), f"potn45.itm lost op101(p2=16): {p_fx}")
    check(not any(e["opcode"] == 206 and e["resource"].upper() == "SPWI613" for e in p_fx),
          f"potn45.itm kept ability-header op206 SPWI613: {p_fx}")
    check(g.file("override/holdring.itm") is None or "SPWI613" in _eq_res("holdring.itm"),
          "Non-droppable HOLDRING should remain untouched")

    # WIZARD_CBMAGIC_SPELL_IMMUNITY added at Level 9
    spell_ids = ie.Game(g.root).get("SPELL", "IDS").decode("latin-1")
    si_line = [ln for ln in spell_ids.splitlines() if "WIZARD_CBMAGIC_SPELL_IMMUNITY" in ln]
    check(len(si_line) == 1, f"WIZARD_CBMAGIC_SPELL_IMMUNITY missing in SPELL.IDS: {si_line}")
    si_num = int(si_line[0].split()[0])
    si_res = f"SPWI{si_num % 1000:03d}"
    check(g.spl(si_res)["level"] == 9, f"{si_res} not Level 9")
    check((g.root / "override" / "cbmsim9.2da").is_file(), "cbmsim9.2da missing in override")
    for s in range(8):
        sub = g.spl(f"CBMSI9{s}")
        check(sub["level"] == 9 and sub["abilities"][0]["effects"][0]["opcode"] == 321,
              f"CBMSI9{s} missing Level 9 or op321 self-refresh")
        check([a["min_level"] for a in sub["abilities"]] == [1, 19, 20], f"CBMSI9{s} level headers mismatch")
        check({a["effects"][1]["duration"] for a in sub["abilities"]} == {108, 114, 120},
              f"CBMSI9{s} durations mismatch")

    check("CBMSIS9" in _store_items((g.root / "override" / "RIBALD3.STO").read_bytes()), "CBMSIS9 not in RIBALD3.STO")
    check("CBMSIS9" in _store_items((g.root / "override" / "25SPELL.STO").read_bytes()), "CBMSIS9 not in 25SPELL.STO")
    hidespl = (g.root / "override" / "HIDESPL.2DA").read_text(encoding="latin-1")
    for s in range(8):
        check(f"CBMSI9{s}" in hidespl, f"CBMSI9{s} missing in HIDESPL.2DA")
    check("Dispelling Screen, Spell Immunity" in g.tlk(g.spl("SPWI805")["desc"]), "SPWI805 missing Spell Immunity")
    check("Dispelling Screen, Spell Immunity" in g.tlk(g.spl("SPWI903")["desc"]), "SPWI903 missing Spell Immunity")


@test
def endgame_b5b_scroll_unlocks_wish_and_lua_runtime(work, weidu):
    biff_extras = {
        "HIDESPL_2DA": _make_hidespl(),
        "LUMA0_2DA": _make_lu_table(),
        "LUSO0_2DA": _make_lu_table(),
        "SPWI420_SPL": ie.make_spl(1, 4, [{"target": 5, "casting_time": 9, "effects": [_fx(257, target=1, p1=2, p2=2)]}]),
        "SPWI420D_SPL": ie.make_spl(4, 1, [{"target": 1, "location": 4, "effects": [_fx(258, target=1, resource="spwi420")]}]),
        "SPWI420P_SPL": ie.make_spl(4, 1, [{"target": 4, "location": 4, "effects": [_fx(260, target=1, resource="SPWI420")]}]),
        "SPWI617_SPL": ie.make_spl(1, 6, [{"target": 5, "casting_time": 9, "effects": [_fx(234, target=1, p1=4, p2=65537)]}]),
        "SPWI710_SPL": ie.make_spl(1, 7, [{"target": 5, "casting_time": 9, "effects": [_fx(257, target=1, p1=4, p2=3)]}]),
        "SPWI710D_SPL": ie.make_spl(4, 1, [{"target": 1, "location": 4, "effects": [_fx(258, target=1, resource="spwi710")]}]),
        "SPWI710P_SPL": ie.make_spl(4, 1, [{"target": 4, "location": 4, "effects": [_fx(260, target=1, resource="SPWI710")]}]),
        "SPWI809_SPL": ie.make_spl(1, 8, [{"target": 5, "casting_time": 9, "effects": [_fx(257, target=1, p1=6, p2=3)]}]),
        "SPWI809D_SPL": ie.make_spl(4, 1, [{"target": 1, "location": 4, "effects": [_fx(258, target=1, resource="spwi809")]}]),
        "SPWI809P_SPL": ie.make_spl(4, 1, [{"target": 4, "location": 4, "effects": [_fx(260, target=1, resource="SPWI809")]}]),
        "SPWI908_SPL": ie.make_spl(1, 9, [{"target": 5, "casting_time": 9, "effects": [_fx(234, target=1, p1=8, p2=3)]}]),
        "SPWI909_SPL": ie.make_spl(1, 9, [{"target": 5, "casting_time": 9, "effects": [_fx(231, target=1, timing=0, duration=36)]}]),
        "SPWI919_SPL": ie.make_spl(1, 9, [{"target": 5, "casting_time": 5, "effects": [_fx(177, target=1, p2=2, timing=0, duration=60, resource="WISH2")]}]),
        "SCRL6P_ITM": _scroll_itm("SPWI420", 10),
        "SCRL7U_ITM": _scroll_itm("SPWI617", 12),
        "SCRL8L_ITM": _scroll_itm("SPWI710", 14),
        "SCRL9D_ITM": _scroll_itm("SPWI809", 16),
        "SCRL9Q_ITM": _scroll_itm("SPWI908", 18),
        "SCRL9R_ITM": _scroll_itm("SPWI909", 18),
        "SCRLB4_ITM": _scroll_itm("SPWI919", 18),
    }
    bgee_lua = b"mageBookStrings = {\r\n\tSPWI420 = {tip = 1},\r\n\tSPWI617 = {tip = 2},\r\n\tSPWI710 = {tip = 3},\r\n\tSPWI809 = {tip = 4},\r\n\tSPWI908 = {tip = 5},\r\n}\r\n"

    g = fg.FakeGame(work / "eeex", weidu, tlk=fx.tlk(), biff=fx.game(**biff_extras), override={**EEEX_LUA, "BGEE.LUA": bgee_lua, "WISH25.DLG": _make_wish25_dlg()})
    before = g.tree()
    out = g.install()
    check(fg.installed_ok(out) and not fg.with_warnings(out), out)

    hidespl = (g.root / "override" / "HIDESPL.2DA").read_text(encoding="latin-1")
    for res in ("SPWI420", "SPWI617", "SPWI710", "SPWI809", "SPWI908", "SPWI909", "SPWI919"):
        check(res in hidespl, f"{res} not hidden in HIDESPL.2DA")

    # Innates + helper spells created cleanly
    for inn in ("CBMI420", "CBMI420D", "CBMI420P", "CBMI617", "CBMI710", "CBMI710D", "CBMI710P",
                "CBMI809", "CBMI809D", "CBMI809P", "CBMI908", "CBMHTSTP", "CBMHWISH", "CBMTHLA", "CBMWHLA"):
        check(g.file(f"override/{inn}.spl") is not None, f"Missing innate/HLA {inn}.spl")
        check(ie.parse_spl(g.file(f"override/{inn}.spl"))["type"] == 4, f"{inn}.spl is not Innate type 4")
    for wh in ("CBMI617W", "CBMI908W"):
        check(ie.parse_spl(g.file(f"override/{wh}.spl"))["type"] == 1, f"{wh}.spl is not Wizard type 1")
    check(any(e["resource"] == "CBMI420" for e in g.spl("CBMI420D")["abilities"][0]["effects"]), "CBMI420D self-ref mismatch")

    # Scrolls: Ability 0 -> CBMS<key>, Ability 1 still teaches SPWI<key>, prominent Unlock: header on all 7 scrolls
    for scrl, key, spl in (("SCRL6P", "420", "SPWI420"), ("SCRL7U", "617", "SPWI617"), ("SCRL8L", "710", "SPWI710"),
                           ("SCRL9D", "809", "SPWI809"), ("SCRL9Q", "908", "SPWI908"), ("SCRL9R", "909", "SPWI909"), ("SCRLB4", "919", "SPWI919")):
        raw = g.file(f"override/{scrl}.itm")
        ab_off, = struct.unpack_from("<I", raw, 0x64)
        fx_off, = struct.unpack_from("<I", raw, 0x6A)
        ab0 = [ie.unpack_fx(raw, fx_off + struct.unpack_from("<H", raw, ab_off + 0x20)[0] * 48)]
        ab1 = [ie.unpack_fx(raw, fx_off + struct.unpack_from("<H", raw, ab_off + 0x38 + 0x20)[0] * 48)]
        check(ab0[0]["opcode"] == 146 and ab0[0]["resource"] == f"CBMS{key}", f"{scrl} ab0 != CBMS{key}: {ab0[0]}")
        check(ab1[0]["opcode"] == 147 and ab1[0]["resource"] == spl, f"{scrl} ab1 != op147 {spl}: {ab1[0]}")
        desc = g.tlk(struct.unpack_from("<i", raw, 0x54)[0])
        check("Unlock: 1/rest Special Ability" in desc.split("\n\n")[1], f"{scrl} missing top Unlock: line in stat block")

    # LU*.2DA passive HLAs inserted cleanly
    for lu in ("LUMA0.2DA", "LUSO0.2DA"):
        lu_txt = (g.root / "override" / lu).read_text(encoding="latin-1")
        check("AP_CBMTHLA" in lu_txt and "AP_CBMWHLA" in lu_txt, f"{lu} missing AP_CBMTHLA/AP_CBMWHLA")

    # BGEE.LUA registered CBMI* strings outside the table constructor so mageBookStrings is already populated
    bgee_after = (g.root / "override" / "BGEE.LUA").read_text(encoding="utf-8")
    for k in ("CBMI420", "CBMI617W", "CBMI710", "CBMI809", "CBMI908W"):
        check(f"mageBookStrings.{k} = mageBookStrings" in bgee_after, f"BGEE.LUA missing top-level {k}")

    # WISH25.DLG calls CBMWSHP1..4
    wish_dlg = (g.root / "override" / "WISH25.DLG").read_bytes()
    for n in range(1, 5):
        check(f'ApplySpellRES("CBMWSHP{n}",LastTalkedToBy)'.encode("ascii") in wish_dlg, f"WISH25 missing CBMWSHP{n}")

    # SPWISH16 hooks CBMWSHB before op316 and CBMWSHA after op316
    w16_fx = g.spl("SPWISH16")["abilities"][0]["effects"]
    check(w16_fx[0]["opcode"] == 402 and w16_fx[0]["resource"] == "CBMWSHB", "SPWISH16 missing leading CBMWSHB")
    check(w16_fx[-1]["opcode"] == 402 and w16_fx[-1]["resource"] == "CBMWSHA" and w16_fx[-1]["timing"] == 10 and w16_fx[-1]["duration"] == 2,
          f"SPWISH16 trailing CBMWSHA mismatch: {w16_fx[-1]}")

    # Run installed M_CBMSCR.lua under BOTH Lua 5.3 and LuaJIT 2.1
    lua_src = (g.root / "override" / "M_CBMSCR.lua").read_text(encoding="utf-8")
    suite = (Path(__file__).parent / "arcane_unlocks_runtime.lua").read_text(encoding="utf-8")
    for impl in ("lupa.lua53", "lupa.luajit21"):
        cnt = importlib.import_module(impl).LuaRuntime().execute(suite)(lua_src)
        check(cnt >= 25, f"{impl}: expected >= 25 checks, ran {cnt}")

    # Idempotent reinstall & byte-exact uninstall
    installed = g.tree()
    out2 = g.install()
    check(fg.installed_ok(out2) and g.tree() == installed, "Second install changed files")
    out_u = g.uninstall()
    check("SUCCESSFULLY REMOVED" in out_u and g.tree() == before, "Uninstall did not restore original tree")


@test
def endgame_b6_celestials_sound_weapons_and_toggles(work, weidu):
    # 1. Custom impact sound WAV format & peak check (-3 dBFS, no clipping)
    wav_path = fg.MOD / "files" / "cbmdevht.wav"
    check(wav_path.is_file(), "Missing cbmdevht.wav")
    with wave.open(str(wav_path), "rb") as wf:
        check((wf.getnchannels(), wf.getsampwidth(), wf.getframerate()) == (1, 2, 22050),
              "cbmdevht.wav must be 22050 Hz 16-bit mono PCM")
        frames = wf.readframes(wf.getnframes())
    samples = struct.unpack(f"<{len(frames) // 2}h", frames)
    peak = max(abs(x) for x in samples) / 32767.0
    check(0.55 <= peak <= 0.75, f"cbmdevht.wav peak {peak:.3f} outside safe -3 dBFS range")

    # 2. Deva vs Planetar spellbook exclusivity
    defs = {p.stem.lower(): json.loads(p.read_text(encoding="utf-8")) for p in (fg.REPO / "defs").glob("*.json")}
    for deva_cre in ("cbmdevag.cre", "cbmdevae.cre"):
        known = {k for lvl in defs[deva_cre]["spells"] for k in lvl}
        check({"SPPR607", "SPPR713", "SPPR514", "SPPR417"}.issubset(known), f"{deva_cre} missing core healing/rescue spells")
    for plan_cre in ("cbmplang.cre", "cbmplane.cre"):
        known = {k for lvl in defs[plan_cre]["spells"] for k in lvl}
        check(known.isdisjoint({"SPPR607", "SPPR713", "SPPR504", "SPPR514", "SPPR502", "SPPR401", "SPPR315", "SPPR103", "SPPR417"}),
              f"{plan_cre} must not carry healing or restoration spells: {known}")
        check("SPPR725" in known, f"{plan_cre} missing Globe of Blades")

    # 3. group_dispel_system = 0 selects without-eeex Planetar Greatswords + fallback SPWISH16
    g_no_dispel = fg.FakeGame(work / "no_dispel", weidu, tlk=fx.tlk(), biff=fx.game(), override=EEEX_LUA)
    (g_no_dispel.root / "chriz-bg-magic.ini").write_text("[systems]\ngroup_dispel_system = 0\n", encoding="utf-8")
    out = g_no_dispel.install()
    check(fg.installed_ok(out) and not fg.with_warnings(out), out)
    pl_sw = g_no_dispel.file("override/cbmplngw.itm")
    ab_off, = struct.unpack_from("<I", pl_sw, 0x64)
    fx_off, = struct.unpack_from("<I", pl_sw, 0x6A)
    n, first = struct.unpack_from("<HH", pl_sw, ab_off + 0x1E)
    sw_fx = [ie.unpack_fx(pl_sw, fx_off + (first + i) * 48) for i in range(n)]
    check(any(e["opcode"] == 146 and e["resource"] == "CBHCFBM" for e in sw_fx),
          f"group_dispel_system=0 did not use without-eeex Greatsword: {sw_fx}")
    check(not any(e["opcode"] == 402 for e in sw_fx), "group_dispel_system=0 kept op402 CBMAROW on Planetar sword")
