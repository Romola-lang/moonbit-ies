///|
fn main {
  for name in @ies.available_fixtures() {
    match @ies.generate_fixture_ies(name) {
      Err(e) => {
        println(
          Json::object({
            "fixture": ToJson::to_json(name),
            "certified": ToJson::to_json(false),
            "error": ToJson::to_json(e),
          }).stringify(),
        )
        return
      }
      Ok(doc) => {
        let metrics = @ies.analyze_ies(doc)
        let cert = @ies.audit_ies(doc)
        let entry : Json = {
          "fixture": ToJson::to_json(name),
          "format": ToJson::to_json(cert.format),
          "certified": ToJson::to_json(cert.certified),
          "total_lumens": ToJson::to_json(metrics.total_lumens),
          "downward_lumens": ToJson::to_json(metrics.downward_lumens),
          "upward_lumens": ToJson::to_json(metrics.upward_lumens),
          "lor_pct": ToJson::to_json(metrics.lor_pct),
          "dff_pct": ToJson::to_json(metrics.dff_pct),
          "efficacy_lm_per_w": ToJson::to_json(metrics.efficacy_lm_per_w),
          "peak_candela": ToJson::to_json(metrics.peak_candela),
          "cie_flux_code": ToJson::to_json(metrics.cie_flux_code.code_string),
          "bug_rating": ToJson::to_json(metrics.bug_rating.rating_string),
          "canonical_sha256_hex": ToJson::to_json(cert.canonical_sha256_hex),
        }
        println(entry.stringify())
      }
    }
  }
  let ldt = @ies.fixture_office_panel_ldt()
  match (@ies.analyze_ldt(ldt), @ies.audit_ldt(ldt)) {
    (Ok(ldt_metrics), Ok(ldt_cert)) => {
      let ldt_entry : Json = {
        "fixture": ToJson::to_json("office_panel_ldt"),
        "format": ToJson::to_json(ldt_cert.format),
        "certified": ToJson::to_json(ldt_cert.certified),
        "total_lumens": ToJson::to_json(ldt_metrics.total_lumens),
        "downward_lumens": ToJson::to_json(ldt_metrics.downward_lumens),
        "upward_lumens": ToJson::to_json(ldt_metrics.upward_lumens),
        "lor_pct": ToJson::to_json(ldt_metrics.lor_pct),
        "dff_pct": ToJson::to_json(ldt_metrics.dff_pct),
        "efficacy_lm_per_w": ToJson::to_json(ldt_metrics.efficacy_lm_per_w),
        "peak_candela": ToJson::to_json(ldt_metrics.peak_candela),
        "cie_flux_code": ToJson::to_json(ldt_metrics.cie_flux_code.code_string),
        "bug_rating": ToJson::to_json(ldt_metrics.bug_rating.rating_string),
        "canonical_sha256_hex": ToJson::to_json(ldt_cert.canonical_sha256_hex),
      }
      println(ldt_entry.stringify())
    }
    (Err(e), _) | (_, Err(e)) =>
      println(
        Json::object({
          "fixture": ToJson::to_json("office_panel_ldt"),
          "certified": ToJson::to_json(false),
          "error": ToJson::to_json(e),
        }).stringify(),
      )
  }
}
