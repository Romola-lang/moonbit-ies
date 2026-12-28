#!/usr/bin/env python3
"""Build and run the standalone external public-package consumer (`examples/public_consumer`)
inside an isolated `moon work` workspace across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import json
import math
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {"_build", ".git", ".mooncakes", "__pycache__", "node_modules"}


def copy_tree(src: Path, dst: Path) -> None:
    def ignore(directory, names):
        return [n for n in names if n in SKIP]

    shutil.copytree(src, dst, ignore=ignore)


def run_cmd(cmd, cwd: Path, env: dict) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command {cmd} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="ies-pub-consumer-") as td:
        ws = Path(td)
        product = ws / "product"
        receiver = ws / "receiver"
        copy_tree(ROOT, product)
        shutil.copytree(ROOT / "examples" / "public_consumer", receiver)
        nested = product / "examples" / "public_consumer"
        if nested.exists():
            shutil.rmtree(nested)

        env = os.environ.copy()
        run_cmd(["moon", "work", "init", "./product", "./receiver"], ws, env)
        env["MOON_WORK"] = str((ws / "moon.work").resolve())

        results = {}
        for target in ("js", "wasm-gc", "native"):
            run_cmd(
                ["moon", "-C", str(receiver), "check", "--target", target, "--deny-warn"],
                ws,
                env,
            )
            out = run_cmd(
                ["moon", "-C", str(receiver), "run", ".", "--target", target],
                ws,
                env,
            )
            lines = [ln.strip() for ln in out.splitlines() if ln.strip().startswith("{")]
            assert lines, f"No JSON output from public_consumer on {target}:\n{out}"
            payload = json.loads(lines[-1])
            assert payload["ok"] is True
            assert abs(payload["iso_lumens"] - 4.0 * math.pi * 100.0) < 1e-12
            assert payload["lamb_cie_code"] == "44 75 94 100 100"
            assert payload["road_certified"] is True
            assert payload["ies_ldt_roundtrip_ok"] is True
            assert payload["unit_drift_m"] < 1e-12
            assert payload["office_ldt_certified"] is True
            assert payload["flood_b_lumens"] > 1000.0
            assert 0.0 < payload["lut_peak_cell"] <= 1.0
            assert payload["polar_svg_len"] > 2000
            assert payload["isolux_svg_len"] > 2000
            assert payload["html_len"] > 6000
            results[target] = payload
            print(
                f"  PASS public_consumer [{target:7s}] | iso={payload['iso_lumens']:.4f}lm "
                f"| bug={payload['road_bug']} | sha256={payload['road_sha256'][:16]} "
                f"| html={payload['html_len']}B"
            )

        base = results["js"]
        for t in ("wasm-gc", "native"):
            cur = results[t]
            for k in (
                "lamb_cie_code",
                "road_certified",
                "road_bug",
                "road_sha256",
                "ies_ldt_roundtrip_ok",
                "office_ldt_certified",
            ):
                assert cur[k] == base[k], f"Cross-backend mismatch on {k}: js={base[k]} vs {t}={cur[k]}"
            for fk in ("iso_lumens", "lamb_lumens", "unit_drift_m", "flood_b_lumens", "lut_peak_cell", "grid_avg_lux"):
                assert abs(cur[fk] - base[fk]) < 1e-12, (
                    f"Float mismatch on {fk}: js={base[fk]} vs {t}={cur[fk]}"
                )

    print("PASS Standalone public-package consumer verified identical on JS, Wasm-GC, and Native!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
