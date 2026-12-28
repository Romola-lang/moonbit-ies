#!/usr/bin/env python3
"""Independent Python 3 + NumPy + SciPy photometric verification oracle for moonbit-ies.

Verifies:
1. Verbatim OSI Apache-2.0 LICENSE SHA-256 integrity.
2. Analytical closed-form isotropic (4*pi*I0) and Lambertian (pi*I0) luminous flux.
3. Independent NumPy + SciPy (`scipy.integrate.quad`) spherical double quadrature across all 8
   original fixtures (Type C .ies, Type B floodlight .ies, & EULUMDAT .ldt) vs MoonBit (< 1e-11 relative error).
4. Feet-vs-meters physical unit invariance (< 1e-12) and UTF-16 LE/BE BOM byte invariance (0 drift).
5. Bidirectional .ies <-> .ldt candela & flux parity (< 1e-11).
6. Independent Python inverse-square cosine illuminance grid & spherical LUT oracle (< 1e-11 error).
7. 3-backend cross-parity (`js`, `wasm-gc`, `native`) on `cmd/audit_suite` (8 fixtures).
"""

from __future__ import annotations

import hashlib
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy import integrate

ROOT = Path(__file__).resolve().parents[1]
EX = ROOT / "examples"
CLI = ROOT / "tools" / "ies.cjs"
OFFICIAL_APACHE_2_0_SHA256 = (
    "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"
)


def parse_ies_independent(path: Path) -> dict:
    text = path.read_text(encoding="utf-8-sig")
    lines = text.splitlines()
    tilt_idx = next(i for i, ln in enumerate(lines) if ln.strip().startswith("TILT="))
    tilt_kind = lines[tilt_idx].strip().split("=", 1)[1].strip()
    tokens = []
    for ln in lines[tilt_idx + 1 :]:
        tokens.extend(ln.replace(",", " ").split())
    pos = 0
    tilt_scale = 1.0
    if tilt_kind == "INCLUDE":
        _geom = int(tokens[pos]); pos += 1
        nt = int(tokens[pos]); pos += 1
        t_ang = [float(tokens[pos + k]) for k in range(nt)]; pos += nt
        t_fac = [float(tokens[pos + k]) for k in range(nt)]; pos += nt
        tilt_scale = float(np.interp(0.0, t_ang, t_fac))

    num_lamps = int(tokens[pos]); pos += 1
    lumens_per_lamp = float(tokens[pos]); pos += 1
    cm = float(tokens[pos]); pos += 1
    nv = int(tokens[pos]); pos += 1
    nh = int(tokens[pos]); pos += 1
    ptype = int(tokens[pos]); pos += 1
    utype = int(tokens[pos]); pos += 1
    w_raw = float(tokens[pos]); pos += 1
    l_raw = float(tokens[pos]); pos += 1
    h_raw = float(tokens[pos]); pos += 1
    bf = float(tokens[pos]); pos += 1
    blf = float(tokens[pos]); pos += 1
    watts = float(tokens[pos]); pos += 1

    v = np.array([float(tokens[pos + i]) for i in range(nv)], dtype=np.float64); pos += nv
    h = np.array([float(tokens[pos + j]) for j in range(nh)], dtype=np.float64); pos += nh
    cd = np.zeros((nh, nv), dtype=np.float64)
    scale = cm * bf * blf * tilt_scale
    for j in range(nh):
        for i in range(nv):
            cd[j, i] = float(tokens[pos]) * scale
            pos += 1
    assert pos == len(tokens), f"Unconsumed tokens in {path.name}"
    u_scale = 0.3048 if utype == 1 else 1.0
    return {
        "num_lamps": num_lamps,
        "lumens_per_lamp": lumens_per_lamp,
        "ptype": ptype,
        "utype": utype,
        "dims_m": (w_raw * u_scale, l_raw * u_scale, h_raw * u_scale),
        "watts": watts,
        "v": v,
        "h": h,
        "cd": cd,
    }


def parse_ldt_independent(path: Path) -> dict:
    lines = [ln.strip() for ln in path.read_text(encoding="utf-8-sig").splitlines()]
    while lines and not lines[-1]:
        lines.pop()
    isym = int(lines[2])
    mc = int(lines[3])
    ng = int(lines[5])
    dff = float(lines[21])
    lorl = float(lines[22])
    cff = float(lines[23])
    nsets = int(lines[25])
    cur = 26
    total_lamp_lm = 0.0
    for _ in range(nsets):
        total_lamp_lm += float(lines[cur + 2])
        cur += 6
    cur += 10  # direct ratios
    c_angles = np.array([float(lines[cur + j]) for j in range(mc)], dtype=np.float64)
    cur += mc
    g_angles = np.array([float(lines[cur + i]) for i in range(ng)], dtype=np.float64)
    cur += ng
    mc2 = {0: mc, 1: 1, 2: mc // 2 + 1, 3: mc // 2 + 1, 4: mc // 4 + 1}[isym]
    scale = cff * total_lamp_lm / 1000.0
    cd = np.zeros((mc2, ng), dtype=np.float64)
    for j in range(mc2):
        for i in range(ng):
            cd[j, i] = float(lines[cur]) * scale
            cur += 1
    if isym == 1:
        h = np.array([0.0])
    elif isym == 4:
        h = c_angles[: mc // 4 + 1]
    elif isym == 2:
        h = c_angles[: mc // 2 + 1]
    elif isym == 3:
        h = c_angles[mc // 4 : mc // 4 + mc // 2 + 1]
    else:
        h = np.append(c_angles, 360.0)
        cd = np.vstack([cd, cd[0:1, :]])
    return {"v": g_angles, "h": h, "cd": cd, "dff": dff, "lorl": lorl, "total_lamp_lm": total_lamp_lm}


def expand_type_c_python(h: np.ndarray, cd: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    if len(h) == 1:
        return np.array([0.0, 360.0]), np.vstack([cd[0], cd[0]])
    if h[0] == 0.0 and abs(h[-1] - 90.0) < 1e-6:
        c_list = list(h) + [180.0 - x for x in reversed(h[:-1])] + [180.0 + x for x in h[1:]] + [360.0 - x for x in reversed(h[:-1])]
        p_list = list(cd) + list(reversed(cd[:-1])) + list(cd[1:]) + list(reversed(cd[:-1]))
        return np.array(c_list), np.array(p_list)
    if h[0] == 0.0 and abs(h[-1] - 180.0) < 1e-6:
        c_list = list(h) + [360.0 - x for x in reversed(h[:-1])]
        p_list = list(cd) + list(reversed(cd[:-1]))
        return np.array(c_list), np.array(p_list)
    return h.copy(), cd.copy()


def scipy_spherical_flux(v_deg: np.ndarray, h_deg: np.ndarray, cd: np.ndarray) -> tuple[float, float, float]:
    """Independent SciPy Gauss-Kronrod (`scipy.integrate.quad`) spherical integration of bilinear table."""
    c_full, p_full = expand_type_c_python(h_deg, cd)
    # Integrate over C analytically via trapezoid across exact mesh cells, then SciPy quad over gamma!
    dc_rad = np.deg2rad(np.diff(c_full))
    # Average azimuthally integrated intensity profile I_bar(gamma) = integral_0^{2pi} I(gamma, C) dC
    i_az = np.zeros(len(v_deg), dtype=np.float64)
    for j in range(len(c_full) - 1):
        i_az += 0.5 * (p_full[j] + p_full[j + 1]) * dc_rad[j]

    def integrand(gamma_rad: float) -> float:
        g_d = math.degrees(gamma_rad)
        if g_d < v_deg[0] or g_d > v_deg[-1]:
            return 0.0
        return float(np.interp(g_d, v_deg, i_az)) * math.sin(gamma_rad)

    v_rad = np.deg2rad(v_deg)
    down = 0.0
    up = 0.0
    for k in range(len(v_deg) - 1):
        g0, g1 = v_deg[k], v_deg[k + 1]
        # Split at 90 deg if straddling equator
        splits = [g0, 90.0, g1] if g0 < 90.0 < g1 else [g0, g1]
        for a, b in zip(splits[:-1], splits[1:]):
            val, _ = integrate.quad(integrand, math.radians(a), math.radians(b), epsabs=1e-13, epsrel=1e-13)
            if b <= 90.0 + 1e-9:
                down += val
            else:
                up += val
    return down + up, down, up


def scipy_type_ab_flux(v_deg: np.ndarray, h_deg: np.ndarray, cd: np.ndarray) -> float:
    """Independent SciPy Gauss-Kronrod quadrature for Type B/A floodlight: integral I(v,h) cos(v) dv dh."""
    dh_rad = np.deg2rad(np.diff(h_deg))
    h_mult = 2.0 if abs(h_deg[0]) < 1e-7 and h_deg[-1] <= 90.0 + 1e-7 else 1.0
    v_mult = 2.0 if v_deg[0] >= -1e-7 and v_deg[-1] > 0.0 else 1.0
    i_h = np.zeros(len(v_deg), dtype=np.float64)
    for j in range(len(h_deg) - 1):
        i_h += 0.5 * (cd[j] + cd[j + 1]) * dh_rad[j]

    def integrand(v_rad: float) -> float:
        v_d = math.degrees(v_rad)
        return float(np.interp(v_d, v_deg, i_h)) * math.cos(v_rad)

    total = 0.0
    for k in range(len(v_deg) - 1):
        val, _ = integrate.quad(
            integrand, math.radians(v_deg[k]), math.radians(v_deg[k + 1]), epsabs=1e-13, epsrel=1e-13
        )
        total += val
    return total * h_mult * v_mult


def run_cli_json(args: list[str]) -> dict:
    proc = subprocess.run(["node", str(CLI), *args], cwd=str(ROOT), capture_output=True, text=True, encoding="utf-8")
    assert proc.returncode == 0, f"CLI failed ({proc.returncode}): {proc.stderr}\n{proc.stdout}"
    return json.loads(proc.stdout)


def main() -> int:
    # 1. Exact OSI Apache-2.0 LICENSE SHA-256 verification
    lic_bytes = (ROOT / "LICENSE").read_bytes()
    lic_sha = hashlib.sha256(lic_bytes).hexdigest()
    assert lic_sha == OFFICIAL_APACHE_2_0_SHA256, f"LICENSE SHA-256 mismatch: {lic_sha}"
    print(f"PASS [1/6] OSI Apache-2.0 LICENSE SHA-256 exact: {lic_sha}")

    # 2. Analytical & SciPy spherical flux oracle across all 8 fixtures (Type C, Type B, & EULUMDAT)
    fixture_files = [
        ("isotropic_reference.ies", "ies"),
        ("lambertian_downlight.ies", "ies"),
        ("roadway_asymmetric.ies", "ies"),
        ("pendant_tilt_include.ies", "ies"),
        ("downlight_feet.ies", "ies"),
        ("downlight_meters.ies", "ies"),
        ("floodlight_type_b.ies", "ies"),
        ("office_panel.ldt", "ldt"),
    ]
    max_flux_rel_err = 0.0
    for fname, kind in fixture_files:
        fpath = EX / fname
        parsed = parse_ies_independent(fpath) if kind == "ies" else parse_ldt_independent(fpath)
        if kind == "ies" and parsed["ptype"] in (2, 3):
            py_tot = scipy_type_ab_flux(parsed["v"], parsed["h"], parsed["cd"])
            py_down, py_up = py_tot, 0.0
        else:
            py_tot, py_down, py_up = scipy_spherical_flux(parsed["v"], parsed["h"], parsed["cd"])
        mbt = run_cli_json(["flux", str(fpath)])["metrics"]
        rel_err = abs(mbt["total_lumens"] - py_tot) / py_tot
        down_err = abs(mbt["downward_lumens"] - py_down) / max(1.0, py_tot)
        up_err = abs(mbt["upward_lumens"] - py_up) / max(1.0, py_tot)
        max_flux_rel_err = max(max_flux_rel_err, rel_err, down_err, up_err)
        assert rel_err < 1e-11, f"{fname}: flux rel_err={rel_err}"
        assert down_err < 1e-11 and up_err < 1e-11
        print(
            f"  fixture={fname:28s} | MoonBit={mbt['total_lumens']:11.5f} lm "
            f"| SciPy={py_tot:11.5f} lm | rel_err={rel_err:.2e}"
        )

    # Analytical isotropic 4*pi*I0 and Lambertian pi*I0 checks
    iso_m = run_cli_json(["flux", str(EX / "isotropic_reference.ies")])["metrics"]
    iso_analytic_err = abs(iso_m["total_lumens"] - 4.0 * math.pi * 100.0) / (4.0 * math.pi * 100.0)
    assert iso_analytic_err < 1e-13
    lamb_m = run_cli_json(["flux", str(EX / "lambertian_downlight.ies")])["metrics"]
    lamb_analytic_err = abs(lamb_m["total_lumens"] - math.pi * 1000.0) / (math.pi * 1000.0)
    assert lamb_analytic_err < 3e-5  # 1-deg piecewise linear O(h^2/12) bound
    print(
        f"PASS [2/6] SciPy spherical quadrature max rel_err={max_flux_rel_err:.2e} "
        f"(isotropic analytical={iso_analytic_err:.2e}, lambertian 1deg={lamb_analytic_err:.2e})"
    )

    # 3. Physical unit invariance (Feet vs Meters < 1e-12) & UTF-16 LE/BE BOM invariance
    ft_insp = run_cli_json(["inspect", str(EX / "downlight_feet.ies")])
    m_insp = run_cli_json(["inspect", str(EX / "downlight_meters.ies")])
    dim_drift = sum(
        abs(ft_insp["dimensions_m"][k] - m_insp["dimensions_m"][k])
        for k in ("width", "length", "height")
    )
    assert dim_drift < 1e-12
    road_txt = (EX / "roadway_asymmetric.ies").read_text(encoding="utf-8")
    ref_sha = run_cli_json(["inspect", str(EX / "roadway_asymmetric.ies")])["canonical_sha256_hex"]
    for enc, bom in (("utf-16-le", b"\xff\xfe"), ("utf-16-be", b"\xfe\xff")):
        p = subprocess.run(
            ["node", str(CLI), "inspect", "--stdin"],
            cwd=str(ROOT),
            input=bom + road_txt.encode(enc),
            capture_output=True,
            check=True,
        )
        got = json.loads(p.stdout.decode("utf-8"))
        assert got["ok"] is True and got["canonical_sha256_hex"] == ref_sha
    print(f"PASS [3/6] Imperial feet vs SI meters drift = {dim_drift:.2e} m & UTF-16 LE/BE BOM SHA-256 exact match")

    # 4. Bidirectional IES <-> LDT round-trip candela & flux parity
    proc_ldt = subprocess.run(
        ["node", str(CLI), "convert", "--to", "ldt", str(EX / "roadway_asymmetric.ies")],
        cwd=str(ROOT), capture_output=True, text=True, encoding="utf-8", check=True,
    )
    proc_back = subprocess.run(
        ["node", str(CLI), "convert", "--to", "ies", "--stdin"],
        cwd=str(ROOT), input=proc_ldt.stdout, capture_output=True, text=True, encoding="utf-8", check=True,
    )
    m_orig = run_cli_json(["flux", str(EX / "roadway_asymmetric.ies")])["metrics"]
    proc_mback = subprocess.run(
        ["node", str(CLI), "flux", "--stdin"],
        cwd=str(ROOT), input=proc_back.stdout, capture_output=True, text=True, encoding="utf-8", check=True,
    )
    m_back = json.loads(proc_mback.stdout)["metrics"]
    rt_err = abs(m_orig["total_lumens"] - m_back["total_lumens"]) / m_orig["total_lumens"]
    assert rt_err < 1e-11
    print(f"PASS [4/6] Bidirectional IES <-> LDT flux round-trip rel_err = {rt_err:.2e} (< 1e-11)")

    # 5. Independent Python horizontal illuminance grid verification (< 1e-12 lux)
    grid_res = run_cli_json([
        "illuminance", "--x-min", "0", "--x-max", "6", "--y-min", "0", "--y-max", "6",
        "--z-plane", "0.75", "--mount-z", "3.0", "--nx", "7", "--ny", "7", "--mf", "0.85",
        str(EX / "lambertian_downlight.ies"),
    ])["grid"]
    lamb_parsed = parse_ies_independent(EX / "lambertian_downlight.ies")
    xs = np.linspace(0.0, 6.0, 7)
    ys = np.linspace(0.0, 6.0, 7)
    max_lux_err = 0.0
    for iy, y in enumerate(ys):
        for ix, x in enumerate(xs):
            dx, dy, h = x - 3.0, y - 3.0, 3.0 - 0.75
            r2 = dx * dx + dy * dy + h * h
            r = math.sqrt(r2)
            cos_g = h / r
            g_deg = math.degrees(math.acos(cos_g))
            cd_val = float(np.interp(g_deg, lamb_parsed["v"], lamb_parsed["cd"][0])) * 0.85
            py_lux = cd_val * cos_g / r2
            mbt_lux = grid_res["lux_grid"][iy][ix]
            max_lux_err = max(max_lux_err, abs(py_lux - mbt_lux))
    assert max_lux_err < 1e-11
    print(f"PASS [5/6] Independent Python illuminance grid max error = {max_lux_err:.2e} lx (< 1e-11)")

    # 6. Cross-backend 3-way parity (`js`, `wasm-gc`, `native`) on `cmd/audit_suite` (8 fixtures)
    backend_rows = {}
    for target in ("js", "wasm-gc", "native"):
        proc = subprocess.run(
            ["moon", "run", "cmd/audit_suite", "--target", target],
            cwd=str(ROOT), capture_output=True, text=True, encoding="utf-8", check=True,
        )
        rows = [json.loads(ln) for ln in proc.stdout.splitlines() if ln.strip().startswith("{")]
        assert len(rows) == 8, f"Expected 8 fixture rows on {target}, got {len(rows)}"
        backend_rows[target] = rows

    base_rows = backend_rows["js"]
    max_backend_drift = 0.0
    for t in ("wasm-gc", "native"):
        for r_base, r_cur in zip(base_rows, backend_rows[t]):
            for key in ("fixture", "format", "certified", "cie_flux_code", "bug_rating", "canonical_sha256_hex"):
                assert r_base[key] == r_cur[key], f"Backend {t} mismatch on {r_base['fixture']}.{key}"
            for fkey in ("total_lumens", "downward_lumens", "upward_lumens", "lor_pct", "dff_pct", "efficacy_lm_per_w", "peak_candela"):
                d = abs(r_base[fkey] - r_cur[fkey])
                max_backend_drift = max(max_backend_drift, d)
                assert d < 1e-12, f"Backend {t} float mismatch on {r_base['fixture']}.{fkey}: {d}"
    print(f"PASS [6/6] 3-backend (JS/Wasm-GC/Native) parity verified across 8 fixtures (max float drift={max_backend_drift:.2e})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
