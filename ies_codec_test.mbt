///|
test "parse and serialize all four normative LM-63 revisions losslessly" {
  let versions : Array[@ies.IesVersion] = [
    Lm63_1991,
    Lm63_1995,
    Lm63_2002,
    Lm63_2019,
  ]
  for v in versions {
    let base = { ..@ies.fixture_isotropic_reference(), version: v, }
    let text = @ies.serialize_ies(base)
    assert_true(text.has_prefix(v.header_string() + "\n"))
    let reparsed = @ies.parse_ies(text).unwrap()
    assert_eq(reparsed, base)
  }
}

///|
test "parse IES with UTF-8 BOM and CRLF line endings cleanly" {
  let base = @ies.fixture_lambertian_downlight()
  let lf_text = @ies.serialize_ies(base)
  let sb = StringBuilder(capacity=lf_text.length() + 64)
  sb.write_char('\u{FEFF}')
  for i in 0..<lf_text.length() {
    let c = lf_text[i].to_int()
    if c == 10 {
      sb.write_char('\r')
      sb.write_char('\n')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  let parsed = @ies.parse_ies(sb.to_string()).unwrap()
  assert_eq(parsed, base)
}

///|
test "TILT=INCLUDE round-trip and tilt multiplier interpolation" {
  let pendant = @ies.fixture_pendant_tilt_include()
  let text = @ies.serialize_ies(pendant)
  assert_true(text.contains("TILT=INCLUDE\n"))
  let reparsed = @ies.parse_ies(text).unwrap()
  assert_eq(reparsed, pendant)
  let f0 = @ies.interpolate_tilt_factor(reparsed.tilt, 0.0)
  let f225 = @ies.interpolate_tilt_factor(reparsed.tilt, 22.5)
  let f90 = @ies.interpolate_tilt_factor(reparsed.tilt, 90.0)
  assert_true((f0 - 1.0).abs() < 1.0e-12)
  assert_true((f225 - 0.9725).abs() < 1.0e-12)
  assert_true((f90 - 0.85).abs() < 1.0e-12)
  let cd0 = @ies.sample_candela(reparsed, 0.0, 0.0, tilt_deg=0.0)
  let cd90 = @ies.sample_candela(reparsed, 0.0, 0.0, tilt_deg=90.0)
  assert_true((cd90 / cd0 - 0.85).abs() < 1.0e-12)
}

///|
test "external TILT=filename is rejected fail-closed with 1-based line number" {
  let bad = "IESNA:LM-63-2002\n[MANUFAC] Test\nTILT=external_lamp.tlt\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad) {
    Err(UnsupportedExternalTilt(line, name)) => {
      assert_eq(line, 3)
      assert_eq(name, "external_lamp.tlt")
    }
    _ => fail("Expected UnsupportedExternalTilt")
  }
}

///|
test "physical unit invariance between imperial feet and SI meters (< 1e-12)" {
  let ft_text = @ies.serialize_ies(@ies.fixture_downlight_feet())
  let m_text = @ies.serialize_ies(@ies.fixture_downlight_meters())
  let ft = @ies.parse_ies(ft_text).unwrap()
  let m = @ies.parse_ies(m_text).unwrap()
  assert_eq(ft.units_type, @ies.UnitsType::Feet)
  assert_eq(m.units_type, @ies.UnitsType::Meters)
  assert_true((ft.width_m - m.width_m).abs() < 1.0e-12)
  assert_true((ft.length_m - m.length_m).abs() < 1.0e-12)
  assert_true((ft.height_m - m.height_m).abs() < 1.0e-12)
  let m_ft = @ies.analyze_ies(ft)
  let m_m = @ies.analyze_ies(m)
  assert_true((m_ft.total_lumens - m_m.total_lumens).abs() < 1.0e-12)
  assert_true((m_ft.lor_pct - m_m.lor_pct).abs() < 1.0e-12)
  assert_true((m_ft.beam_angle_c0_deg - m_m.beam_angle_c0_deg).abs() < 1.0e-12)
}

///|
test "Photometric Types C, B, and A all parse, serialize, and integrate cleanly" {
  let type_b_ies =
    #|IESNA:LM-63-2002
    #|[LUMINAIRE] Type B Floodlight
    #|TILT=NONE
    #|1 5000 1.0 5 3 2 2 0.3 0.3 0.1
    #|1.0 1.0 50.0
    #|-90 -45 0 45 90
    #|0 45 90
    #|0 500 2000 500 0
    #|0 400 1500 400 0
    #|0 100 300 100 0
    #|
  let doc_b = @ies.parse_ies(type_b_ies).unwrap()
  assert_eq(doc_b.photometric_type, @ies.PhotometricType::TypeB)
  assert_eq(doc_b.symmetry, @ies.HorizontalSymmetry::LateralHalfSymmetric)
  let metrics_b = @ies.analyze_ies(doc_b)
  assert_true(metrics_b.total_lumens > 0.0)
  assert_eq(@ies.parse_ies(@ies.serialize_ies(doc_b)).unwrap(), doc_b)

  let type_a_ies =
    #|ANSI/IES LM-63-2019
    #|[LUMINAIRE] Type A Directional Lamp
    #|TILT=NONE
    #|1 -1 1.0 3 3 3 2 0.15 0.15 0.05
    #|1.0 1.0 35.0
    #|-30 0 30
    #|-45 0 45
    #|100 800 100
    #|200 2500 200
    #|100 800 100
    #|
  let doc_a = @ies.parse_ies(type_a_ies).unwrap()
  assert_eq(doc_a.photometric_type, @ies.PhotometricType::TypeA)
  assert_eq(doc_a.symmetry, @ies.HorizontalSymmetry::LateralFull)
  assert_true(@ies.analyze_ies(doc_a).total_lumens > 0.0)
  assert_eq(@ies.parse_ies(@ies.serialize_ies(doc_a)).unwrap(), doc_a)
}

///|
test "Bilateral 90-270 horizontal symmetry parsing and mirror folding" {
  let ies_90_270 =
    #|IESNA:LM-63-2002
    #|[LUMINAIRE] Asymmetric Wall Wash (90-270 Bilateral)
    #|TILT=NONE
    #|1 1500 1.0 4 5 1 2 0.2 0.6 0.05
    #|1.0 1.0 20.0
    #|0 30 60 90
    #|90 135 180 225 270
    #|400 600 300 0
    #|400 500 250 0
    #|400 400 200 0
    #|400 250 100 0
    #|400 150 50 0
    #|
  let doc = @ies.parse_ies(ies_90_270).unwrap()
  assert_eq(doc.symmetry, @ies.HorizontalSymmetry::Bilateral90To270)
  assert_true((@ies.sample_candela(doc, 30.0, 45.0) - 500.0).abs() < 1.0e-12)
  assert_true((@ies.sample_candela(doc, 30.0, 315.0) - 250.0).abs() < 1.0e-12)
  assert_true((@ies.sample_candela(doc, 30.0, 0.0) - 400.0).abs() < 1.0e-12)
  assert_true(@ies.analyze_ies(doc).total_lumens > 0.0)
}

///|
test "fail-closed parser rejects malformed headers, non-monotonic angles, negative candela, and truncated data" {
  assert_eq(@ies.parse_ies("   \n\t "), Err(@ies.PhotometryError::EmptyInput))

  match @ies.parse_ies("UNKNOWN_HEADER\nTILT=NONE\n") {
    Err(InvalidHeader(line, _)) => assert_eq(line, 1)
    _ => fail("Expected InvalidHeader")
  }

  match @ies.parse_ies("IESNA:LM-63-2002\nGARBAGE_LINE\nTILT=NONE\n") {
    Err(InvalidKeywordLine(line, _)) => assert_eq(line, 2)
    _ => fail("Expected InvalidKeywordLine")
  }

  let bad_units = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 1 3 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad_units) {
    Err(InvalidUnitsType(line, code)) => {
      assert_eq(line, 3)
      assert_eq(code, 3)
    }
    _ => fail("Expected InvalidUnitsType")
  }

  let bad_pt = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 9 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad_pt) {
    Err(InvalidPhotometricType(line, code)) => {
      assert_eq(line, 3)
      assert_eq(code, 9)
    }
    _ => fail("Expected InvalidPhotometricType")
  }

  let bad_mono = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 3 1 1 2 0 0 0\n1 1 10\n0 45 30\n0\n100 50 0\n"
  match @ies.parse_ies(bad_mono) {
    Err(InvalidAngles(line, axis, _)) => {
      assert_eq(line, 5)
      assert_eq(axis, "vertical")
    }
    _ => fail("Expected InvalidAngles")
  }

  let bad_cd = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 -5.0\n"
  match @ies.parse_ies(bad_cd) {
    Err(NegativeCandela(line, h_idx, v_idx, val)) => {
      assert_eq(line, 7)
      assert_eq(h_idx, 0)
      assert_eq(v_idx, 1)
      assert_true((val + 5.0).abs() < 1.0e-12)
    }
    _ => fail("Expected NegativeCandela")
  }

  let trunc = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 3 1 1 2 0 0 0\n1 1 10\n0 45 90\n0\n100 50\n"
  match @ies.parse_ies(trunc) {
    Err(TruncatedData(_, _, _)) => ()
    _ => fail("Expected TruncatedData")
  }

  let trailing = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n999\n"
  match @ies.parse_ies(trailing) {
    Err(UnexpectedTrailingData(line, tok)) => {
      assert_eq(line, 8)
      assert_eq(tok, "999")
    }
    _ => fail("Expected UnexpectedTrailingData")
  }
}

///|
test "parse_ies_bytes and parse_ldt_bytes decode UTF-8 BOM and UTF-16 LE/BE BOM identically" {
  let doc = @ies.fixture_lambertian_downlight()
  let text = @ies.serialize_ies(doc)
  // Build UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM byte buffers
  let utf8_bom : Array[Byte] = [b'\xEF', b'\xBB', b'\xBF']
  let utf16_le : Array[Byte] = [b'\xFF', b'\xFE']
  let utf16_be : Array[Byte] = [b'\xFE', b'\xFF']
  for i in 0..<text.length() {
    let code = text[i].to_int()
    utf8_bom.push(code.to_byte())
    utf16_le.push((code & 0xFF).to_byte())
    utf16_le.push(((code >> 8) & 0xFF).to_byte())
    utf16_be.push(((code >> 8) & 0xFF).to_byte())
    utf16_be.push((code & 0xFF).to_byte())
  }
  assert_eq(@ies.parse_ies_bytes(Bytes::from_array(utf8_bom)).unwrap(), doc)
  assert_eq(@ies.parse_ies_bytes(Bytes::from_array(utf16_le)).unwrap(), doc)
  assert_eq(@ies.parse_ies_bytes(Bytes::from_array(utf16_be)).unwrap(), doc)

  let ldt = @ies.fixture_office_panel_ldt()
  let ldt_txt = @ies.serialize_ldt(ldt)
  let ldt_le : Array[Byte] = [b'\xFF', b'\xFE']
  for i in 0..<ldt_txt.length() {
    let code = ldt_txt[i].to_int()
    ldt_le.push((code & 0xFF).to_byte())
    ldt_le.push(((code >> 8) & 0xFF).to_byte())
  }
  assert_eq(@ies.parse_ldt_bytes(Bytes::from_array(ldt_le)).unwrap(), ldt)

  // Fail-closed checks for truncated UTF-16, lone surrogate, and overlong UTF-8
  match
    @ies.decode_photometry_bytes(Bytes::from_array([b'\xFF', b'\xFE', b'A'])) {
    Err(InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for odd UTF-16 LE bytes")
  }
  match
    @ies.decode_photometry_bytes(
      Bytes::from_array([b'\xFF', b'\xFE', b'\x00', b'\xD8']),
    ) {
    Err(InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for lone UTF-16 high surrogate")
  }
  match @ies.decode_photometry_bytes(Bytes::from_array([b'\xC0', b'\xAF'])) {
    Err(InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for overlong UTF-8")
  }
}

///|
test "LM-63 [MORE] keyword continuation, Type B vertical half-symmetry, and single-plane rejection" {
  let flood = @ies.fixture_floodlight_type_b()
  assert_eq(
    flood.display_name(),
    "Outdoor Architectural LED Floodlight 100W (Type B) Symmetric Lateral NEMA Flood Distribution",
  )
  let mf = @ies.analyze_ies(flood)
  assert_true(mf.total_lumens > 1000.0)
  assert_true(mf.beam_angle_c0_deg > 40.0 && mf.beam_angle_c0_deg < 80.0)
  assert_true(mf.beam_angle_c90_deg > 25.0 && mf.beam_angle_c90_deg < 60.0)
  assert_true(mf.field_angle_c0_deg > mf.beam_angle_c0_deg)
  assert_true(mf.field_angle_c90_deg > mf.beam_angle_c90_deg)

  // Vertically symmetric Type B stored as V in [0, 90] must match full V in [-90, 90]
  let half_v =
    #|IESNA:LM-63-2002
    #|TILT=NONE
    #|1 4000 1.0 3 2 2 2 0.2 0.2 0.1
    #|1.0 1.0 40.0
    #|0 45 90
    #|0 45
    #|2000 1000 0
    #|1000 500 0
    #|
  let full_v =
    #|IESNA:LM-63-2002
    #|TILT=NONE
    #|1 4000 1.0 5 2 2 2 0.2 0.2 0.1
    #|1.0 1.0 40.0
    #|-90 -45 0 45 90
    #|0 45
    #|0 1000 2000 1000 0
    #|0 500 1000 500 0
    #|
  let d_half = @ies.parse_ies(half_v).unwrap()
  let d_full = @ies.parse_ies(full_v).unwrap()
  assert_true(
    (@ies.analyze_ies(d_half).total_lumens -
    @ies.analyze_ies(d_full).total_lumens).abs() <
    1.0e-12,
  )
  assert_true(
    (@ies.sample_candela(d_half, -30.0, 20.0) -
    @ies.sample_candela(d_full, -30.0, 20.0)).abs() <
    1.0e-12,
  )

  // Degenerate single horizontal plane for Type B must fail closed
  let bad_b = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 1 2 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad_b) {
    Err(InvalidHorizontalSymmetry(_, _)) => ()
    _ => fail("Expected InvalidHorizontalSymmetry for 1-plane Type B")
  }
}
