#!/usr/bin/env python3
"""Production CLI contract & boundary test suite for tools/ies.cjs (33 real subprocess checks)."""

from __future__ import annotations

import json
import math
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "ies.cjs"
EX = ROOT / "examples"


def run_cli(args, cwd: Path = ROOT, stdin_bytes: bytes | None = None):
    proc = subprocess.run(
        ["node", str(CLI), *args],
        cwd=str(cwd),
        input=stdin_bytes,
        capture_output=True,
    )
    return (
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace"),
        proc.stderr.decode("utf-8", errors="replace"),
    )


def main() -> int:
    checks = 0

    # 1. --help exits 0 with schema and subcommands
    rc, out, _ = run_cli(["--help"])
    assert rc == 0 and "moonbit.ies.v1" in out and "--exclusive" in out and "render-html" in out
    checks += 1

    with tempfile.TemporaryDirectory(prefix="ies-cli-") as td:
        tdp = Path(td)

        # 2. inspect IES file
        rc, out, _ = run_cli(["inspect", str(EX / "roadway_asymmetric.ies")])
        assert rc == 0
        insp = json.loads(out)
        assert insp["ok"] is True and insp["schema"] == "moonbit.ies.v1"
        assert insp["format"] == "ies" and insp["is_absolute_photometry"] is True
        assert len(insp["canonical_sha256_hex"]) == 64
        checks += 1

        # 3. inspect native EULUMDAT file
        rc, out, _ = run_cli(["inspect", str(EX / "office_panel.ldt")])
        assert rc == 0
        insp_ldt = json.loads(out)
        assert insp_ldt["ok"] is True and insp_ldt["format"] == "ldt" and insp_ldt["mc"] == 24
        checks += 1

        # 4. inspect with --out --exclusive writes identical JSON
        insp_json = tdp / "inspect.json"
        rc, out, _ = run_cli(["inspect", "--out", str(insp_json), "--exclusive", str(EX / "isotropic_reference.ies")])
        assert rc == 0 and json.loads(insp_json.read_text(encoding="utf-8")) == json.loads(out)
        checks += 1

        # 5. --exclusive refuses overwrite on second run (exit 2)
        rc, _, err = run_cli(["inspect", "--out", str(insp_json), "--exclusive", str(EX / "isotropic_reference.ies")])
        assert rc == 2 and "exclusive publish" in err
        checks += 1

        # 6. convert IES -> LDT with --out --exclusive
        road_ldt = tdp / "roadway.ldt"
        rc, out, _ = run_cli(["convert", "--to", "ldt", "--out", str(road_ldt), "--exclusive", str(EX / "roadway_asymmetric.ies")])
        assert rc == 0 and road_ldt.is_file()
        conv1 = json.loads(out)
        assert conv1["ok"] is True and conv1["target_format"] == "ldt" and conv1["flux_rel_diff"] < 1e-11
        checks += 1

        # 7. convert LDT -> IES roundtrip
        road_back = tdp / "roadway_back.ies"
        rc, out, _ = run_cli(["convert", "--to", "ies", "--out", str(road_back), "--exclusive", str(road_ldt)])
        assert rc == 0 and road_back.is_file()
        assert json.loads(out)["target_format"] == "ies"
        checks += 1

        # 8. diff original IES vs IES->LDT->IES roundtrip passes within 1e-11 (exit 0)
        rc, out, _ = run_cli(["diff", "--max-rel-diff", "1e-11", "--max-flux-diff", "1e-11", str(EX / "roadway_asymmetric.ies"), str(road_back)])
        assert rc == 0
        d_rt = json.loads(out)
        assert d_rt["diff"]["within_tolerance"] is True and d_rt["diff"]["bug_changed"] is False
        checks += 1

        # 9. diff feet vs meters twin fixtures passes exact unit invariance (exit 0)
        rc, out, _ = run_cli(["diff", "--max-rel-diff", "1e-12", "--max-flux-diff", "1e-12", str(EX / "downlight_feet.ies"), str(EX / "downlight_meters.ies")])
        assert rc == 0 and json.loads(out)["diff"]["candela_max_abs_diff"] < 1e-12
        checks += 1

        # 10. diff distinct luminaires fails tolerance gate with exit 3
        rc, out, _ = run_cli(["diff", "--max-rel-diff", "0.01", str(EX / "isotropic_reference.ies"), str(EX / "lambertian_downlight.ies")])
        assert rc == 3 and json.loads(out)["diff"]["within_tolerance"] is False
        checks += 1

        # 11. flux analysis on isotropic fixture matches analytical 4*pi*100
        rc, out, _ = run_cli(["flux", str(EX / "isotropic_reference.ies")])
        assert rc == 0
        fl_iso = json.loads(out)["metrics"]
        assert abs(fl_iso["total_lumens"] - 4.0 * math.pi * 100.0) < 1e-11
        checks += 1

        # 12. flux analysis with --tilt on TILT=INCLUDE fixture scales exactly by 0.85 at 90 deg
        rc0, out0, _ = run_cli(["flux", "--tilt", "0", str(EX / "pendant_tilt_include.ies")])
        rc90, out90, _ = run_cli(["flux", "--tilt", "90", str(EX / "pendant_tilt_include.ies")])
        assert rc0 == 0 and rc90 == 0
        lm0 = json.loads(out0)["metrics"]["total_lumens"]
        lm90 = json.loads(out90)["metrics"]["total_lumens"]
        assert abs(lm90 / lm0 - 0.85) < 1e-11
        checks += 1

        # 13. illuminance grid computation
        rc, out, _ = run_cli(["illuminance", "--x-min", "0", "--x-max", "4", "--y-min", "0", "--y-max", "4", "--z-plane", "0", "--mount-z", "2", "--nx", "5", "--ny", "5", "--mf", "1.0", str(EX / "isotropic_reference.ies")])
        assert rc == 0
        grid = json.loads(out)["grid"]
        assert abs(grid["max_lux"] - 25.0) < 1e-11 and grid["uniformity_u0"] > 0.0
        checks += 1

        # 14. audit certified IES -> exit 0
        rc, out, _ = run_cli(["audit", str(EX / "lambertian_downlight.ies")])
        assert rc == 0 and json.loads(out)["audit"]["certified"] is True
        checks += 1

        # 15. audit certified native LDT -> exit 0
        rc, out, _ = run_cli(["audit", str(EX / "office_panel.ldt")])
        assert rc == 0 and json.loads(out)["audit"]["certified"] is True
        checks += 1

        # 16. audit failing minimum efficacy gate -> exit 3
        rc, out, _ = run_cli(["audit", "--min-efficacy", "500", str(EX / "lambertian_downlight.ies")])
        assert rc == 3 and json.loads(out)["audit"]["certified"] is False
        checks += 1

        # 17. audit zero-candela IES -> exit 3 (never swallows zero flux!)
        zero_ies = b"IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n0 0\n"
        rc, out, _ = run_cli(["audit", "--stdin"], stdin_bytes=zero_ies)
        assert rc == 3 and json.loads(out)["audit"]["certified"] is False
        checks += 1

        # 18. render-svg polar to --out --exclusive
        polar_svg = tdp / "polar.svg"
        rc, out, _ = run_cli(["render-svg", "--mode", "polar", "--out", str(polar_svg), "--exclusive", str(EX / "pendant_tilt_include.ies")])
        assert rc == 0 and polar_svg.is_file()
        svg_txt = polar_svg.read_text(encoding="utf-8")
        assert svg_txt.startswith("<svg ") and "AUDIT CERTIFIED" in svg_txt and "</svg>" in svg_txt
        checks += 1

        # 19. render-svg isolux to stdout
        rc, out, _ = run_cli(["render-svg", "--mode", "isolux", str(EX / "downlight_meters.ies")])
        assert rc == 0 and out.startswith("<svg ") and "E_avg=" in out and "</svg>" in out
        checks += 1

        # 20. render-html offline datasheet with --out --exclusive
        rep_html = tdp / "datasheet.html"
        rc, out, _ = run_cli(["render-html", "--out", str(rep_html), "--exclusive", str(EX / "roadway_asymmetric.ies")])
        assert rc == 0 and rep_html.is_file()
        html_txt = rep_html.read_text(encoding="utf-8")
        assert html_txt.startswith("<!DOCTYPE html>") and "IES TM-15 BUG Rating" in html_txt and "</html>" in html_txt
        checks += 1

        # 21. --stdin with UTF-8 BOM + CRLF succeeds cleanly
        bom_crlf = b"\xef\xbb\xbf" + (EX / "isotropic_reference.ies").read_bytes().replace(b"\n", b"\r\n")
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=bom_crlf)
        assert rc == 0 and json.loads(out)["ok"] is True
        checks += 1

        # 22. '-' alias for stdin works for convert to stdout
        rc, out, _ = run_cli(["convert", "--to", "ldt", "-"], stdin_bytes=(EX / "downlight_meters.ies").read_bytes())
        assert rc == 0 and "Recessed 2x4 Architectural Troffer" in out
        checks += 1

        # 23. UTF-16 LE BOM and UTF-16 BE BOM inputs decode identically to UTF-8 (0 flux drift)
        utf8_iso = (EX / "isotropic_reference.ies").read_text(encoding="utf-8")
        utf16_le = b"\xff\xfe" + utf8_iso.encode("utf-16-le")
        utf16_be = b"\xfe\xff" + utf8_iso.encode("utf-16-be")
        rc_le, out_le, _ = run_cli(["flux", "--stdin"], stdin_bytes=utf16_le)
        rc_be, out_be, _ = run_cli(["flux", "--stdin"], stdin_bytes=utf16_be)
        assert rc_le == 0 and rc_be == 0
        assert abs(json.loads(out_le)["metrics"]["total_lumens"] - 4.0 * math.pi * 100.0) < 1e-11
        assert abs(json.loads(out_be)["metrics"]["total_lumens"] - 4.0 * math.pi * 100.0) < 1e-11
        checks += 1

        # 24. invalid mid-stream UTF-8 byte sequence rejected with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"IESNA:LM-63-2002\n\xc3\x28\n")
        assert rc == 2 and "Invalid UTF-8" in err
        checks += 1

        # 25. unsupported external TILT=<filename> rejected with exit 2 and JSON diagnostic
        ext_tilt = b"IESNA:LM-63-2002\nTILT=vendor.tlt\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=ext_tilt)
        assert rc == 2 and json.loads(out)["ok"] is False and "UnsupportedExternalTilt" in out
        checks += 1

        # 26. negative candela rejected with exit 2 and 1-based line number
        neg_cd = b"IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 -1\n"
        rc, out, _ = run_cli(["flux", "--stdin"], stdin_bytes=neg_cd)
        assert rc == 2 and "NegativeCandela" in out
        checks += 1

        # 27. empty stdin rejected with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"")
        assert rc == 2 and "Empty input" in err
        checks += 1

        # 28. unknown option & missing --out for --exclusive rejected with exit 2
        rc_a, _, _ = run_cli(["inspect", "--unknown-flag", str(EX / "isotropic_reference.ies")])
        rc_b, _, _ = run_cli(["inspect", "--exclusive", str(EX / "isotropic_reference.ies")])
        assert rc_a == 2 and rc_b == 2
        checks += 1

        # 29. truncated odd-byte UTF-16 LE BOM input rejected fail-closed with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"\xff\xfeA")
        assert rc == 2 and "UTF-16" in err
        checks += 1

        # 30. lut subcommand generates WebGL/WebGPU spherical lookup table JSON
        rc, out, _ = run_cli(["lut", "--width", "24", "--height", "19", str(EX / "roadway_asymmetric.ies")])
        assert rc == 0
        lut_obj = json.loads(out)
        assert lut_obj["ok"] is True and lut_obj["lut"]["width"] == 24 and lut_obj["lut"]["height"] == 19
        assert len(lut_obj["lut"]["values"]) == 19 and len(lut_obj["lut"]["values"][0]) == 24
        assert lut_obj["lut"]["normalized"] is True
        checks += 1

        # 31. multi-luminaire rectangular array illuminance via --cols / --rows
        rc, out, _ = run_cli([
            "illuminance", "--x-min", "0", "--x-max", "6", "--y-min", "0", "--y-max", "6",
            "--z-plane", "0.75", "--mount-z", "2.8", "--nx", "7", "--ny", "7",
            "--cols", "2", "--rows", "2", "--mf", "0.85",
            str(EX / "downlight_meters.ies"),
        ])
        assert rc == 0
        arr_grid = json.loads(out)["grid"]
        assert arr_grid["luminaire_count"] == 4 and arr_grid["avg_lux"] > 200.0
        checks += 1

        # 32. Type B floodlight audit certified with real beam & field angles
        rc, out, _ = run_cli(["audit", str(EX / "floodlight_type_b.ies")])
        assert rc == 0 and json.loads(out)["audit"]["certified"] is True
        rc_f, out_f, _ = run_cli(["flux", str(EX / "floodlight_type_b.ies")])
        assert rc_f == 0
        mf = json.loads(out_f)["metrics"]
        assert mf["beam_angle_c0_deg"] > 40.0 and mf["field_angle_c0_deg"] > mf["beam_angle_c0_deg"]
        checks += 1

        # 33. LM-63 [MORE] keyword continuation preserved by inspect
        rc, out, _ = run_cli(["inspect", str(EX / "floodlight_type_b.ies")])
        assert rc == 0
        assert "Symmetric Lateral NEMA Flood Distribution" in json.loads(out)["luminaire_name"]
        checks += 1

    print(f"PASS CLI contract suite verified {checks} real subprocess checks on tools/ies.cjs")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
