///|
test "analytical isotropic reference exact flux 4*pi*I0 (< 1e-12)" {
  let iso = @ies.fixture_isotropic_reference()
  let m = @ies.analyze_ies(iso)
  let exact = 4.0 * @ies.PI * 100.0
  assert_true((m.total_lumens - exact).abs() < 1.0e-12)
  assert_true((m.downward_lumens - 0.5 * exact).abs() < 1.0e-12)
  assert_true((m.upward_lumens - 0.5 * exact).abs() < 1.0e-12)
  assert_true((m.dff_pct - 50.0).abs() < 1.0e-12)
  assert_true((m.uff_pct - 50.0).abs() < 1.0e-12)
  assert_true((m.lor_pct - 100.0).abs() < 1.0e-12)
  assert_true((m.bug_rating.total_bug_lumens - exact).abs() < 1.0e-12)
}

///|
test "analytical Lambertian cosine emitter flux pi*I0, CIE 44 75 94 100 100, and SC ~ 1.287" {
  let lamb = @ies.fixture_lambertian_downlight()
  let m = @ies.analyze_ies(lamb)
  let exact = @ies.PI * 1000.0
  let rel_err = (m.total_lumens - exact).abs() / exact
  assert_true(rel_err < 5.0e-5)
  assert_true(m.upward_lumens.abs() < 1.0e-12)
  assert_true((m.dff_pct - 100.0).abs() < 1.0e-12)
  assert_eq(m.cie_flux_code.code_string, "44 75 94 100 100")
  assert_true((m.spacing_criterion_c0 - 1.2872).abs() < 0.01)
  assert_true((m.spacing_criterion_c90 - 1.2872).abs() < 0.01)
  assert_true((m.beam_angle_c0_deg - 120.0).abs() < 0.2)
  assert_true((m.field_angle_c0_deg - 168.52).abs() < 0.3)
  assert_eq(m.bug_rating.u_rating, 0)
}

///|
test "roadway asymmetric luminaire absolute photometry and TM-15 BUG conservation" {
  let road = @ies.fixture_roadway_asymmetric()
  let m = @ies.analyze_ies(road)
  assert_true(m.is_absolute_photometry)
  assert_true((m.lor_pct - 100.0).abs() < 1.0e-10)
  assert_true(m.total_lumens > 5000.0)
  assert_true(m.efficacy_lm_per_w > 50.0)
  let forward = m.bug_rating.fl_lumens +
    m.bug_rating.fm_lumens +
    m.bug_rating.fh_lumens +
    m.bug_rating.fvh_lumens
  let back = m.bug_rating.bl_lumens +
    m.bug_rating.bm_lumens +
    m.bug_rating.bh_lumens +
    m.bug_rating.bvh_lumens
  assert_true(forward > back * 1.5)
  assert_eq(m.bug_rating.u_rating, 0)
  assert_true((m.bug_rating.total_bug_lumens - m.total_lumens).abs() < 1.0e-9)
}

///|
test "horizontal illuminance grid exact inverse-square cosine analytical check" {
  let iso = @ies.fixture_isotropic_reference()
  let placements : Array[@ies.LuminairePlacement] = [
    {
      label: "L1",
      doc: iso,
      x_m: 0.0,
      y_m: 0.0,
      z_m: 2.0,
      yaw_deg: 0.0,
      maintenance_factor: 1.0,
    },
  ]
  let spec : @ies.IlluminanceGridSpec = {
    x_min_m: 0.0,
    x_max_m: 2.0,
    y_min_m: 0.0,
    y_max_m: 2.0,
    z_plane_m: 0.0,
    nx: 3,
    ny: 3,
  }
  let res = @ies.compute_illuminance_grid(placements, spec).unwrap()
  assert_true((res.lux_grid[0][0] - 25.0).abs() < 1.0e-12)
  let expected_edge = 100.0 * 2.0 / (8.0 * 8.0.sqrt())
  assert_true((res.lux_grid[0][2] - expected_edge).abs() < 1.0e-12)
  let expected_corner = 200.0 / (12.0 * 12.0.sqrt())
  assert_true((res.lux_grid[2][2] - expected_corner).abs() < 1.0e-12)
  assert_true((res.max_lux - 25.0).abs() < 1.0e-12)
  assert_true((res.min_lux - expected_corner).abs() < 1.0e-12)
  assert_true(res.uniformity_u0 > 0.0 && res.uniformity_u0 < 1.0)
  assert_true(res.uniformity_ud > 0.0 && res.uniformity_ud < 1.0)
}

///|
test "multi-luminaire office layout respects yaw rotation and maintenance factor" {
  let troffer = @ies.fixture_downlight_meters()
  let placements : Array[@ies.LuminairePlacement] = [
    {
      label: "L1",
      doc: troffer,
      x_m: 1.5,
      y_m: 1.5,
      z_m: 2.8,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
    {
      label: "L2",
      doc: troffer,
      x_m: 4.5,
      y_m: 1.5,
      z_m: 2.8,
      yaw_deg: 90.0,
      maintenance_factor: 0.85,
    },
    {
      label: "L3",
      doc: troffer,
      x_m: 1.5,
      y_m: 4.5,
      z_m: 2.8,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
    {
      label: "L4",
      doc: troffer,
      x_m: 4.5,
      y_m: 4.5,
      z_m: 2.8,
      yaw_deg: 90.0,
      maintenance_factor: 0.85,
    },
  ]
  let spec : @ies.IlluminanceGridSpec = {
    x_min_m: 0.5,
    x_max_m: 5.5,
    y_min_m: 0.5,
    y_max_m: 5.5,
    z_plane_m: 0.75,
    nx: 7,
    ny: 7,
  }
  let res = @ies.compute_illuminance_grid(placements, spec).unwrap()
  assert_eq(res.luminaire_count, 4)
  assert_true(res.avg_lux > 220.0)
  assert_true(res.uniformity_u0 > 0.55)

  // Verify yaw rotation changes asymmetric luminaire horizontal distribution
  let road = @ies.fixture_roadway_asymmetric()
  let e_yaw0 = @ies.compute_point_illuminance(
    [
      {
        label: "R0",
        doc: road,
        x_m: 0.0,
        y_m: 0.0,
        z_m: 8.0,
        yaw_deg: 0.0,
        maintenance_factor: 1.0,
      },
    ],
    0.0,
    8.0,
    0.0,
  )
  let e_yaw180 = @ies.compute_point_illuminance(
    [
      {
        label: "R180",
        doc: road,
        x_m: 0.0,
        y_m: 0.0,
        z_m: 8.0,
        yaw_deg: 180.0,
        maintenance_factor: 1.0,
      },
    ],
    0.0,
    8.0,
    0.0,
  )
  assert_true(e_yaw0 > e_yaw180 * 1.5)

  match @ies.compute_illuminance_grid([], spec) {
    Err(InvalidGridSpec(_)) => ()
    _ => fail("Expected InvalidGridSpec")
  }
}

///|
test "IES TM-15 8-octant +/-10% quadrilateral symmetry rule governs FullAsymmetric Glare rating" {
  // Build a Type V pole-top stored in FullAsymmetric 0..360° where FH = BH ~ 400 lm (110 < 400 <= 660)
  // and FVH = BVH = 0. Under TM-15 quadrilateral symmetry, BH <= 660 qualifies for G0!
  let v_angles : Array[Double] = [0.0, 59.99, 60.0, 79.99, 80.0, 90.0]
  let h_angles : Array[Double] = Array::makei(9, fn(j) { (j * 45).to_double() })
  // Solid angle of [60, 80] x [0, 180] = pi * (cos 60 - cos 80) ~ 1.02526 sr -> 400 / 1.02526 ~ 390 cd
  let sym_planes : Array[Array[Double]] = Array::makei(9, fn(_j) {
    [100.0, 100.0, 390.0, 390.0, 0.0, 0.0]
  })
  let sym_doc : @ies.IesDocument = {
    ..@ies.fixture_roadway_asymmetric(),
    vertical_angles: v_angles,
    horizontal_angles: h_angles,
    candela_raw: sym_planes,
    symmetry: FullAsymmetric,
  }
  let m_sym = @ies.analyze_ies(sym_doc)
  assert_true(
    m_sym.bug_rating.bh_lumens > 200.0 && m_sym.bug_rating.bh_lumens < 600.0,
  )
  assert_eq(m_sym.bug_rating.g_rating, 0)

  // Perturb forward octants strongly so octants deviate >10% -> Asymmetric Table A-3 applies -> BH > 110 => G1!
  let asym_planes = sym_planes.map(fn(p) { p.copy() })
  asym_planes[2] = [100.0, 100.0, 950.0, 950.0, 0.0, 0.0]
  let asym_doc : @ies.IesDocument = { ..sym_doc, candela_raw: asym_planes, }
  let m_asym = @ies.analyze_ies(asym_doc)
  assert_eq(m_asym.bug_rating.g_rating, 1)
}

///|
test "generate_spherical_lut and generate_rectangular_layout verify 3D LUT and room array parity" {
  let road = @ies.fixture_roadway_asymmetric()
  let lut = @ies.generate_spherical_lut(road, 24, 19).unwrap()
  assert_eq(lut.width, 24)
  assert_eq(lut.height, 19)
  assert_eq(lut.values.length(), 19)
  assert_eq(lut.values[0].length(), 24)
  assert_true(lut.normalized)
  assert_true(lut.peak_candela > 7000.0)
  // Row 6 = gamma 60°, col 6 = C 90° matches normalized sample_candela exactly
  let expected = @ies.sample_candela(road, 60.0, 90.0) / lut.peak_candela
  assert_true((lut.values[6][6] - expected).abs() < 1.0e-12)
  // Row 18 = gamma 180° (full-cutoff roadway has 0 uplight)
  assert_true(lut.values[18][0].abs() < 1.0e-12)

  // Type B LUT spans [-90, 90] x [-90, 90]
  let flood = @ies.fixture_floodlight_type_b()
  let lut_b = @ies.generate_spherical_lut(flood, 19, 19, normalized=false).unwrap()
  assert_true((lut_b.vertical_min_deg + 90.0).abs() < 1.0e-12)
  assert_true(
    (lut_b.values[9][9] - @ies.sample_candela(flood, 0.0, 0.0)).abs() < 1.0e-12,
  )

  match @ies.generate_spherical_lut(road, 1, 10) {
    Err(InvalidGridSpec(_)) => ()
    _ => fail("Expected InvalidGridSpec for width=1")
  }

  // Verify 2x2 rectangular half-pitch ceiling layout matches manual 4-troffer placement exactly
  let mt = @ies.fixture_downlight_meters()
  let auto_layout = @ies.generate_rectangular_layout(
    mt, 0.0, 6.0, 0.0, 6.0, 2.8, 2, 2,
  ).unwrap()
  assert_eq(auto_layout.length(), 4)
  assert_true((auto_layout[0].x_m - 1.5).abs() < 1.0e-12)
  assert_true((auto_layout[0].y_m - 1.5).abs() < 1.0e-12)
  assert_true((auto_layout[3].x_m - 4.5).abs() < 1.0e-12)
  assert_true((auto_layout[3].y_m - 4.5).abs() < 1.0e-12)
  let grid = @ies.compute_illuminance_grid(auto_layout, {
    x_min_m: 0.5,
    x_max_m: 5.5,
    y_min_m: 0.5,
    y_max_m: 5.5,
    z_plane_m: 0.75,
    nx: 9,
    ny: 9,
  }).unwrap()
  assert_true((grid.avg_lux - 265.60).abs() < 0.05)
}
