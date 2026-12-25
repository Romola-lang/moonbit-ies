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
