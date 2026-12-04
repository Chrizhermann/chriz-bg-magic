"""Tests for leveled spell audio, Grease/Web sound fixes, and EEex op174 deduplication."""
import importlib
import math
import os
import re
import struct
import subprocess
from pathlib import Path

import fakegame as fg
import fixtures as fx
import ie
from harness import check, test
from test_resources import definitions

REPO_ROOT = Path(__file__).resolve().parent.parent
LAB_EXE = Path(os.environ.get("BG_BALDUR_EXE") or (Path.home() / "CEBG-Tests" / "Magic-Lab-20261104" / "bg2ee" / "Baldur.exe"))

SILENT_WAVS = ("are_m01.wav", "eff_m31b.wav", "are_m03.wav", "eff_m19.wav", "are_p01.wav")
MASTERED_WAVS = (
    "cbmgrfir.wav", "eff_m31a.wav", "cbmgrhit.wav", "cbmgrslp.wav", "cbmwebht.wav", "cbmwebst.wav",
    "misc_04a.wav", "misc_06b.wav", "eff_e07.wav", "eff_m03.wav", "eff_p92.wav", "eff_p88.wav",
    "tra_09.wav", "eff_m37.wav", "eff_m07.wav", "eff_m35.wav", "eff_p19.wav", "eff_m11a.wav",
    "tra_04c.wav", "cas_p04.wav", "eff_m01.wav", "eff_e06.wav", "eff_e05.wav", "eff_p02.wav",
)


def _decode_metrics(wav_path: Path) -> tuple[float, float, int]:
    raw = wav_path.read_bytes()
    check(raw[:4] == b"OggS", f"{wav_path.name}: expected OggS header, got {raw[:4]!r}")
    pcm = subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", "pipe:0", "-f", "s16le", "-ac", "1", "-ar", "22050", "pipe:1"],
        input=raw,
        capture_output=True,
        check=True,
    ).stdout
    ns = len(pcm) // 2
    check(ns > 0, f"{wav_path.name}: decoded empty PCM")
    samples = struct.unpack(f"<{ns}h", pcm)
    peak = max(abs(x) for x in samples) / 32768.0
    rms = math.sqrt(sum((x / 32768.0) ** 2 for x in samples) / ns)
    clipped = sum(1 for x in samples if abs(x) >= 32760)
    peak_db = 20.0 * math.log10(peak) if peak > 0 else -120.0
    rms_db = 20.0 * math.log10(rms) if rms > 0 else -120.0
    return rms_db, peak_db, clipped


@test
def sound_assets_and_spell_wiring(work, weidu):
    files_dir = fg.MOD / "files"
    for name in SILENT_WAVS:
        rms_db, peak_db, clipped = _decode_metrics(files_dir / name)
        check(peak_db < -70.0 and clipped == 0, f"{name}: expected silence, got peak={peak_db:.1f} dBFS")

    for name in MASTERED_WAVS:
        rms_db, peak_db, clipped = _decode_metrics(files_dir / name)
        check(clipped == 0, f"{name}: has {clipped} clipped samples")
        check(peak_db <= -5.5, f"{name}: peak {peak_db:.1f} dBFS exceeds -5.5 dBFS")
        check(rms_db <= -20.5, f"{name}: rms {rms_db:.1f} dBFS exceeds -20.5 dBFS")

    # Projectiles
    for lvl in range(1, 21):
        pro = (fg.MOD / "pro" / f"cbmgr{lvl:02d}.pro").read_bytes()
        check(pro[0x10:0x18] == b"CBMGRFIR" and pro[0x18:0x20] == b"CBMGRHIT",
              f"cbmgr{lvl:02d}.pro: wrong fire/hit sound")
    grease_pro = (files_dir / "grease.pro").read_bytes()
    check(len(grease_pro) == 768 and grease_pro[0x10:0x18] == b"CBMGRFIR" and grease_pro[0x18:0x20] == b"CBMGRHIT",
          "files/grease.pro: wrong fire/hit sound")
    web_pro = (files_dir / "web.pro").read_bytes()
    check(len(web_pro) == 768 and web_pro[0x10:0x18] == b"TRA_47\x00\x00" and web_pro[0x18:0x20] == b"CBMWEBHT",
          "files/web.pro: wrong fire/hit sound")

    # Transition-only victim sounds in defs/
    defs = definitions()
    check([(e["opcode"], e["target"], e["timing"], e["resource"]) for e in defs["cbhgrsl.spl"]["abilities"][0]["effects"]]
          == [(174, 2, 1, "CBMGRSLP")], "cbhgrsl helper effects")
    check([(e["opcode"], e["target"], e["timing"], e["resource"]) for e in defs["cbhwebs.spl"]["abilities"][0]["effects"]]
          == [(174, 2, 1, "CBMWEBST")], "cbhwebs helper effects")

    for ab in defs["spwi101.spl"]["abilities"]:
        fx_list = ab["effects"]
        i326 = [i for i, e in enumerate(fx_list) if e["opcode"] == 326 and e["resource"] == "CBHGRSL"]
        i321 = [i for i, e in enumerate(fx_list) if e["opcode"] == 321 and e["resource"] == "SPWI101"]
        i328 = [i for i, e in enumerate(fx_list) if e["opcode"] == 328 and e["p2"] == {"state": "CBM_GREASED"}]
        check(len(i326) == 1 and len(i321) == 1 and len(i328) == 1 and i326[0] < i321[0] < i328[0],
              "spwi101.spl: CBM_GREASED transition order")
        check(fx_list[i326[0]]["p1"] == {"state": "CBM_GREASED"} and fx_list[i326[0]]["p2"] == 111
              and fx_list[i326[0]]["save"] == 2 and fx_list[i326[0]]["bonus"] == 2,
              "spwi101.spl: op326 params")
        check(fx_list[i328[0]]["duration"] == 8 and fx_list[i328[0]]["special"] == 1
              and fx_list[i328[0]]["save"] == 2 and fx_list[i328[0]]["bonus"] == 2,
              "spwi101.spl: op328 params")

    w_fx = defs["spwi215.spl"]["abilities"][0]["effects"]
    check(not any(e["opcode"] == 174 for e in w_fx), "spwi215.spl: direct op174 removed")
    w326 = [e for e in w_fx if e["opcode"] == 326 and e["resource"] == "CBHWEBS"]
    w328 = [e for e in w_fx if e["opcode"] == 328 and e["p2"] == {"state": "CBM_WEBBED"}]
    check(len(w326) == 1 and w326[0]["p1"] == {"state": "CBM_WEBBED"} and w326[0]["p2"] == 111
          and w326[0]["save"] == 2 and w326[0]["bonus"] == -2, "spwi215.spl: op326 params")
    check(len(w328) == 1 and w328[0]["duration"] == 7 and w328[0]["special"] == 1
          and w328[0]["save"] == 2 and w328[0]["bonus"] == -2, "spwi215.spl: op328 params")


@test
def sound_eeex_hook_and_weidu_install(work, weidu):
    sound_src = (fg.MOD / "lua" / "M_CBMSND.lua").read_text(encoding="utf-8")
    suite = (Path(__file__).parent / "sound_runtime.lua").read_text(encoding="utf-8")

    for implementation in ("lupa.lua53", "lupa.luajit21"):
        runtime = importlib.import_module(implementation).LuaRuntime()
        count = runtime.execute(suite)(sound_src)
        check(count >= 10, f"{implementation}: only {count} sound Lua checks ran")

    # Verify CBMSND.db wildcard pattern matches exactly once in .text of 2.7.3.0 Baldur.exe
    db_lines = (fg.MOD / "eeex" / "CBMSND.db").read_text(encoding="utf-8").splitlines()
    pat_line = next(line.split("=", 1)[1].strip() for line in db_lines if line.startswith("Pattern="))
    op_line = next(line.split("=", 1)[1].strip() for line in db_lines if line.startswith("Operations="))
    check(op_line == "ADD 16", f"CBMSND.db unexpected Operations: {op_line!r}")

    if LAB_EXE.is_file():
        exe = LAB_EXE.read_bytes()
        pe_off = struct.unpack_from("<I", exe, 0x3c)[0]
        opt_sz = struct.unpack_from("<H", exe, pe_off + 20)[0]
        sec_off = pe_off + 24 + opt_sz
        _, vsz, _, rsz, ptr = struct.unpack_from("<8sIIII", exe, sec_off)
        text = exe[ptr:ptr + min(vsz, rsz)]
        parts = [re.escape(bytes.fromhex(tok)) if tok != "????????" else b"...."
                 for tok in re.findall(r"\?\?\?\?\?\?\?\?|[0-9A-Fa-f]{2}", pat_line)]
        matches = list(re.finditer(b"".join(parts), text, re.DOTALL))
        check(len(matches) == 1, f"CBMSND.db matched {len(matches)} times in .text (expected 1)")
        check(text[matches[0].start() + 16] == 0xE8, "CBMSND.db offset +16 is not CALL (0xE8)")

    # Full WeiDU install, idempotence, and clean uninstall with and without EEex
    g_eeex = fg.FakeGame(work / "eeex", weidu, tlk=fx.tlk(), biff=fx.game(),
                         override={"M___EEex.lua": b"-- synthetic EEex bootstrap\n"})
    (Path(g_eeex.root) / "EEex_scripts" / "extra_pattern_dbs").mkdir(parents=True)
    before_eeex = g_eeex.tree()
    check(fg.installed_ok(g_eeex.install()), "install with EEex failed")
    check((Path(g_eeex.root) / "override" / "M_CBMSND.lua").is_file(), "M_CBMSND.lua installed")
    check((Path(g_eeex.root) / "EEex_scripts" / "extra_pattern_dbs" / "CBMSND.db").is_file(), "CBMSND.db installed")
    after_first = g_eeex.tree()
    check(fg.installed_ok(g_eeex.install()), "reinstall with EEex failed")
    check(g_eeex.tree() == after_first, "reinstall with EEex not idempotent")
    check("SUCCESSFULLY REMOVED" in g_eeex.uninstall(), "uninstall with EEex failed")
    check(g_eeex.tree() == before_eeex, "uninstall with EEex left files behind")

    g_no = fg.FakeGame(work / "no_eeex", weidu, tlk=fx.tlk(), biff=fx.game())
    before_no = g_no.tree()
    check(fg.installed_ok(g_no.install()), "install without EEex failed")
    check(not (Path(g_no.root) / "override" / "M_CBMSND.lua").exists(), "M_CBMSND.lua omitted without EEex")
    check((Path(g_no.root) / "override" / "are_m01.wav").is_file(), "leveled wavs installed without EEex")
    check("SUCCESSFULLY REMOVED" in g_no.uninstall(), "uninstall without EEex failed")
    check(g_no.tree() == before_no, "uninstall without EEex left files behind")
