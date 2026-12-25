///|
fn main {
  let doc = @ies.fixture_pendant_tilt_include()
  let metrics = @ies.analyze_ies(doc)
  let cert = @ies.audit_ies(doc)
  println(@ies.render_polar_svg(doc, metrics, cert))
}
