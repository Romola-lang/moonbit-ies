///|
fn main {
  let iso = @ies.fixture_isotropic_reference()
  let m_iso = @ies.analyze_ies(iso)
  let lamb = @ies.fixture_lambertian_downlight()
  let m_lamb = @ies.analyze_ies(lamb)
  let road = @ies.fixture_roadway_asymmetric()
  let m_road = @ies.analyze_ies(road)
  let cert_road = @ies.audit_ies(road)

  // Verify feet vs meters physical unit invariance
  let ft = @ies.parse_ies(@ies.serialize_ies(@ies.fixture_downlight_feet())).unwrap()
  let mt = @ies.parse_ies(@ies.serialize_ies(@ies.fixture_downlight_meters())).unwrap()
  let dim_drift = (ft.width_m - mt.width_m).abs() +
    (ft.length_m - mt.length_m).abs() +
    (ft.height_m - mt.height_m).abs()

  // Bidirectional IES -> LDT -> IES roundtrip on roadway fixture
  let ldt = @ies.ies_to_ldt(road).unwrap()
  let back = @ies.ldt_to_ies(@ies.parse_ldt(@ies.serialize_ldt(ldt)).unwrap()).unwrap()
  let diff = @ies.diff_photometry(
    road,
    back,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )

  // 4-luminaire office horizontal illuminance grid
  let placements : Array[@ies.LuminairePlacement] = [
    {
      label: "L1",
      doc: mt,
      x_m: 1.5,
      y_m: 1.5,
      z_m: 2.8,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
    {
      label: "L2",
      doc: mt,
      x_m: 4.5,
      y_m: 1.5,
      z_m: 2.8,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
    {
      label: "L3",
      doc: mt,
      x_m: 1.5,
      y_m: 4.5,
      z_m: 2.8,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
    {
      label: "L4",
      doc: mt,
      x_m: 4.5,
      y_m: 4.5,
      z_m: 2.8,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
  ]
  let grid = @ies.compute_illuminance_grid(placements, {
    x_min_m: 0.5,
    x_max_m: 5.5,
    y_min_m: 0.5,
    y_max_m: 5.5,
    z_plane_m: 0.75,
    nx: 9,
    ny: 9,
  }).unwrap()

  println("=== moonbit-ies (Romola-lang/ies@0.2.1) Photometric Demo ===")
  println(
    "Isotropic 100cd  | flux=" +
    m_iso.total_lumens.to_string() +
    " lm (4*pi*100 exact)",
  )
  println(
    "Lambertian 1000cd| flux=" +
    m_lamb.total_lumens.to_string() +
    " lm | CIE=" +
    m_lamb.cie_flux_code.code_string +
    " | SC=" +
    m_lamb.spacing_criterion_c0.to_string(),
  )
  println(
    "Roadway 95W      | flux=" +
    m_road.total_lumens.to_string() +
    " lm | BUG=" +
    m_road.bug_rating.rating_string +
    " | certified=" +
    cert_road.certified.to_string(),
  )
  println("Feet/Meters drift| " + dim_drift.to_string() + " m")
  println(
    "IES<->LDT diff   | max_rel=" +
    diff.candela_max_rel_diff.to_string() +
    " | within_tol=" +
    diff.within_tolerance.to_string(),
  )
  println(
    "Office 4x Troffer| E_min=" +
    grid.min_lux.to_string() +
    " lx | E_avg=" +
    grid.avg_lux.to_string() +
    " lx | E_max=" +
    grid.max_lux.to_string() +
    " lx | U0=" +
    grid.uniformity_u0.to_string(),
  )
}
