///|
fn main {
  let doc = @ies.fixture_roadway_asymmetric()
  let metrics = @ies.analyze_ies(doc)
  let cert = @ies.audit_ies(doc)
  let placements : Array[@ies.LuminairePlacement] = [
    {
      label: "Pole-A",
      doc,
      x_m: 0.0,
      y_m: 0.0,
      z_m: 8.5,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
    {
      label: "Pole-B",
      doc,
      x_m: 28.0,
      y_m: 0.0,
      z_m: 8.5,
      yaw_deg: 0.0,
      maintenance_factor: 0.85,
    },
  ]
  match
    @ies.compute_illuminance_grid(placements, {
      x_min_m: 0.0,
      x_max_m: 28.0,
      y_min_m: 0.0,
      y_max_m: 10.0,
      z_plane_m: 0.0,
      nx: 12,
      ny: 6,
    }) {
    Ok(grid) =>
      println(@ies.render_report_html(doc, metrics, cert, grid=Some(grid)))
    Err(e) =>
      println(
        Json::object({
          "ok": ToJson::to_json(false),
          "error": ToJson::to_json(e),
        }).stringify(),
      )
  }
}
