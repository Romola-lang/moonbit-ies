# moonbit-ies (`Romola-lang/ies@0.1.0`)

Clean-room pure MoonBit 1.0 industrial photometric codec, spherical luminous flux integrator, IES TM-15 BUG & CIE flux classifier, horizontal illuminance grid engine, audit certificate verifier, and Polar / Iso-Lux SVG & offline HTML5 datasheet visualizer for **ANSI/IESNA LM-63 (`.ies`)** and **European EULUMDAT (`.ldt`)**.

- **Zero C FFI, Zero Third-Party Runtime Dependencies**: depends solely on `moonbitlang/core`.
- **3-Backend Parity**: verified identically on **JavaScript (`js`)**, **WebAssembly GC (`wasm-gc`)**, and **Native (`native`)** with `moonc >= 1.0.0-rc1` (verified on `moonc v1.0.0-rc3+59b6157b9`) and `--deny-warn`.
- **Fail-Closed Engineering**: 1-based line-numbered error diagnostics, zero silent ignoring of semantic tokens (`TILT=<file>`, `units_type`, `photometric_type`, symmetry spans), and strict physical unit invariance (`0.00e+00 m` feet-vs-meters drift).
- **Independent SciPy Oracle Verified**: spherical quadrature matches Python 3 + SciPy `scipy.integrate.quad` to **`1.94e-15`** max relative error across all 7 fixtures, and point-by-point illuminance grids match to **`1.07e-14 lx`**.

> **Live Mooncakes Release & Green CI**: Published live on `mooncakes.io` as [`Romola-lang/ies@0.1.0`](https://mooncakes.io/docs/Romola-lang/ies) (`moon add Romola-lang/ies@0.1.0`, HTTP 200) with all 18 GitHub Actions CI steps passing green ([Run `52289125330`](https://github.com/Romola-lang/moonbit-ies/actions/runs/52289125330)).

## Normative Standards & Capabilities

1. **ANSI/IESNA LM-63-1991 / 1995 / 2002 / 2019 (`.ies`) Codec (`ies_codec.mbt`)**:
   - Lossless `parse_ies` & `serialize_ies` with UTF-8 BOM and CRLF/LF support.
   - Preserves all `[KEYWORD]` metadata records and supports both **`TILT=NONE`** and **`TILT=INCLUDE`** (lamp-to-luminaire geometry `1..3`, angle array, multiplying factor array, linear tilt interpolation), while rejecting external `TILT=<filename>` paths fail-closed.
   - All 13 core numeric parameters including **absolute photometry (`lumens_per_lamp = -1`)**, **Photometric Types C (`1`), B (`2`), and A (`3`)**, and **Units Types `1=Feet` (`0.3048 m/ft`) & `2=Meters`**.
   - All 5 IESNA Type C horizontal symmetries (`AxialSymmetric`, `QuadrantSymmetric`, `Bilateral0To180`, `Bilateral90To270`, `FullAsymmetric`) plus Type B/A lateral symmetries.
2. **European EULUMDAT (`.ldt`) Codec & Lossless Bidirectional Conversion (`ldt_codec.mbt`)**:
   - Strict `parse_ldt` & `serialize_ldt` covering all 26+ header records (`ITYP`, `ISYM=0..4`, `Mc`, `Dc`, `Ng`, `Dg`, mm luminaire/luminous dimensions, `DFF`, `LORL`, `CFF`, `N` lamp sets including negative `num_lamps` absolute convention, 10 direct ratios, C-planes, gamma angles, `cd/klm` intensities).
   - Lossless bidirectional `ies_to_ldt` and `ldt_to_ies` preserving spatial candelas and integrated luminous flux (`0.00e+00` flux round-trip drift).
3. **Spherical Luminous Flux & Luminaire Classification (`photometry.mbt`)**:
   - Bilinear spherical candela interpolation `sample_candela(doc, vertical_deg, horizontal_deg, tilt_deg?)`.
   - Exact piecewise-linear analytical solid-angle quadrature $\Phi = \int_0^{2\pi}\int_0^\pi I(\gamma, C)\sin\gamma\,d\gamma\,dC$ (plus Type B/A $\cos\alpha\,d\alpha\,d\beta$), reporting Total/Downward/Upward lumens, **DFF**, **UFF**, **LOR**, **DLOR**, **ULOR**, **Efficacy (lm/W)**, **Beam Angle (50%)**, **Field Angle (10%)**, **Spacing Criterion (SC)**, **CIE Flux Code (`N1..N5`)**, **IES TM-15 BUG Rating (`B-U-G` + all 10 sub-zones)**, and 18 `10°` zonal lumen bands.
4. **Horizontal Illuminance Grid Engine (`illuminance.mbt`)**:
   - Multi-luminaire point-by-point lux calculation using exact inverse-square cosine law $E = \sum_k \frac{I_k(\gamma, C)\cdot MF_k \cos\gamma}{r^2}$ with yaw rotation, reporting `E_min`, `E_avg`, `E_max`, `U0 = E_min / E_avg`, and `Ud = E_min / E_max`.
5. **Independent Audit Certificate, Snapshot Diff & Visualization (`audit.mbt`, `viz.mbt`, `sha256.mbt`)**:
   - Cryptographically bound `IesAuditCertificate` (pure MoonBit FIPS 180-4 SHA-256) enforcing non-zero integrated flux, hemisphere/zonal/BUG flux conservation, azimuthal closure, physical LOR bounds, EULUMDAT `LORL`/`DFF` consistency, `TILT=INCLUDE` validity, and efficacy gates.
   - `diff_photometry` regression comparator across spherical candelas, luminous flux, beam angles, and BUG ratings.
   - Pure MoonBit zero-dependency **Polar Candela SVG** (`render_polar_svg`), **2D Iso-Lux Heatmap SVG** (`render_isolux_svg`), and **offline HTML5 Photometric Datasheet** (`render_report_html`).

## Quick Start

### Run Tests & Runnable Examples

```bash
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn

# Runnable pure-MoonBit examples
moon run cmd/main --target js
moon run cmd/audit_suite --target wasm-gc
moon run cmd/render_polar --target wasm-gc > polar.svg
moon run cmd/render_report --target js > datasheet.html
```

Executable documentation examples live in [README.mbt.md](README.mbt.md) and are automatically compiled and verified by `moon test`.

### Node.js CLI (`tools/ies.cjs`)

First build the MoonBit CJS foreign library (`js/`):

```bash
moon build --target js --release --deny-warn
```

Then invoke any subcommand (all JSON responses carry `"schema": "moonbit.ies.v1"`; exit codes: `0` pass, `2` input/I/O/format error, `3` audit or diff tolerance failure):

```bash
node tools/ies.cjs inspect examples/roadway_asymmetric.ies
node tools/ies.cjs flux --tilt 45 examples/pendant_tilt_include.ies
node tools/ies.cjs convert --to ldt --out roadway.ldt --exclusive examples/roadway_asymmetric.ies
node tools/ies.cjs convert --to ies --out office_panel.ies --exclusive examples/office_panel.ldt
node tools/ies.cjs illuminance --mount-z 3.0 --nx 7 --ny 7 examples/lambertian_downlight.ies
node tools/ies.cjs audit --min-efficacy 100 examples/office_panel.ldt
node tools/ies.cjs diff --max-rel-diff 1e-12 examples/downlight_feet.ies examples/downlight_meters.ies
node tools/ies.cjs render-svg --mode polar --out polar.svg examples/pendant_tilt_include.ies
node tools/ies.cjs render-svg --mode isolux --out isolux.svg examples/downlight_meters.ies
node tools/ies.cjs render-html --out report.html examples/roadway_asymmetric.ies
```

## Verification & Documentation Index

- Executable API guide & doc-tests: [README.mbt.md](README.mbt.md)
- Detailed verification results & SciPy oracle error table: [VALIDATION.md](VALIDATION.md)
- 3-tier legal provenance & fixture classification: [SOURCES.md](SOURCES.md)
- Full 8-section hackathon proposal: [PROPOSAL.md](PROPOSAL.md)
- License & attribution notices: [LICENSE](LICENSE), [NOTICE](NOTICE)

```bash
python tools/check-moonc-version.py
python tools/bench_perf.py
moon package --list && python tools/ci-package.py
python tools/ci-consumers.py
python tools/ci-public-consumer.py
python verification/verify_oracle.py
```
