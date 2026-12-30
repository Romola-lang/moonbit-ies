# moonbit-ies (`Romola-lang/ies@0.2.2`)

Clean-room pure MoonBit 1.0 industrial photometric codec, spherical luminous flux integrator, IES TM-15 BUG & CIE flux classifier, horizontal illuminance grid & rectangular array layout engine, WebGL/WebGPU 2D spherical LUT generator, audit certificate verifier, and Polar / Iso-Lux SVG & offline HTML5 datasheet visualizer for **ANSI/IESNA LM-63 (`.ies`)** and **European EULUMDAT (`.ldt`)**.

- **Mooncakes.io**: [`https://mooncakes.io/docs/Romola-lang/ies`](https://mooncakes.io/docs/Romola-lang/ies)
- **Zero C FFI, Zero Third-Party Runtime Dependencies, Zero `.unwrap()` / `panic()` / `abort()` / silent `_ => ()` in All Non-Test `.mbt`**: depends solely on `moonbitlang/core`.
- **3-Backend Parity (`moonc >= 1.0.0-rc3`)**: verified identically on **JavaScript (`js`)**, **WebAssembly GC (`wasm-gc`)**, and **Native (`native`)** with `--deny-warn` across **both debug and `--release` test suites** (**47/47 tests** incl. 6 `README.mbt.md` doc-tests).
- **Fail-Closed Engineering & Real-World Encoding Invariance**: pure MoonBit strict UTF-8 / UTF-8 BOM / **UTF-16 LE & BE BOM** byte decoders (`parse_ies_bytes`, `parse_ldt_bytes`), LM-63 `[MORE]` multi-line keyword continuation, 1-based line-numbered diagnostics, zero silent ignoring of semantic tokens, and exact physical unit invariance (`0.00e+00 m` feet-vs-meters drift).
- **Independent SciPy Oracle Verified**: spherical quadrature matches Python 3 + SciPy `scipy.integrate.quad` to **`1.94e-15`** max relative error across all **8 fixtures** (Type C, Type B floodlight `6.55e-16`, & EULUMDAT), and point-by-point illuminance grids match to **`1.07e-14 lx`**.

> **Live Mooncakes Release & Green CI**: Published live on `mooncakes.io` as [`Romola-lang/ies@0.2.2`](https://mooncakes.io/docs/Romola-lang/ies) (`moon add Romola-lang/ies@0.2.2`, HTTP 200, `verification/` excluded via `.moonignore`) with all 19 GitHub Actions CI steps (`moonc >= 1.0.0-rc3`, 3-backend debug + `--release` tests) passing green ([Run `52773310332`](https://github.com/Romola-lang/moonbit-ies/actions/runs/52773310332)).

## Installation

```bash
moon add Romola-lang/ies@0.2.2
```

## Feature Matrix

| Domain / Capability | Public API / CLI | Backends | Verification Oracle / Bound |
|---|---|---|---|
| **ANSI/IESNA LM-63-1991/1995/2002/2019 (`.ies`)** | `parse_ies`, `parse_ies_bytes`, `serialize_ies` (`TILT=NONE`/`INCLUDE`, Type C/B/A, 5 symmetries, `[MORE]`, Feet/Meters) | `js`, `wasm-gc`, `native` | `0.00e+00 m` unit drift; `0` UTF-16 LE/BE BOM drift |
| **European EULUMDAT (`.ldt`) & Lossless Bridge** | `parse_ldt`, `parse_ldt_bytes`, `serialize_ldt`, `ies_to_ldt`, `ldt_to_ies` (`ISYM=0..4`, multi-lamp sets, absolute `-N`) | `js`, `wasm-gc`, `native` | `0.00e+00` flux round-trip drift (`< 1e-11`) |
| **Spherical Quadrature, CIE 40 & IES TM-15 BUG** | `analyze_ies`, `analyze_ldt`, `zonal_flux_ies`, `sample_candela` (incl. TM-15 ±10% 8-octant rule & Type B NEMA beam/field) | `js`, `wasm-gc`, `native` | **`1.94e-15`** max rel error vs SciPy `quad` (8 fixtures) |
| **WebGL/WebGPU 3D PBR Spherical LUT** | `generate_spherical_lut`, `node tools/ies.cjs lut` | `js`, `wasm-gc`, `native` | `< 1e-12` vs bilinear candela sampling |
| **Multi-Luminaire Illuminance Grid & Layout** | `generate_rectangular_layout`, `compute_point_illuminance`, `compute_illuminance_grid`, `illuminance --cols --rows` | `js`, `wasm-gc`, `native` | **`1.07e-14 lx`** max abs error vs Python solver |
| **Cryptographic Audit Certificate & Diff Gate** | `audit_ies`, `audit_ldt`, `diff_photometry`, `sha256_bytes_hex`, `sha256_string_hex` | `js`, `wasm-gc`, `native` | NIST FIPS 180-4 vectors; `<= 3.64e-12 lm` conservation |
| **Offline Polar SVG, Iso-Lux SVG & HTML5 Report** | `render_polar_svg`, `render_isolux_svg`, `render_report_html`, `cmd/render_*`, `render-svg` / `render-html` | `js`, `wasm-gc`, `native` | Byte-identical across JS / Wasm-GC / Native (`29462 B`) |

## Normative Standards & Capabilities

1. **ANSI/IESNA LM-63-1991 / 1995 / 2002 / 2019 (`.ies`) Codec (`ies_codec.mbt`)**:
   - Lossless `parse_ies`, `parse_ies_bytes`, and `serialize_ies` with strict pure MoonBit UTF-8, UTF-8 BOM, **UTF-16 LE BOM**, and **UTF-16 BE BOM** decoding (`decode_photometry_bytes`) plus CRLF/LF normalization.
   - Preserves all `[KEYWORD]` metadata records (with LM-63 `[MORE]` continuation folding in `get_keyword`) and supports both **`TILT=NONE`** and **`TILT=INCLUDE`** (lamp-to-luminaire geometry `1..3`, angle array, multiplying factor array, linear tilt interpolation), while rejecting external `TILT=<filename>` paths fail-closed.
   - All 13 core numeric parameters including **absolute photometry (`lumens_per_lamp = -1`)**, **Photometric Types C (`1`), B (`2`), and A (`3`)** (including Type B/A vertical half-symmetry & real horizontal/vertical Beam and Field angles), and **Units Types `1=Feet` (`0.3048 m/ft`) & `2=Meters`**.
   - All 5 IESNA Type C horizontal symmetries (`AxialSymmetric`, `QuadrantSymmetric`, `Bilateral0To180`, `Bilateral90To270`, `FullAsymmetric`) plus Type B/A lateral symmetries.
2. **European EULUMDAT (`.ldt`) Codec & Lossless Bidirectional Conversion (`ldt_codec.mbt`)**:
   - Strict `parse_ldt`, `parse_ldt_bytes`, and `serialize_ldt` covering all 26+ header records (`ITYP`, `ISYM=0..4`, `Mc`, `Dc`, `Ng`, `Dg`, mm luminaire/luminous dimensions, `DFF`, `LORL`, `CFF`, `N` lamp sets including negative `num_lamps` absolute convention, 10 direct ratios, C-planes, gamma angles, `cd/klm` intensities).
   - Lossless bidirectional `ies_to_ldt` and `ldt_to_ies` preserving spatial candelas and integrated luminous flux (`0.00e+00` flux round-trip drift), including non-uniform `Bilateral90To270` fallback to `ISYM=0`.
3. **Spherical Luminous Flux, Classification & 3D Renderer LUTs (`photometry.mbt`)**:
   - Bilinear spherical candela interpolation `sample_candela(doc, vertical_deg, horizontal_deg, tilt_deg?)` and regular 2D **WebGL/WebGPU PBR spherical LUT generator** `generate_spherical_lut(doc, width, height, normalized?, tilt_deg?)`.
   - Exact piecewise-linear analytical solid-angle quadrature $\Phi = \int_0^{2\pi}\int_0^\pi I(\gamma, C)\sin\gamma\,d\gamma\,dC$ (plus Type B/A $\cos\alpha\,d\alpha\,d\beta$), reporting Total/Downward/Upward lumens, **DFF**, **UFF**, **LOR**, **DLOR**, **ULOR**, **Efficacy (lm/W)**, **Beam Angle (50%)**, **Field Angle (10%)**, **Spacing Criterion (SC)**, **CIE Flux Code (`N1..N5`)**, **IES TM-15 BUG Rating (`B-U-G` + all 10 sub-zones + official ±10% 8-octant quadrilateral symmetry test)**, and 18 `10°` zonal lumen bands.
4. **Horizontal Illuminance Grid & Rectangular Array Layout Engine (`illuminance.mbt`)**:
   - Multi-luminaire point-by-point lux calculation using exact inverse-square cosine law $E = \sum_k \frac{I_k(\gamma, C)\cdot MF_k \cos\gamma}{r^2}$ with yaw rotation, standard half-pitch `generate_rectangular_layout` room array builder, reporting `E_min`, `E_avg`, `E_max`, `U0 = E_min / E_avg`, and `Ud = E_min / E_max`.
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
moon test --target js --release --deny-warn
moon test --target wasm-gc --release --deny-warn
moon test --target native --release --deny-warn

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
node tools/ies.cjs lut --width 36 --height 19 examples/roadway_asymmetric.ies
node tools/ies.cjs convert --to ldt --out roadway.ldt --exclusive examples/roadway_asymmetric.ies
node tools/ies.cjs convert --to ies --out office_panel.ies --exclusive examples/office_panel.ldt
node tools/ies.cjs illuminance --mount-z 2.8 --cols 2 --rows 2 --nx 9 --ny 9 examples/downlight_meters.ies
node tools/ies.cjs audit --min-efficacy 100 examples/office_panel.ldt
node tools/ies.cjs audit examples/floodlight_type_b.ies
node tools/ies.cjs diff --max-rel-diff 1e-12 examples/downlight_feet.ies examples/downlight_meters.ies
node tools/ies.cjs render-svg --mode polar --out polar.svg examples/pendant_tilt_include.ies
node tools/ies.cjs render-svg --mode isolux --cols 2 --rows 2 --out isolux.svg examples/downlight_meters.ies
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
