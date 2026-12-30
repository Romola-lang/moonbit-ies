///|
fn print_error(stage : String, e : @ies.PhotometryError) -> Unit {
  let payload : Json = {
    "ok": ToJson::to_json(false),
    "stage": ToJson::to_json(stage),
    "error": ToJson::to_json(e),
  }
  println(payload.stringify())
}

///|
fn main {
  let iso = @ies.fixture_isotropic_reference()
  let iso_rt = match @ies.parse_ies(@ies.serialize_ies(iso)) {
    Ok(d) => d
    Err(e) => {
      print_error("parse_isotropic", e)
      return
    }
  }
  let m_iso = @ies.analyze_ies(iso_rt)

  let lamb = @ies.fixture_lambertian_downlight()
  let m_lamb = @ies.analyze_ies(lamb)

  let road = @ies.fixture_roadway_asymmetric()
  let cert_road = @ies.audit_ies(road)
  let road_ldt = match @ies.ies_to_ldt(road) {
    Ok(l) => l
    Err(e) => {
      print_error("ies_to_ldt", e)
      return
    }
  }
  let road_ldt_parsed = match @ies.parse_ldt(@ies.serialize_ldt(road_ldt)) {
    Ok(l) => l
    Err(e) => {
      print_error("parse_ldt", e)
      return
    }
  }
  let road_back = match @ies.ldt_to_ies(road_ldt_parsed) {
    Ok(d) => d
    Err(e) => {
      print_error("ldt_to_ies", e)
      return
    }
  }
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
  let office_cert = match @ies.audit_ldt(office_ldt) {
    Ok(c) => c
    Err(e) => {
      print_error("audit_ldt", e)
      return
    }
  }

  let flood_b = @ies.fixture_floodlight_type_b()
  let flood_m = @ies.analyze_ies(flood_b)
  let lut = match @ies.generate_spherical_lut(road, 24, 19) {
    Ok(l) => l
    Err(e) => {
      print_error("generate_spherical_lut", e)
      return
    }
  }
  let layout = match
    @ies.generate_rectangular_layout(mt, 0.0, 6.0, 0.0, 6.0, 2.8, 2, 2) {
    Ok(l) => l
    Err(e) => {
      print_error("generate_rectangular_layout", e)
      return
    }
  }
  let grid = match
    @ies.compute_illuminance_grid(layout, {
      x_min_m: 0.5,
      x_max_m: 5.5,
      y_min_m: 0.5,
      y_max_m: 5.5,
      z_plane_m: 0.75,
      nx: 5,
      ny: 5,
    }) {
    Ok(g) => g
    Err(e) => {
      print_error("compute_illuminance_grid", e)
      return
    }
  }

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
    "flood_b_lumens": ToJson::to_json(flood_m.total_lumens),
    "lut_peak_cell": ToJson::to_json(lut.values[6][6]),
    "grid_avg_lux": ToJson::to_json(grid.avg_lux),
    "polar_svg_len": ToJson::to_json(polar_svg.length()),
    "isolux_svg_len": ToJson::to_json(iso_svg.length()),
    "html_len": ToJson::to_json(html.length()),
  }
  println(summary.stringify())
}
