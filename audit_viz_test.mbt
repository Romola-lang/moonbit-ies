///|
test "all built-in fixtures pass independent photometric audit certificate" {
  for name in @ies.available_fixtures() {
    let doc = @ies.generate_fixture_ies(name).unwrap()
    let cert = @ies.audit_ies(doc)
    assert_true(cert.certified)
    assert_eq(cert.passed_checks, cert.total_checks)
    assert_eq(cert.canonical_sha256_hex.length(), 64)
    assert_true(cert.total_lumens > 0.0)
  }
  let ldt = @ies.fixture_office_panel_ldt()
  let ldt_cert = @ies.audit_ldt(ldt).unwrap()
  assert_true(ldt_cert.certified)
  assert_eq(ldt_cert.passed_checks, ldt_cert.total_checks)
  assert_eq(ldt_cert.format, "EULUMDAT")
}

///|
test "audit fails closed on zero-flux fixture, impossible LOR, broken C0/C360 closure, and LDT header drift" {
  let zero_ies =
    #|IESNA:LM-63-2002
    #|TILT=NONE
    #|1 1000 1 3 1 1 2 0 0 0
    #|1 1 10
    #|0 45 90
    #|0
    #|0 0 0
    #|
  let zdoc = @ies.parse_ies(zero_ies).unwrap()
  let zcert = @ies.audit_ies(zdoc)
  assert_eq(zcert.certified, false)
  assert_true(zcert.passed_checks < zcert.total_checks)

  let over_lor = {
    ..@ies.fixture_isotropic_reference(),
    candela_multiplier: 2.0,
  }
  let over_cert = @ies.audit_ies(over_lor)
  assert_eq(over_cert.certified, false)
  assert_true(over_cert.lor_pct > 199.0)

  let road = @ies.fixture_roadway_asymmetric()
  let bad_planes = road.candela_raw.map(fn(p) { p.copy() })
  bad_planes[24][0] = bad_planes[0][0] * 0.5
  let broken_closure = { ..road, candela_raw: bad_planes, }
  let cl_cert = @ies.audit_ies(broken_closure)
  assert_eq(cl_cert.certified, false)

  let bad_ldt = { ..@ies.fixture_office_panel_ldt(), lorl: 40.0, }
  let ldt_cert = @ies.audit_ldt(bad_ldt).unwrap()
  assert_eq(ldt_cert.certified, false)

  let strict_cfg : @ies.AuditConfig = {
    ..@ies.AuditConfig::default(),
    min_efficacy_lm_per_w: 500.0,
  }
  let eff_cert = @ies.audit_ies(
    @ies.fixture_lambertian_downlight(),
    config=strict_cfg,
  )
  assert_eq(eff_cert.certified, false)

  // Audit at non-zero tilt_deg reflects TILT=INCLUDE scaling, and zero ballast_factor fails closed
  let pend = @ies.fixture_pendant_tilt_include()
  let c0 = @ies.audit_ies(pend, tilt_deg=0.0)
  let c45 = @ies.audit_ies(pend, tilt_deg=45.0)
  assert_true(c0.certified && c45.certified)
  assert_true((c45.total_lumens / c0.total_lumens - 0.92).abs() < 1.0e-12)

  let bad_bf = { ..@ies.fixture_isotropic_reference(), ballast_factor: 0.0, }
  assert_eq(@ies.audit_ies(bad_bf).certified, false)
}

///|
test "diff_photometry detects identical vs perturbed luminaires cleanly" {
  let a = @ies.fixture_downlight_feet()
  let b = @ies.fixture_downlight_meters()
  let same = @ies.diff_photometry(
    a,
    b,
    max_candela_rel_tol=1.0e-12,
    max_flux_rel_tol=1.0e-12,
  )
  assert_true(same.within_tolerance)
  assert_true(same.candela_max_abs_diff < 1.0e-12)
  assert_true(same.flux_abs_diff < 1.0e-12)

  let perturbed = { ..b, candela_multiplier: 1.05, }
  let drifted = @ies.diff_photometry(
    a,
    perturbed,
    max_candela_rel_tol=0.01,
    max_flux_rel_tol=0.01,
  )
  assert_eq(drifted.within_tolerance, false)
  assert_true((drifted.flux_rel_diff - 0.05 / 1.05).abs() < 1.0e-6)
}

///|
test "pure MoonBit SVG polar, SVG iso-lux, and offline HTML datasheet rendering" {
  let doc = @ies.fixture_pendant_tilt_include()
  let metrics = @ies.analyze_ies(doc)
  let cert = @ies.audit_ies(doc)
  let polar_svg = @ies.render_polar_svg(doc, metrics, cert)
  assert_true(polar_svg.has_prefix("<svg "))
  assert_true(polar_svg.contains("AUDIT CERTIFIED"))
  assert_true(polar_svg.contains("C0-C180 Plane"))
  assert_true(polar_svg.contains("C90-C270"))
  assert_true(polar_svg.contains("</svg>"))

  let placements : Array[@ies.LuminairePlacement] = [
    {
      label: "P1",
      doc,
      x_m: 2.0,
      y_m: 2.0,
      z_m: 3.0,
      yaw_deg: 0.0,
      maintenance_factor: 0.9,
    },
  ]
  let spec : @ies.IlluminanceGridSpec = {
    x_min_m: 0.0,
    x_max_m: 4.0,
    y_min_m: 0.0,
    y_max_m: 4.0,
    z_plane_m: 0.75,
    nx: 6,
    ny: 6,
  }
  let grid = @ies.compute_illuminance_grid(placements, spec).unwrap()
  let iso_svg = @ies.render_isolux_svg(grid)
  assert_true(iso_svg.has_prefix("<svg "))
  assert_true(iso_svg.contains("E_avg="))
  assert_true(iso_svg.contains("</svg>"))

  let html = @ies.render_report_html(doc, metrics, cert, grid=Some(grid))
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.contains(cert.canonical_sha256_hex))
  assert_true(html.contains("2D Working-Plane Iso-Lux Heatmap"))
  assert_true(html.contains("IES TM-15 BUG Rating"))
  assert_true(html.contains("Independent Photometric Audit Certificate"))
  assert_true(html.contains("</html>"))
}
