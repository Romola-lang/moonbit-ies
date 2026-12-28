///|
test "native EULUMDAT parse and serialize lossless round-trip" {
  let ldt = @ies.fixture_office_panel_ldt()
  let text = @ies.serialize_ldt(ldt)
  let reparsed = @ies.parse_ldt(text).unwrap()
  assert_eq(reparsed, ldt)
  assert_eq(reparsed.isym, @ies.LdtSymmetry::QuadrantC0C90)
  assert_eq(reparsed.mc, 24)
  assert_eq(reparsed.ng, 19)
  assert_eq(reparsed.intensities_cd_per_klm.length(), 7)
}

///|
test "bidirectional IES -> LDT -> IES preserves flux and spatial candelas (< 1e-11)" {
  let fixtures : Array[@ies.IesDocument] = [
    @ies.fixture_isotropic_reference(),
    @ies.fixture_lambertian_downlight(),
    @ies.fixture_roadway_asymmetric(),
    @ies.fixture_pendant_tilt_include(),
    @ies.fixture_downlight_meters(),
  ]
  for orig in fixtures {
    let ldt = @ies.ies_to_ldt(orig).unwrap()
    let ldt_text = @ies.serialize_ldt(ldt)
    let ldt_parsed = @ies.parse_ldt(ldt_text).unwrap()
    let back = @ies.ldt_to_ies(ldt_parsed).unwrap()

    let m_orig = @ies.analyze_ies(orig)
    let m_back = @ies.analyze_ies(back)
    let flux_rel_err = (m_orig.total_lumens - m_back.total_lumens).abs() /
      m_orig.total_lumens
    assert_true(flux_rel_err < 1.0e-11)

    let diff = @ies.diff_photometry(
      orig,
      back,
      max_candela_rel_tol=1.0e-11,
      max_flux_rel_tol=1.0e-11,
    )
    assert_true(diff.within_tolerance)
    assert_true(diff.candela_max_rel_diff < 1.0e-11)
    assert_eq(diff.bug_changed, false)
  }
}

///|
test "bidirectional LDT -> IES -> LDT preserves flux and candela distribution" {
  let orig_ldt = @ies.fixture_office_panel_ldt()
  let m_orig = @ies.analyze_ldt(orig_ldt).unwrap()
  let ies = @ies.ldt_to_ies(orig_ldt).unwrap()
  let roundtrip_ldt = @ies.ies_to_ldt(ies).unwrap()
  let m_rt = @ies.analyze_ldt(roundtrip_ldt).unwrap()
  assert_true(
    (m_orig.total_lumens - m_rt.total_lumens).abs() / m_orig.total_lumens <
    1.0e-11,
  )
  assert_true((m_orig.lor_pct - m_rt.lor_pct).abs() < 1.0e-10)
  assert_true((m_orig.dff_pct - m_rt.dff_pct).abs() < 1.0e-10)
}

///|
test "EULUMDAT ISYM=3 (C90-C270 bilateral) round-trip conversion" {
  let ies_90_270 =
    #|IESNA:LM-63-2002
    #|[LUMINAIRE] Bilateral 90-270 Wall Wash
    #|TILT=NONE
    #|1 1200 1.0 4 5 1 2 0.2 0.6 0.05
    #|1.0 1.0 18.0
    #|0 30 60 90
    #|90 135 180 225 270
    #|350 520 260 0
    #|350 440 220 0
    #|350 350 175 0
    #|350 210 95 0
    #|350 130 40 0
    #|
  let orig = @ies.parse_ies(ies_90_270).unwrap()
  let ldt = @ies.ies_to_ldt(orig).unwrap()
  assert_eq(ldt.isym, @ies.LdtSymmetry::PlaneC90C270)
  let reparsed_ldt = @ies.parse_ldt(@ies.serialize_ldt(ldt)).unwrap()
  let back = @ies.ldt_to_ies(reparsed_ldt).unwrap()
  let diff = @ies.diff_photometry(
    orig,
    back,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )
  assert_true(diff.within_tolerance)
}

///|
test "ies_to_ldt rejects Type B floodlight fail-closed" {
  let type_b_ies =
    #|IESNA:LM-63-2002
    #|TILT=NONE
    #|1 5000 1.0 3 2 2 2 0.3 0.3 0.1
    #|1.0 1.0 50.0
    #|-45 0 45
    #|0 45
    #|100 1000 100
    #|50 500 50
    #|
  let doc = @ies.parse_ies(type_b_ies).unwrap()
  match @ies.ies_to_ldt(doc) {
    Err(UnsupportedConversion(_)) => ()
    _ => fail("Expected UnsupportedConversion")
  }
}

///|
test "fail-closed EULUMDAT parser rejects invalid ISYM and truncated records" {
  let valid = @ies.serialize_ldt(@ies.fixture_office_panel_ldt())
  let parts : Array[String] = []
  let sb_cur = StringBuilder()
  for i in 0..<valid.length() {
    let c = valid[i].to_int()
    if c == 10 {
      parts.push(sb_cur.to_string())
      sb_cur.reset()
    } else {
      sb_cur.write_char(c.unsafe_to_char())
    }
  }
  parts[2] = "9"
  let sb = StringBuilder(capacity=valid.length())
  for ln in parts {
    sb.write_string(ln)
    sb.write_char('\n')
  }
  match @ies.parse_ldt(sb.to_string()) {
    Err(InvalidParameter(line, field, _)) => {
      assert_eq(line, 3)
      assert_eq(field, "Isym")
    }
    _ => fail("Expected InvalidParameter(3, Isym)")
  }

  match @ies.parse_ldt("A\n1\n1\n1\n0\n2\n90\nR\nN\n1\n") {
    Err(TruncatedData(_, _, _)) => ()
    _ => fail("Expected TruncatedData")
  }
}

///|
test "non-uniform Bilateral 90-270 IES converts cleanly via ISYM=0 fallback without drift" {
  // 180 deg is intentionally off-center (index 2 out of 7 planes -> q=3 has 210 deg)
  let non_unif_90_270 =
    #|IESNA:LM-63-2002
    #|[LUMINAIRE] Non-Uniform Bilateral 90-270 Asymmetric Steps
    #|TILT=NONE
    #|1 1500 1.0 4 7 1 2 0.2 0.5 0.06
    #|1.0 1.0 20.0
    #|0 30 60 90
    #|90 110 180 210 230 250 270
    #|400 520 260 0
    #|400 490 245 0
    #|400 400 200 0
    #|400 320 155 0
    #|400 260 120 0
    #|400 190 85 0
    #|400 140 50 0
    #|
  let orig = @ies.parse_ies(non_unif_90_270).unwrap()
  let ldt = @ies.ies_to_ldt(orig).unwrap()
  assert_eq(ldt.isym, @ies.LdtSymmetry::NoSymmetry)
  let reparsed = @ies.parse_ldt(@ies.serialize_ldt(ldt)).unwrap()
  let back = @ies.ldt_to_ies(reparsed).unwrap()
  let diff = @ies.diff_photometry(
    orig,
    back,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )
  assert_true(diff.within_tolerance)
}
