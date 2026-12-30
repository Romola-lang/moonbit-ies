# MoonBit IES Executable Public API Guide (`Romola-lang/ies`)

- **Mooncakes Package**: [`https://mooncakes.io/docs/Romola-lang/ies`](https://mooncakes.io/docs/Romola-lang/ies)
- **GitHub Repository**: [`https://github.com/Romola-lang/moonbit-ies`](https://github.com/Romola-lang/moonbit-ies)
- **Toolchain**: `moonc >= 1.0.0-rc3` (`--deny-warn`, zero third-party runtime dependencies)

All 6 code examples below are executable MoonBit documentation tests (`mbt check`) compiled and verified automatically by `moon test` (debug and `--release`) across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`).

## 1. Parse, Serialize, and Verify Analytical Spherical Flux Conservation

```mbt check
///|
test "readme isotropic 4*pi*I0 and Lambertian pi*I0 analytical verification" {
  let iso_text = @ies.serialize_ies(@ies.fixture_isotropic_reference())
  let iso = @ies.parse_ies(iso_text).unwrap()
  let m_iso = @ies.analyze_ies(iso)
  assert_true((m_iso.total_lumens - 4.0 * @ies.PI * 100.0).abs() < 1.0e-12)
  assert_true((m_iso.dff_pct - 50.0).abs() < 1.0e-12)

  let lamb = @ies.fixture_lambertian_downlight()
  let m_lamb = @ies.analyze_ies(lamb)
  assert_eq(m_lamb.cie_flux_code.code_string, "44 75 94 100 100")
  assert_true((m_lamb.beam_angle_c0_deg - 120.0).abs() < 0.2)
  assert_eq(m_lamb.bug_rating.u_rating, 0)
}
```

## 2. Physical Unit Invariance (Imperial Feet vs SI Meters) & `TILT=INCLUDE`

```mbt check
///|
test "readme feet vs meters unit invariance and TILT=INCLUDE multiplier" {
  let ft = @ies.parse_ies(@ies.serialize_ies(@ies.fixture_downlight_feet())).unwrap()
  let mt = @ies.parse_ies(@ies.serialize_ies(@ies.fixture_downlight_meters())).unwrap()
  assert_true((ft.width_m - mt.width_m).abs() < 1.0e-12)
  assert_true((ft.length_m - mt.length_m).abs() < 1.0e-12)
  assert_true((ft.height_m - mt.height_m).abs() < 1.0e-12)

  let pendant = @ies.fixture_pendant_tilt_include()
  let cd0 = @ies.sample_candela(pendant, 0.0, 0.0, tilt_deg=0.0)
  let cd45 = @ies.sample_candela(pendant, 0.0, 0.0, tilt_deg=45.0)
  assert_true((cd45 / cd0 - 0.92).abs() < 1.0e-12)
}
```

## 3. Lossless Bidirectional `.ies` ↔ `.ldt` (EULUMDAT) Conversion

```mbt check
///|
test "readme bidirectional IES to EULUMDAT round-trip parity" {
  let road = @ies.fixture_roadway_asymmetric()
  let ldt = @ies.ies_to_ldt(road).unwrap()
  let ldt_text = @ies.serialize_ldt(ldt)
  let parsed_ldt = @ies.parse_ldt(ldt_text).unwrap()
  let back_ies = @ies.ldt_to_ies(parsed_ldt).unwrap()

  let diff = @ies.diff_photometry(
    road,
    back_ies,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )
  assert_true(diff.within_tolerance)
  assert_eq(diff.bug_changed, false)
}
```

## 4. Multi-Luminaire Horizontal Illuminance Grid & Uniformity Analysis

```mbt check
///|
test "readme horizontal working-plane illuminance grid engine" {
  let troffer = @ies.fixture_downlight_meters()
  let grid = @ies.compute_illuminance_grid(
    [
      {
        label: "T1",
        doc: troffer,
        x_m: 1.5,
        y_m: 1.5,
        z_m: 2.8,
        yaw_deg: 0.0,
        maintenance_factor: 0.85,
      },
      {
        label: "T2",
        doc: troffer,
        x_m: 4.5,
        y_m: 1.5,
        z_m: 2.8,
        yaw_deg: 0.0,
        maintenance_factor: 0.85,
      },
    ],
    {
      x_min_m: 0.5,
      x_max_m: 5.5,
      y_min_m: 0.5,
      y_max_m: 2.5,
      z_plane_m: 0.75,
      nx: 6,
      ny: 4,
    },
  ).unwrap()
  assert_true(grid.avg_lux > 150.0)
  assert_true(grid.uniformity_u0 > 0.5)
}
```

## 5. Independent Audit Certificate, Polar SVG & Offline HTML Datasheet

```mbt check
///|
test "readme audit certificate, polar SVG, and offline HTML datasheet export" {
  let doc = @ies.fixture_pendant_tilt_include()
  let metrics = @ies.analyze_ies(doc)
  let cert = @ies.audit_ies(doc)
  assert_true(cert.certified)
  assert_eq(cert.canonical_sha256_hex.length(), 64)

  let svg = @ies.render_polar_svg(doc, metrics, cert)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("AUDIT CERTIFIED"))

  let html = @ies.render_report_html(doc, metrics, cert)
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.contains(cert.canonical_sha256_hex))
}
```

## 6. UTF-16 Byte Decoding, Type B Floodlight & WebGL/WebGPU Spherical LUT

```mbt check
///|
test "readme UTF-16 byte parsing, Type B floodlight, rectangular layout, and WebGL spherical LUT" {
  let flood = @ies.fixture_floodlight_type_b()
  let txt = @ies.serialize_ies(flood)
  let le : Array[Byte] = [b'\xFF', b'\xFE']
  for i in 0..<txt.length() {
    let c = txt[i].to_int()
    le.push((c & 0xFF).to_byte())
    le.push(((c >> 8) & 0xFF).to_byte())
  }
  let parsed = @ies.parse_ies_bytes(Bytes::from_array(le)).unwrap()
  assert_eq(parsed, flood)
  assert_true(parsed.display_name().contains("Symmetric Lateral NEMA Flood"))

  let mf = @ies.analyze_ies(parsed)
  assert_true(mf.beam_angle_c0_deg > 40.0)
  assert_true(mf.field_angle_c0_deg > mf.beam_angle_c0_deg)

  let lut = @ies.generate_spherical_lut(
    @ies.fixture_roadway_asymmetric(),
    24,
    19,
  ).unwrap()
  assert_eq(lut.width, 24)
  assert_eq(lut.height, 19)
  assert_true(lut.values[6][6] > 0.0 && lut.values[6][6] <= 1.0)

  let layout = @ies.generate_rectangular_layout(
    @ies.fixture_downlight_meters(),
    0.0,
    6.0,
    0.0,
    6.0,
    2.8,
    2,
    2,
  ).unwrap()
  assert_eq(layout.length(), 4)
}
```
