# Provenance & Licensing Audit (`SOURCES.md`)

Every file, normative formula, and test fixture in `moonbit-ies` (`Romola-lang/ies@0.2.2`) is classified under a strict 3-tier legal provenance model. No proprietary vendor `.ies` or `.ldt` files, no third-party code, and no GPL/LGPL assets are copied or bundled.

## 3-Tier Provenance Table

| Asset / Component | Tier | Provenance & Basis | License / Status |
|---|---|---|---|
| Core MoonBit library (`*.mbt`, `js/*.mbt`, `cmd/*/*.mbt`, `examples/public_consumer/*.mbt`) | **Tier 1: Original Clean-Room Work** | Written from scratch in MoonBit 1.0 using only `moonbitlang/core` | Apache-2.0 (`LICENSE` verbatim OSI SHA-256 `cfc7749b...`) |
| `examples/isotropic_reference.ies` | **Tier 1: Original Analytical Fixture** | Synthetic constant-intensity point source ($I(\gamma,C)=100\text{ cd}$) with analytical closed-form flux $\Phi = 4\pi I_0 = 1256.6370614359\text{ lm}$ | Apache-2.0 |
| `examples/lambertian_downlight.ies` | **Tier 1: Original Analytical Fixture** | Synthetic cosine emitter ($I(\gamma,C)=1000\cos\gamma\text{ cd}$ on $[0^\circ,90^\circ]$) with analytical flux $\Phi = \pi I_0 = 3141.5926535898\text{ lm}$, CIE Flux Code `44 75 94 100 100`, Spacing Criterion $2\tan(\arccos(2^{-1/4})) \approx 1.287$ | Apache-2.0 |
| `examples/roadway_asymmetric.ies` | **Tier 1: Original Synthetic Fixture** | Clean-room asymmetric street-side Type C luminaire (0–360° full horizontal table, absolute photometry `lumens_per_lamp = -1`, non-zero BUG zones) authored from smooth analytical lobes | Apache-2.0 |
| `examples/pendant_tilt_include.ies` | **Tier 1: Original Synthetic Fixture** | Clean-room architectural direct/indirect pendant luminaire with `TILT=INCLUDE` geometry, bilateral 0–180° symmetry, and combined downward + upward flux | Apache-2.0 |
| `examples/downlight_feet.ies` & `examples/downlight_meters.ies` | **Tier 1: Original Unit-Invariance Twin Fixtures** | Identical quadrant-symmetric luminaire expressed in `UnitsType=1` (feet, exact international foot `0.3048 m`) and `UnitsType=2` (meters) verifying `< 1e-12` physical unit invariance | Apache-2.0 |
| `examples/floodlight_type_b.ies` | **Tier 1: Original Type B Floodlight Fixture** | Clean-room outdoor Type B architectural LED floodlight (`100 W`, lateral half-symmetry `H in [0°, 90°]`, `V in [-90°, 90°]`, LM-63 `[MORE]` continuation, absolute photometry `-1`) authored from smooth Gaussian-cosine lobes | Apache-2.0 |
| `examples/office_panel.ldt` | **Tier 1: Original Native EULUMDAT Fixture** | Clean-room European EULUMDAT (`ISYM=4`, `Mc=24`, `Ng=19`, `cd/klm`) 600x600 mm recessed office LED panel fixture | Apache-2.0 |
| `sha256.mbt` constants & test vectors | **Tier 2: Public Domain Specification** | NIST FIPS PUB 180-4 SHA-256 initial hash values, round constants, and standard test vectors (U.S. federal government work, 17 U.S.C. § 105) | Public Domain |
| Normative file syntax & photometric equations (LM-63, EULUMDAT, CIE 40, IES TM-15) | **Tier 3: Factual Interoperability Re-Encoding** | Uncopyrightable file record layouts, spherical coordinate transforms, solid-angle integration formulas ($\Phi = \iint I \sin\gamma\,d\gamma\,dC$), and standardized zonal classification thresholds re-implemented independently from published technical specifications | Clean-Room Specification Implementation |
| `verification/verify_oracle.py` | **Offline Verification Only (Excluded via `.moonignore`)** | Independent Python 3 + NumPy/SciPy numerical quadrature script executed offline in local/CI checks; excluded from published Mooncakes ZIP archives via `.moonignore` and enforced by `tools/verify-package.py` | Apache-2.0 script calling external BSD-3-Clause NumPy/SciPy |

## License Integrity Pinning

- `LICENSE` is installed verbatim from the official OSI Apache-2.0 text (`11358` bytes, LF line endings).
- Exact SHA-256 digest: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`.
- `.gitattributes` pins `LICENSE text eol=lf` so cross-platform checkouts never alter line endings or SHA-256.
- Both `tools/verify-package.py` and `verification/verify_oracle.py` assert exact byte-level `LICENSE` SHA-256 matching on every CI run.
