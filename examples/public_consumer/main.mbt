///|
fn main {
  let iso = @ies.fixture_isotropic_reference()
  let iso_rt = @ies.parse_ies(@ies.serialize_ies(iso)).unwrap()
  let m_iso = @ies.analyze_ies(iso_rt)

  let lamb = @ies.fixture_lambertian_downlight()
  let m_lamb = @ies.analyze_ies(lamb)

  let road = @ies.fixture_roadway_asymmetric()
  let cert_road = @ies.audit_ies(road)
  let road_ldt = @ies.ies_to_ldt(road).unwrap()
  let road_back = @ies.ldt_to_ies(@ies.parse_ldt(@ies.serialize_ldt(road_ldt)).unwrap()).unwrap()
  let diff_rt = @ies.diff_photometry(
    road,
    road_back,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )

  let ft = @ies.fixture_downlight_feet()
  let mt = @ies.fixture_downlight_meters()
  let unit_drift_m = (ft.width_m - mt.width_m).abs() +
    (ft.length_m - mt.length_m).abs() +
    (ft.height_m - mt.height_m).abs()

  let office_ldt = @ies.fixture_office_panel_ldt()
  let office_cert = @ies.audit_ldt(office_ldt).unwrap()

  let grid = @ies.compute_illuminance_grid(
    [
      {
        label: "L1",
        doc: mt,
        x_m: 2.0,
        y_m: 2.0,
        z_m: 3.0,
        yaw_deg: 0.0,
        maintenance_factor: 0.9,
      },
    ],
    {
      x_min_m: 0.0,
      x_max_m: 4.0,
      y_min_m: 0.0,
      y_max_m: 4.0,
      z_plane_m: 0.75,
      nx: 5,
      ny: 5,
    },
  ).unwrap()

  let polar_svg = @ies.render_polar_svg(road, @ies.analyze_ies(road), cert_road)
  let iso_svg = @ies.render_isolux_svg(grid)
  let html = @ies.render_report_html(
    road,
    @ies.analyze_ies(road),
    cert_road,
    grid=Some(grid),
  )

  let summary : Json = {
    "ok": ToJson::to_json(true),
    "iso_lumens": ToJson::to_json(m_iso.total_lumens),
    "lamb_lumens": ToJson::to_json(m_lamb.total_lumens),
    "lamb_cie_code": ToJson::to_json(m_lamb.cie_flux_code.code_string),
    "road_certified": ToJson::to_json(cert_road.certified),
    "road_bug": ToJson::to_json(cert_road.bug_rating),
    "road_sha256": ToJson::to_json(cert_road.canonical_sha256_hex),
    "ies_ldt_roundtrip_ok": ToJson::to_json(diff_rt.within_tolerance),
    "unit_drift_m": ToJson::to_json(unit_drift_m),
    "office_ldt_certified": ToJson::to_json(office_cert.certified),
    "grid_avg_lux": ToJson::to_json(grid.avg_lux),
    "polar_svg_len": ToJson::to_json(polar_svg.length()),
    "isolux_svg_len": ToJson::to_json(iso_svg.length()),
    "html_len": ToJson::to_json(html.length()),
  }
  println(summary.stringify())
}
