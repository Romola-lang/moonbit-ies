# Photometric Verification & Validation Report (`VALIDATION.md`)

This document records the measured verification evidence for **`moonbit-ies`** (`Romola-lang/ies@0.1.0`) across analytical closed-form benchmarks, independent Python 3 + NumPy/SciPy numerical quadrature, unit-invariance checks, bidirectional `.ies` ↔ `.ldt` conversion parity, 3-backend consistency, CLI contract tests, and Mooncakes packaging integrity.

## 1. Test & Toolchain Summary

| Gate | Command | Result |
|---|---|---|
| Compiler Version Floor | `python tools/check-moonc-version.py` | **PASS** (`moonc v1.0.0-rc3+59b6157b9 >= 1.0.0-rc1`) |
| Format & Frozen `.mbti` | `moon fmt --check` & `moon info --target wasm-gc` | **PASS** (0 diffs) |
| Static Typecheck (`--deny-warn`) | `moon check --target all --deny-warn` | **PASS** (0 warnings, 0 errors) |
| JavaScript Backend Tests | `moon test --target js --deny-warn` | **41 / 41 PASS** (36 unit/boundary/wb + 5 `README.mbt.md` doc-tests) |
| Wasm-GC Backend Tests | `moon test --target wasm-gc --deny-warn` | **41 / 41 PASS** (36 unit/boundary/wb + 5 `README.mbt.md` doc-tests) |
| Native Backend Tests | `moon test --target native --deny-warn` | **41 / 41 PASS** (36 unit/boundary/wb + 5 `README.mbt.md` doc-tests) |
| Release Builds (`--deny-warn`) | `moon build --target {js,wasm-gc,native} --release --deny-warn` | **PASS** (all 3 targets) |
| Release 3-Backend Benchmark | `python tools/bench_perf.py` | **PASS** (`js`: `270.85 ms`, `wasm-gc`: `74.26 ms`, `native`: `59.47 ms`, 5-run median) |
| Standalone Public Consumer | `python tools/ci-public-consumer.py` | **PASS** (bit-identical across JS, Wasm-GC, Native; `sha256=5854bb7e65889cfb`, `html=28749B`) |
| Node.js CLI Contract Suite | `python tools/ci-consumers.py` | **28 / 28 PASS** |
| Mooncakes Archive & Mutants | `moon package --list` & `python tools/ci-package.py` | **PASS** (real archive valid + **9 / 9** adversarial mutants rejected) |
| OSI Apache-2.0 LICENSE Integrity | `verification/verify_oracle.py` & `tools/verify-package.py` | **PASS** (exact SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) |

## 2. Independent Python 3 + NumPy/SciPy Spherical Flux Oracle

Executed via `python verification/verify_oracle.py` using independent `.ies`/`.ldt` parsers and adaptive Gauss-Kronrod quadrature (`scipy.integrate.quad`, `epsabs=1e-13`, `epsrel=1e-13`):

| Fixture | Format / Symmetry | MoonBit Flux (lm) | SciPy Oracle (lm) | Relative Error | Analytical / Standard Reference |
|---|---|---|---|---|---|
| `examples/isotropic_reference.ies` | LM-63-2002 / Axial (0°) | `1256.63706` | `1256.63706` | **`1.81e-16`** | Exact $4\pi \times 100 = 1256.6370614359$ lm (`rel_err = 1.81e-16`), CIE `25 50 75 50 100` |
| `examples/lambertian_downlight.ies` | LM-63-2019 / Axial (0°) | `3141.51290` | `3141.51290` | **`4.34e-16`** | Continuous $\pi \times 1000$ (`2.54e-05` 1° piecewise-linear discretization), CIE `44 75 94 100 100`, SC `1.287` |
| `examples/roadway_asymmetric.ies` | LM-63-2019 / Full 0–360° (Absolute) | `15007.72917` | `15007.72917` | **`1.94e-15`** | Absolute photometry (`-1`), `BUG = B3-U0-G3`, `157.98 lm/W` |
| `examples/pendant_tilt_include.ies` | LM-63-1995 / Bilateral 0–180° (`TILT=INCLUDE`) | `3553.05394` | `3553.05394` | **`2.56e-16`** | Direct/indirect (`DFF = 56.83%`, `LOR = 74.02%`), `0.85x` exact tilt scaling at `90°` |
| `examples/downlight_feet.ies` | LM-63-2002 / Quadrant 0–90° (`UnitsType=1` Feet) | `4223.89766` | `4223.89766` | **`1.29e-15`** | Identical SI normalized geometry (`0.6096 x 1.2192 x 0.0762 m`) |
| `examples/downlight_meters.ies` | LM-63-2002 / Quadrant 0–90° (`UnitsType=2` Meters) | `4223.89766` | `4223.89766` | **`1.29e-15`** | Identical twin to `downlight_feet.ies` |
| `examples/office_panel.ldt` | EULUMDAT / `ISYM=4` (`Mc=24, Ng=19`) | `3682.24926` | `3682.24926` | **`4.94e-16`** | Native `cd/klm`, `LOR = 87.67%`, `DFF = 100.0%`, `BUG = B2-U0-G0` |

- **Maximum spherical flux relative error vs SciPy across all 7 fixtures**: **`1.94e-15`** (`< 1e-11` gate).

## 3. Physical Invariance, Conversion Parity, Illuminance Grid & 3-Backend Consistency

| Verification Check | Measured Error / Drift | Acceptance Bound | Status |
|---|---|---|---|
| Imperial Feet vs SI Meters Dimensional Drift (`downlight_feet.ies` vs `downlight_meters.ies`) | **`0.00e+00 m`** | `< 1e-12 m` | **PASS** |
| Bidirectional `.ies` → `.ldt` → `.ies` Flux Round-Trip (`roadway_asymmetric.ies`) | **`0.00e+00`** | `< 1e-11` | **PASS** |
| Independent Python Inverse-Square Cosine Illuminance Grid (`7x7` Lambertian working plane) | **`1.07e-14 lx`** | `< 1e-11 lx` | **PASS** |
| 3-Backend Parity (`js` vs `wasm-gc` vs `native` on `cmd/audit_suite`, 7 fixtures) | **`9.09e-13 lm`** (0 string/SHA-256 diffs) | `< 1e-12` | **PASS** |
| Independent Flux Conservation Residual (`Down+Up`, `10°` zones, `10` TM-15 BUG sub-zones) | **`<= 3.64e-12 lm`** | `<= 1e-9 * max(1, Φ)` | **PASS** |

## 4. Fail-Closed Negative & Boundary Verification

Verified across `ies_codec_test.mbt`, `ldt_convert_test.mbt`, `boundaries_test.mbt`, `audit_viz_test.mbt`, and `tools/ci-consumers.py`:
- External `TILT=<filename>` paths return `Err(UnsupportedExternalTilt(line, path))` (CLI exit `2`), never silently ignored.
- Invalid `units_type` (outside `{1, 2}`), `photometric_type` (outside `{1, 2, 3}`), `ISYM` (outside `0..4`), `lumens_per_lamp` (`<= 0` other than `-1`), non-monotonic vertical/horizontal/tilt angles, invalid C-plane symmetry anchors, negative candelas, truncated tables, and unexpected trailing tokens all fail closed with exact 1-based line numbers.
- Zero-candela / zero-flux fixtures, physically invalid `LOR > 105%`, broken `C=0°` vs `C=360°` closure, EULUMDAT `LORL`/`DFF` header drift, and efficacy threshold violations fail `IesAuditCertificate` (`certified = false`, CLI exit `3`).
- Strict UTF-8 decoding in `tools/ies.cjs` supports UTF-8 BOM + CRLF/LF while rejecting raw UTF-16 BOM and malformed UTF-8 byte sequences with exit code `2`.

## 5. 3-Backend Release Wall-Clock Performance (`tools/bench_perf.py`)

Measured end-to-end Release execution times of `cmd/audit_suite` (full parse/construction, spherical flux integration, CIE Flux Code, IES TM-15 BUG rating, independent audit certificate, and FIPS 180-4 SHA-256 across all 7 photometric fixtures, 1 warmup + median of 5 runs under `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime | 5-Run Median (ms) | Minimum (ms) | Relative Speedup vs JS |
|---|---|---:|---:|---:|
| `js` | Node.js v24 | `270.85` | `211.17` | `1.00x` |
| `wasm-gc` | `moonrun` | `74.26` | `59.05` | `3.65x` |
| `native` | Compiled executable | `59.47` | `48.26` | `4.55x` |

