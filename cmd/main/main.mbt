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
  let (ft, mt) = match
    (
      @ies.parse_ies(@ies.serialize_ies(@ies.fixture_downlight_feet())),
      @ies.parse_ies(@ies.serialize_ies(@ies.fixture_downlight_meters())),
    ) {
    (Ok(a), Ok(b)) => (a, b)
    (Err(e), _) | (_, Err(e)) => {
      println("Unit-invariance parse error: " + ToJson::to_json(e).stringify())
      return
    }
  }
  let dim_drift = (ft.width_m - mt.width_m).abs() +
    (ft.length_m - mt.length_m).abs() +
    (ft.height_m - mt.height_m).abs()

  // Bidirectional IES -> LDT -> IES roundtrip on roadway fixture
  let back = match @ies.ies_to_ldt(road) {
    Err(e) => {
      println("IES->LDT error: " + ToJson::to_json(e).stringify())
      return
    }
    Ok(ldt) =>
      match @ies.parse_ldt(@ies.serialize_ldt(ldt)) {
        Err(e) => {
          println("LDT parse error: " + ToJson::to_json(e).stringify())
          return
        }
        Ok(parsed_ldt) =>
          match @ies.ldt_to_ies(parsed_ldt) {
            Err(e) => {
              println("LDT->IES error: " + ToJson::to_json(e).stringify())
              return
            }
            Ok(doc) => doc
          }
      }
  }
  let diff = @ies.diff_photometry(
    road,
    back,
    max_candela_rel_tol=1.0e-11,
    max_flux_rel_tol=1.0e-11,
  )

  // 4-luminaire office horizontal illuminance grid
  let placements = match
    @ies.generate_rectangular_layout(mt, 0.0, 6.0, 0.0, 6.0, 2.8, 2, 2) {
    Ok(p) => p
    Err(e) => {
      println("Layout error: " + ToJson::to_json(e).stringify())
      return
    }
  }
  let grid = match
    @ies.compute_illuminance_grid(placements, {
      x_min_m: 0.5,
      x_max_m: 5.5,
      y_min_m: 0.5,
      y_max_m: 5.5,
      z_plane_m: 0.75,
      nx: 9,
      ny: 9,
    }) {
    Ok(g) => g
    Err(e) => {
      println("Illuminance grid error: " + ToJson::to_json(e).stringify())
      return
    }
  }

  println("=== moonbit-ies (Romola-lang/ies@0.2.2) Photometric Demo ===")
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
