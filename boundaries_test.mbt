///|
test "non-equidistant vertical and horizontal angles integrate and convert cleanly" {
  let non_unif =
    #|ANSI/IES LM-63-2019
    #|[LUMINAIRE] Non-Uniform Grid Fixture
    #|TILT=NONE
    #|1 1000 1.0 6 4 1 2 0.2 0.2 0.05
    #|1.0 1.0 12.0
    #|0 5 17.5 42 73.5 90
    #|0 15 47.5 90
    #|320 315 290 210 70 0
    #|320 310 285 205 68 0
    #|320 300 270 195 62 0
    #|320 295 260 185 58 0
    #|
  let doc = @ies.parse_ies(non_unif).unwrap()
  let m = @ies.analyze_ies(doc)
  assert_true(m.total_lumens > 0.0)
  assert_true((m.bug_rating.total_bug_lumens - m.total_lumens).abs() < 1.0e-9)
  let ldt = @ies.ies_to_ldt(doc).unwrap()
  assert_true(ldt.dc == 0.0)
  assert_true(ldt.dg == 0.0)
  let back = @ies.ldt_to_ies(@ies.parse_ldt(@ies.serialize_ldt(ldt)).unwrap()).unwrap()
  let diff = @ies.diff_photometry(
    doc,
    back,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )
  assert_true(diff.within_tolerance)
}

///|
test "candela_multiplier, ballast_factor, and ballast_lamp_factor scale candelas and flux identically" {
  let base = @ies.fixture_isotropic_reference()
  let scaled = {
    ..base,
    candela_multiplier: 1.5,
    ballast_factor: 0.9,
    ballast_lamp_factor: 0.8,
  }
  let factor = 1.5 * 0.9 * 0.8
  let m_base = @ies.analyze_ies(base)
  let m_scaled = @ies.analyze_ies(scaled)
  assert_true(
    (m_scaled.total_lumens - m_base.total_lumens * factor).abs() < 1.0e-10,
  )
  assert_true(
    (@ies.sample_candela(scaled, 45.0, 123.0) - 100.0 * factor).abs() < 1.0e-12,
  )
}

///|
test "sample_candela returns zero above table hemisphere and wraps arbitrary azimuths" {
  let lamb = @ies.fixture_lambertian_downlight()
  assert_true(@ies.sample_candela(lamb, 120.0, 0.0) == 0.0)
  assert_true(@ies.sample_candela(lamb, 180.0, 45.0) == 0.0)

  let road = @ies.fixture_roadway_asymmetric()
  let c1 = @ies.sample_candela(road, 55.0, 315.0)
  let c2 = @ies.sample_candela(road, 55.0, -45.0)
  let c3 = @ies.sample_candela(road, 55.0, 675.0)
  assert_true((c1 - c2).abs() < 1.0e-12)
  assert_true((c1 - c3).abs() < 1.0e-12)
}

///|
test "TILT=INCLUDE fail-closed diagnostics for invalid geometry, non-monotonic angles, and zero factors" {
  let bad_geom = "IESNA:LM-63-1995\nTILT=INCLUDE\n4\n2\n0 90\n1 0.9\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad_geom) {
    Err(InvalidTilt(line, _)) => assert_eq(line, 3)
    _ => fail("Expected InvalidTilt on line 3")
  }

  let bad_angles = "IESNA:LM-63-1995\nTILT=INCLUDE\n1\n3\n0 45 30\n1 0.9 0.8\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad_angles) {
    Err(InvalidTilt(line, _)) => assert_eq(line, 5)
    _ => fail("Expected InvalidTilt on line 5")
  }

  let zero_factors = "IESNA:LM-63-1995\nTILT=INCLUDE\n1\n2\n0 90\n0 0\n1 1000 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(zero_factors) {
    Err(InvalidTilt(_, _)) => ()
    _ => fail("Expected InvalidTilt for all-zero tilt factors")
  }
}

///|
test "multi-lamp-set EULUMDAT and absolute photometry EULUMDAT round-trip" {
  let base = @ies.fixture_office_panel_ldt()
  let multi : @ies.LdtDocument = {
    ..base,
    lamp_sets: [
      {
        num_lamps: 1,
        lamp_type: "LED Warm 3000K",
        total_luminous_flux: 2100.0,
        color_appearance: "3000K",
        color_rendering: "90",
        wattage_including_ballast: 17.0,
      },
      {
        num_lamps: 1,
        lamp_type: "LED Cool 5000K",
        total_luminous_flux: 2100.0,
        color_appearance: "5000K",
        color_rendering: "90",
        wattage_including_ballast: 17.0,
      },
    ],
  }
  let reparsed = @ies.parse_ldt(@ies.serialize_ldt(multi)).unwrap()
  assert_eq(reparsed.lamp_sets.length(), 2)
  assert_true((reparsed.total_lamp_lumens() - 4200.0).abs() < 1.0e-12)
  assert_true((reparsed.total_watts() - 34.0).abs() < 1.0e-12)
  let m_base = @ies.analyze_ldt(base).unwrap()
  let m_multi = @ies.analyze_ldt(reparsed).unwrap()
  assert_true((m_base.total_lumens - m_multi.total_lumens).abs() < 1.0e-10)

  // Absolute photometry LDT (negative num_lamps) converts to IES lumens_per_lamp = -1.0
  let abs_ldt : @ies.LdtDocument = {
    ..base,
    lamp_sets: [{ ..base.lamp_sets[0], num_lamps: -1, }],
  }
  let abs_ies = @ies.ldt_to_ies(abs_ldt).unwrap()
  assert_true((abs_ies.lumens_per_lamp + 1.0).abs() < 1.0e-12)
  assert_eq(abs_ies.num_lamps, 1)
}

///|
test "EULUMDAT fail-closed checks on bad C-plane symmetry anchors, negative intensity, and trailing lines" {
  let ldt = @ies.fixture_office_panel_ldt()
  // Corrupt C[Mc/4] from 90.0 to 85.0
  let bad_c = ldt.c_angles.copy()
  bad_c[6] = 85.0
  let bad_doc = { ..ldt, c_angles: bad_c, }
  match @ies.parse_ldt(@ies.serialize_ldt(bad_doc)) {
    Err(InvalidAngles(_, axis, _)) => assert_eq(axis, "C-plane")
    _ => fail("Expected InvalidAngles for corrupt C-plane anchor")
  }

  // Negative candela/klm intensity
  let bad_int = ldt.intensities_cd_per_klm.map(fn(p) { p.copy() })
  bad_int[0][3] = -12.5
  let neg_doc = { ..ldt, intensities_cd_per_klm: bad_int, }
  match @ies.parse_ldt(@ies.serialize_ldt(neg_doc)) {
    Err(NegativeCandela(_, p_idx, g_idx, _)) => {
      assert_eq(p_idx, 0)
      assert_eq(g_idx, 3)
    }
    _ => fail("Expected NegativeCandela")
  }

  // Trailing unexpected line after valid EULUMDAT
  let with_extra = @ies.serialize_ldt(ldt) + "EXTRA_GARBAGE\n"
  match @ies.parse_ldt(with_extra) {
    Err(UnexpectedTrailingData(_, tok)) => assert_eq(tok, "EXTRA_GARBAGE")
    _ => fail("Expected UnexpectedTrailingData")
  }
}

///|
test "IES invalid horizontal symmetry span and invalid lumens_per_lamp rejected fail-closed" {
  let bad_sym = "IESNA:LM-63-2002\nTILT=NONE\n1 1000 1 2 2 1 2 0 0 0\n1 1 10\n0 90\n30 120\n100 0\n100 0\n"
  match @ies.parse_ies(bad_sym) {
    Err(InvalidHorizontalSymmetry(line, _)) => assert_eq(line, 6)
    _ => fail("Expected InvalidHorizontalSymmetry on line 6")
  }

  let bad_lpl = "IESNA:LM-63-2002\nTILT=NONE\n1 -500 1 2 1 1 2 0 0 0\n1 1 10\n0 90\n0\n100 0\n"
  match @ies.parse_ies(bad_lpl) {
    Err(InvalidParameter(line, field, _)) => {
      assert_eq(line, 3)
      assert_eq(field, "lumens_per_lamp")
    }
    _ => fail("Expected InvalidParameter for lumens_per_lamp=-500")
  }
}

///|
test "illuminance grid rejects non-TypeC photometry and invalid grid dimensions" {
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
  let doc_b = @ies.parse_ies(type_b_ies).unwrap()
  let spec : @ies.IlluminanceGridSpec = {
    x_min_m: 0.0,
    x_max_m: 4.0,
    y_min_m: 0.0,
    y_max_m: 4.0,
    z_plane_m: 0.0,
    nx: 3,
    ny: 3,
  }
  match
    @ies.compute_illuminance_grid(
      [
        {
          label: "B1",
          doc: doc_b,
          x_m: 2.0,
          y_m: 2.0,
          z_m: 3.0,
          yaw_deg: 0.0,
          maintenance_factor: 1.0,
        },
      ],
      spec,
    ) {
    Err(InvalidGridSpec(_)) => ()
    _ => fail("Expected InvalidGridSpec for Type B")
  }

  let bad_spec : @ies.IlluminanceGridSpec = { ..spec, nx: 0, }
  match
    @ies.compute_illuminance_grid(
      [
        {
          label: "I1",
          doc: @ies.fixture_isotropic_reference(),
          x_m: 2.0,
          y_m: 2.0,
          z_m: 3.0,
          yaw_deg: 0.0,
          maintenance_factor: 1.0,
        },
      ],
      bad_spec,
    ) {
    Err(InvalidGridSpec(_)) => ()
    _ => fail("Expected InvalidGridSpec for nx=0")
  }
}
