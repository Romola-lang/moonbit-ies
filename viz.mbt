///|
/// Escape XML/HTML special characters cleanly for safe SVG and HTML generation.
fn xml_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 16)
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c == 38 {
      sb.write_string("&amp;")
    } else if c == 60 {
      sb.write_string("&lt;")
    } else if c == 62 {
      sb.write_string("&gt;")
    } else if c == 34 {
      sb.write_string("&quot;")
    } else if c == 39 {
      sb.write_string("&#39;")
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
/// Compute a clean rounded radial axis maximum (`1, 2, 2.5, 5, 10 * 10^k`) for polar plots.
fn nice_axis_max(peak : Double) -> Double {
  if peak <= 0.0 || !is_finite_double(peak) {
    return 100.0
  }
  let mut scale = 1.0
  while scale * 10.0 < peak {
    scale = scale * 10.0
  }
  while scale > peak && scale > 1.0e-6 {
    scale = scale / 10.0
  }
  let norm = peak / scale
  let nice = if norm <= 1.0 {
    1.0
  } else if norm <= 1.5 {
    1.5
  } else if norm <= 2.0 {
    2.0
  } else if norm <= 2.5 {
    2.5
  } else if norm <= 4.0 {
    4.0
  } else if norm <= 5.0 {
    5.0
  } else if norm <= 8.0 {
    8.0
  } else {
    10.0
  }
  nice * scale
}

///|
/// Convert a polar photometric coordinate `(gamma_deg, cd)` on the right (`side=+1`) or left
/// (`side=-1`) half-plane to SVG `(x, y)` coordinates (`0°` nadir at bottom, `180°` zenith at top).
fn polar_to_xy(
  cx : Double,
  cy : Double,
  radius : Double,
  r_max : Double,
  gamma_deg : Double,
  cd : Double,
  side : Double,
) -> (Double, Double) {
  let frac = if r_max > 0.0 { cd / r_max } else { 0.0 }
  let clamped = if frac > 1.0 { 1.0 } else if frac < 0.0 { 0.0 } else { frac }
  let r = clamped * radius
  let g_rad = gamma_deg * DEG_TO_RAD
  let x = cx + side * r * @math.sin(g_rad)
  let y = cy + r * @math.cos(g_rad)
  (x, y)
}

///|
/// Build an SVG polyline/polygon path string for a dual-half C-plane (`c_right` and `c_left`).
fn build_polar_curve_points(
  doc : IesDocument,
  cx : Double,
  cy : Double,
  radius : Double,
  r_max : Double,
  c_right : Double,
  c_left : Double,
) -> String {
  let sb = StringBuilder(capacity=2048)
  let mut first = true
  // Right half: gamma 0° -> 180° step 2°
  for step in 0..<=90 {
    let g = (step * 2).to_double()
    let cd = sample_candela(doc, g, c_right)
    let (x, y) = polar_to_xy(cx, cy, radius, r_max, g, cd, 1.0)
    if !first {
      sb.write_char(' ')
    }
    sb.write_string(format_fixed(x, 1))
    sb.write_char(',')
    sb.write_string(format_fixed(y, 1))
    first = false
  }
  // Left half: gamma 178° -> 0° step 2°
  let mut step = 89
  while step >= 0 {
    let g = (step * 2).to_double()
    let cd = sample_candela(doc, g, c_left)
    let (x, y) = polar_to_xy(cx, cy, radius, r_max, g, cd, -1.0)
    sb.write_char(' ')
    sb.write_string(format_fixed(x, 1))
    sb.write_char(',')
    sb.write_string(format_fixed(y, 1))
    step = step - 1
  }
  sb.to_string()
}

///|
/// Render a zero-dependency pure MoonBit SVG dual-plane Polar Candela Distribution Curve
/// (C0–C180 & C90–C270) with integrated photometric telemetry and audit badge.
pub fn render_polar_svg(
  doc : IesDocument,
  metrics : PhotometryMetrics,
  cert : IesAuditCertificate,
  title~ : String = "",
) -> String {
  let chart_title = if title.length() > 0 { title } else { doc.display_name() }
  let w = 920
  let h = 560
  let cx = 290.0
  let cy = 295.0
  let radius = 210.0
  let r_max = nice_axis_max(metrics.peak_candela)

  let sb = StringBuilder(capacity=8192)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"" +
    w.to_string() +
    "\" height=\"" +
    h.to_string() +
    "\" viewBox=\"0 0 " +
    w.to_string() +
    " " +
    h.to_string() +
    "\">\n",
  )
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#0f172a\" rx=\"10\"/>\n",
  )

  // Title & header bar
  sb.write_string(
    "  <text x=\"28\" y=\"34\" fill=\"#f8fafc\" font-family=\"ui-sans-serif,system-ui,sans-serif\" font-size=\"18\" font-weight=\"700\">" +
    xml_escape(chart_title) +
    "</text>\n",
  )
  sb.write_string(
    "  <text x=\"28\" y=\"54\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"12\">" +
    xml_escape(cert.format) +
    " | Polar Candela Distribution (cd) | C0-C180 &amp; C90-C270</text>\n",
  )

  // Audit status badge
  let badge_bg = if cert.certified { "#065f46" } else { "#7f1d1d" }
  let badge_fg = if cert.certified { "#6ee7b7" } else { "#fca5a5" }
  let badge_txt = if cert.certified {
    "AUDIT CERTIFIED"
  } else {
    "AUDIT FAILED"
  }
  sb.write_string(
    "  <rect x=\"742\" y=\"18\" width=\"150\" height=\"28\" rx=\"14\" fill=\"" +
    badge_bg +
    "\"/>\n",
  )
  sb.write_string(
    "  <text x=\"817\" y=\"36\" text-anchor=\"middle\" fill=\"" +
    badge_fg +
    "\" font-family=\"ui-monospace,monospace\" font-size=\"12\" font-weight=\"700\">" +
    badge_txt +
    "</text>\n",
  )

  // Concentric candela rings (4 rings)
  for ring in 1..<=4 {
    let frac = ring.to_double() / 4.0
    let rr = radius * frac
    let cd_val = r_max * frac
    sb.write_string(
      "  <circle cx=\"" +
      format_fixed(cx, 1) +
      "\" cy=\"" +
      format_fixed(cy, 1) +
      "\" r=\"" +
      format_fixed(rr, 1) +
      "\" fill=\"none\" stroke=\"#334155\" stroke-width=\"1\" stroke-dasharray=\"3,3\"/>\n",
    )
    sb.write_string(
      "  <text x=\"" +
      format_fixed(cx + 4.0, 1) +
      "\" y=\"" +
      format_fixed(cy + rr - 3.0, 1) +
      "\" fill=\"#64748b\" font-family=\"ui-monospace,monospace\" font-size=\"10\">" +
      format_fixed(cd_val, 0) +
      " cd</text>\n",
    )
  }

  // Radial spokes every 30° on both left & right sides
  for deg_i in 0..<=6 {
    let g = (deg_i * 30).to_double()
    let (xr, yr) = polar_to_xy(cx, cy, radius, 1.0, g, 1.0, 1.0)
    sb.write_string(
      "  <line x1=\"" +
      format_fixed(cx, 1) +
      "\" y1=\"" +
      format_fixed(cy, 1) +
      "\" x2=\"" +
      format_fixed(xr, 1) +
      "\" y2=\"" +
      format_fixed(yr, 1) +
      "\" stroke=\"#1e293b\" stroke-width=\"1\"/>\n",
    )
    let (xlr, ylr) = polar_to_xy(cx, cy, radius + 18.0, 1.0, g, 1.0, 1.0)
    sb.write_string(
      "  <text x=\"" +
      format_fixed(xlr, 1) +
      "\" y=\"" +
      format_fixed(ylr + 4.0, 1) +
      "\" text-anchor=\"middle\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"11\">" +
      (deg_i * 30).to_string() +
      "&#176;</text>\n",
    )
    if deg_i > 0 && deg_i < 6 {
      let (xl, yl) = polar_to_xy(cx, cy, radius, 1.0, g, 1.0, -1.0)
      sb.write_string(
        "  <line x1=\"" +
        format_fixed(cx, 1) +
        "\" y1=\"" +
        format_fixed(cy, 1) +
        "\" x2=\"" +
        format_fixed(xl, 1) +
        "\" y2=\"" +
        format_fixed(yl, 1) +
        "\" stroke=\"#1e293b\" stroke-width=\"1\"/>\n",
      )
      let (xll, yll) = polar_to_xy(cx, cy, radius + 18.0, 1.0, g, 1.0, -1.0)
      sb.write_string(
        "  <text x=\"" +
        format_fixed(xll, 1) +
        "\" y=\"" +
        format_fixed(yll + 4.0, 1) +
        "\" text-anchor=\"middle\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"11\">" +
        (deg_i * 30).to_string() +
        "&#176;</text>\n",
      )
    }
  }

  // C0-C180 curve (cyan filled) & C90-C270 curve (amber dashed)
  let pts_c0 = build_polar_curve_points(doc, cx, cy, radius, r_max, 0.0, 180.0)
  let pts_c90 = build_polar_curve_points(
    doc, cx, cy, radius, r_max, 90.0, 270.0,
  )
  sb.write_string(
    "  <polygon points=\"" +
    pts_c0 +
    "\" fill=\"#38bdf8\" fill-opacity=\"0.22\" stroke=\"#38bdf8\" stroke-width=\"2.4\"/>\n",
  )
  sb.write_string(
    "  <polygon points=\"" +
    pts_c90 +
    "\" fill=\"#fb923c\" fill-opacity=\"0.12\" stroke=\"#fb923c\" stroke-width=\"2.0\" stroke-dasharray=\"6,4\"/>\n",
  )

  // Right-side telemetry panel
  sb.write_string(
    "  <rect x=\"556\" y=\"76\" width=\"336\" height=\"444\" rx=\"8\" fill=\"#1e293b\" stroke=\"#334155\" stroke-width=\"1\"/>\n",
  )
  // Legend
  sb.write_string(
    "  <line x1=\"574\" y1=\"104\" x2=\"606\" y2=\"104\" stroke=\"#38bdf8\" stroke-width=\"2.6\"/>\n",
  )
  sb.write_string(
    "  <text x=\"614\" y=\"108\" fill=\"#e2e8f0\" font-family=\"ui-monospace,monospace\" font-size=\"12\">C0-C180 Plane</text>\n",
  )
  sb.write_string(
    "  <line x1=\"740\" y1=\"104\" x2=\"772\" y2=\"104\" stroke=\"#fb923c\" stroke-width=\"2.2\" stroke-dasharray=\"6,4\"/>\n",
  )
  sb.write_string(
    "  <text x=\"780\" y=\"108\" fill=\"#e2e8f0\" font-family=\"ui-monospace,monospace\" font-size=\"12\">C90-C270</text>\n",
  )

  let rows : Array[(String, String)] = [
    ("Total Flux", format_fixed(metrics.total_lumens, 2) + " lm"),
    (
      "Down / Up Flux",
      format_fixed(metrics.downward_lumens, 1) +
      " / " +
      format_fixed(metrics.upward_lumens, 1) +
      " lm",
    ),
    (
      "LOR / DFF / UFF",
      format_fixed(metrics.lor_pct, 1) +
      "% / " +
      format_fixed(metrics.dff_pct, 1) +
      "% / " +
      format_fixed(metrics.uff_pct, 1) +
      "%",
    ),
    (
      "Power / Efficacy",
      format_fixed(metrics.input_watts, 1) +
      " W | " +
      format_fixed(metrics.efficacy_lm_per_w, 1) +
      " lm/W",
    ),
    (
      "Peak Candela",
      format_fixed(metrics.peak_candela, 1) +
      " cd @ (" +
      format_fixed(metrics.peak_vertical_deg, 1) +
      "deg, C" +
      format_fixed(metrics.peak_horizontal_deg, 0) +
      ")",
    ),
    ("Nadir Candela", format_fixed(metrics.nadir_candela, 1) + " cd"),
    (
      "Beam (50%)",
      "C0: " +
      format_fixed(metrics.beam_angle_c0_deg, 1) +
      "deg | C90: " +
      format_fixed(metrics.beam_angle_c90_deg, 1) +
      "deg",
    ),
    (
      "Field (10%)",
      "C0: " +
      format_fixed(metrics.field_angle_c0_deg, 1) +
      "deg | C90: " +
      format_fixed(metrics.field_angle_c90_deg, 1) +
      "deg",
    ),
    (
      "Spacing Crit.",
      "C0: " +
      format_fixed(metrics.spacing_criterion_c0, 2) +
      " | C90: " +
      format_fixed(metrics.spacing_criterion_c90, 2),
    ),
    ("CIE Flux Code", metrics.cie_flux_code.code_string),
    ("IES TM-15 BUG", metrics.bug_rating.rating_string),
    (
      "Audit Checks",
      cert.passed_checks.to_string() +
      "/" +
      cert.total_checks.to_string() +
      " passed",
    ),
  ]

  let mut y_row = 144
  for pair in rows {
    let (label, val) = pair
    sb.write_string(
      "  <text x=\"574\" y=\"" +
      y_row.to_string() +
      "\" fill=\"#94a3b8\" font-family=\"ui-sans-serif,system-ui,sans-serif\" font-size=\"12\">" +
      xml_escape(label) +
      "</text>\n",
    )
    sb.write_string(
      "  <text x=\"876\" y=\"" +
      y_row.to_string() +
      "\" text-anchor=\"end\" fill=\"#f8fafc\" font-family=\"ui-monospace,monospace\" font-size=\"12\">" +
      xml_escape(val) +
      "</text>\n",
    )
    sb.write_string(
      "  <line x1=\"574\" y1=\"" +
      (y_row + 8).to_string() +
      "\" x2=\"876\" y2=\"" +
      (y_row + 8).to_string() +
      "\" stroke=\"#334155\" stroke-width=\"0.6\"/>\n",
    )
    y_row = y_row + 29
  }

  sb.write_string(
    "  <text x=\"574\" y=\"506\" fill=\"#64748b\" font-family=\"ui-monospace,monospace\" font-size=\"9.5\">SHA-256: " +
    slice_string(cert.canonical_sha256_hex, 0, 36) +
    "...</text>\n",
  )
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Map a normalized intensity `t in [0.0, 1.0]` to an RGB hex color (perceptual thermal scale).
fn thermal_hex_color(t : Double) -> String {
  let clamped = if t < 0.0 { 0.0 } else if t > 1.0 { 1.0 } else { t }
  // 5-stop Viridis/Inferno inspired palette: deep navy -> teal -> emerald -> amber -> bright yellow
  let stops : Array[(Double, Int32, Int32, Int32)] = [
    (0.0, 15, 23, 66),
    (0.25, 29, 78, 137),
    (0.50, 16, 152, 136),
    (0.75, 245, 158, 11),
    (1.0, 254, 240, 138),
  ]
  let mut idx = 0
  while idx + 1 < stops.length() && clamped > stops[idx + 1].0 {
    idx = idx + 1
  }
  let (t0, r0, g0, b0) = stops[idx]
  let (t1, r1, g1, b1) = stops[if idx + 1 < stops.length() {
      idx + 1
    } else {
      idx
    }]
  let f = if t1 > t0 { (clamped - t0) / (t1 - t0) } else { 0.0 }
  let r = r0 + @math.round((r1 - r0).to_double() * f).to_int()
  let g = g0 + @math.round((g1 - g0).to_double() * f).to_int()
  let b = b0 + @math.round((b1 - b0).to_double() * f).to_int()
  let hex = "0123456789abcdef"
  let sb = StringBuilder(capacity=7)
  sb.write_char('#')
  fn push_byte(v : Int32) -> Unit {
    let c = if v < 0 { 0 } else if v > 255 { 255 } else { v }
    sb.write_char(hex[(c >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[c & 0xF].to_int().unsafe_to_char())
  }

  push_byte(r)
  push_byte(g)
  push_byte(b)
  sb.to_string()
}

///|
/// Render a zero-dependency pure MoonBit SVG 2D Iso-Lux Working-Plane Illuminance Heatmap.
pub fn render_isolux_svg(
  grid : IlluminanceGridResult,
  title~ : String = "Horizontal Illuminance Grid (lux)",
) -> String {
  let w = 860
  let h = 560
  let plot_x = 76.0
  let plot_y = 82.0
  let plot_w = 610.0
  let plot_h = 410.0
  let nx = grid.spec.nx
  let ny = grid.spec.ny
  let cell_w = plot_w / nx.to_double()
  let cell_h = plot_h / ny.to_double()
  let span_lux = grid.max_lux - grid.min_lux

  let sb = StringBuilder(capacity=8192)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"" +
    w.to_string() +
    "\" height=\"" +
    h.to_string() +
    "\" viewBox=\"0 0 " +
    w.to_string() +
    " " +
    h.to_string() +
    "\">\n",
  )
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#0f172a\" rx=\"10\"/>\n",
  )
  sb.write_string(
    "  <text x=\"28\" y=\"34\" fill=\"#f8fafc\" font-family=\"ui-sans-serif,system-ui,sans-serif\" font-size=\"18\" font-weight=\"700\">" +
    xml_escape(title) +
    "</text>\n",
  )
  sb.write_string(
    "  <text x=\"28\" y=\"56\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"12\">E_min=" +
    format_fixed(grid.min_lux, 1) +
    " lx | E_avg=" +
    format_fixed(grid.avg_lux, 1) +
    " lx | E_max=" +
    format_fixed(grid.max_lux, 1) +
    " lx | U0=" +
    format_fixed(grid.uniformity_u0, 3) +
    " | Ud=" +
    format_fixed(grid.uniformity_ud, 3) +
    "</text>\n",
  )

  // Draw heatmap cells (Y increases upward on plot)
  let show_labels = nx <= 12 && ny <= 12
  for iy in 0..<ny {
    for ix in 0..<nx {
      let lux = grid.lux_grid[iy][ix]
      let norm = if span_lux > 1.0e-9 {
        (lux - grid.min_lux) / span_lux
      } else {
        0.5
      }
      let fill = thermal_hex_color(norm)
      let x = plot_x + ix.to_double() * cell_w
      let y = plot_y + (ny - 1 - iy).to_double() * cell_h
      sb.write_string(
        "  <rect x=\"" +
        format_fixed(x, 1) +
        "\" y=\"" +
        format_fixed(y, 1) +
        "\" width=\"" +
        format_fixed(cell_w + 0.4, 1) +
        "\" height=\"" +
        format_fixed(cell_h + 0.4, 1) +
        "\" fill=\"" +
        fill +
        "\" stroke=\"#0f172a\" stroke-width=\"0.4\"/>\n",
      )
      if show_labels {
        let txt_color = if norm > 0.65 { "#0f172a" } else { "#f8fafc" }
        sb.write_string(
          "  <text x=\"" +
          format_fixed(x + 0.5 * cell_w, 1) +
          "\" y=\"" +
          format_fixed(y + 0.5 * cell_h + 4.0, 1) +
          "\" text-anchor=\"middle\" fill=\"" +
          txt_color +
          "\" font-family=\"ui-monospace,monospace\" font-size=\"10\">" +
          format_fixed(lux, 0) +
          "</text>\n",
        )
      }
    }
  }

  // Plot border and axis labels
  sb.write_string(
    "  <rect x=\"" +
    format_fixed(plot_x, 1) +
    "\" y=\"" +
    format_fixed(plot_y, 1) +
    "\" width=\"" +
    format_fixed(plot_w, 1) +
    "\" height=\"" +
    format_fixed(plot_h, 1) +
    "\" fill=\"none\" stroke=\"#94a3b8\" stroke-width=\"1.2\"/>\n",
  )

  // Luminaire position markers
  let x_span = grid.spec.x_max_m - grid.spec.x_min_m
  let y_span = grid.spec.y_max_m - grid.spec.y_min_m
  for pos in grid.luminaire_positions {
    let (lx, ly, _lz, label) = pos
    let fx = if x_span > 1.0e-9 {
      (lx - grid.spec.x_min_m) / x_span
    } else {
      0.5
    }
    let fy = if y_span > 1.0e-9 {
      (ly - grid.spec.y_min_m) / y_span
    } else {
      0.5
    }
    if fx >= 0.0 && fx <= 1.0 && fy >= 0.0 && fy <= 1.0 {
      let px = plot_x + fx * plot_w
      let py = plot_y + (1.0 - fy) * plot_h
      sb.write_string(
        "  <circle cx=\"" +
        format_fixed(px, 1) +
        "\" cy=\"" +
        format_fixed(py, 1) +
        "\" r=\"6\" fill=\"#ffffff\" stroke=\"#0f172a\" stroke-width=\"2\"/>\n",
      )
      sb.write_string(
        "  <text x=\"" +
        format_fixed(px + 9.0, 1) +
        "\" y=\"" +
        format_fixed(py - 6.0, 1) +
        "\" fill=\"#ffffff\" font-family=\"ui-monospace,monospace\" font-size=\"10\" font-weight=\"700\">" +
        xml_escape(label) +
        "</text>\n",
      )
    }
  }

  // Axis range annotations
  sb.write_string(
    "  <text x=\"" +
    format_fixed(plot_x, 1) +
    "\" y=\"" +
    format_fixed(plot_y + plot_h + 20.0, 1) +
    "\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"11\">X=" +
    format_fixed(grid.spec.x_min_m, 1) +
    " m</text>\n",
  )
  sb.write_string(
    "  <text x=\"" +
    format_fixed(plot_x + plot_w, 1) +
    "\" y=\"" +
    format_fixed(plot_y + plot_h + 20.0, 1) +
    "\" text-anchor=\"end\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"11\">X=" +
    format_fixed(grid.spec.x_max_m, 1) +
    " m</text>\n",
  )
  sb.write_string(
    "  <text x=\"68\" y=\"" +
    format_fixed(plot_y + 10.0, 1) +
    "\" text-anchor=\"end\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"11\">" +
    format_fixed(grid.spec.y_max_m, 1) +
    "m</text>\n",
  )
  sb.write_string(
    "  <text x=\"68\" y=\"" +
    format_fixed(plot_y + plot_h, 1) +
    "\" text-anchor=\"end\" fill=\"#94a3b8\" font-family=\"ui-monospace,monospace\" font-size=\"11\">" +
    format_fixed(grid.spec.y_min_m, 1) +
    "m</text>\n",
  )

  // Vertical colorbar legend on the right
  let bar_x = 716.0
  let bar_w = 24.0
  let steps = 40
  let seg_h = plot_h / steps.to_double()
  for s in 0..<steps {
    let frac = 1.0 - s.to_double() / (steps - 1).to_double()
    let col = thermal_hex_color(frac)
    let sy = plot_y + s.to_double() * seg_h
    sb.write_string(
      "  <rect x=\"" +
      format_fixed(bar_x, 1) +
      "\" y=\"" +
      format_fixed(sy, 1) +
      "\" width=\"" +
      format_fixed(bar_w, 1) +
      "\" height=\"" +
      format_fixed(seg_h + 0.5, 1) +
      "\" fill=\"" +
      col +
      "\"/>\n",
    )
  }
  sb.write_string(
    "  <rect x=\"" +
    format_fixed(bar_x, 1) +
    "\" y=\"" +
    format_fixed(plot_y, 1) +
    "\" width=\"" +
    format_fixed(bar_w, 1) +
    "\" height=\"" +
    format_fixed(plot_h, 1) +
    "\" fill=\"none\" stroke=\"#94a3b8\" stroke-width=\"1\"/>\n",
  )
  for tick in 0..<=4 {
    let frac = 1.0 - tick.to_double() / 4.0
    let val = grid.min_lux + frac * span_lux
    let ty = plot_y + tick.to_double() / 4.0 * plot_h + 4.0
    sb.write_string(
      "  <text x=\"" +
      format_fixed(bar_x + bar_w + 8.0, 1) +
      "\" y=\"" +
      format_fixed(ty, 1) +
      "\" fill=\"#e2e8f0\" font-family=\"ui-monospace,monospace\" font-size=\"11\">" +
      format_fixed(val, 1) +
      " lx</text>\n",
    )
  }

  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render a complete self-contained offline HTML5 Photometric Datasheet Report embedding the
/// Polar Candela SVG, optional Iso-Lux Heatmap SVG, TM-15 BUG breakdown, 10-degree zonal table,
/// and independent Audit Certificate verification checks.
pub fn render_report_html(
  doc : IesDocument,
  metrics : PhotometryMetrics,
  cert : IesAuditCertificate,
  grid~ : IlluminanceGridResult? = None,
  title~ : String = "",
) -> String {
  let page_title = if title.length() > 0 { title } else { doc.display_name() }
  let polar_svg = render_polar_svg(doc, metrics, cert, title=page_title)
  let sb = StringBuilder(capacity=16384)
  sb.write_string("<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n")
  sb.write_string("  <meta charset=\"utf-8\"/>\n")
  sb.write_string(
    "  <title>" +
    xml_escape(page_title) +
    " — MoonBit IES Photometric Report</title>\n",
  )
  sb.write_string("  <style>\n")
  sb.write_string(
    "    body{margin:0;padding:24px;background:#020617;color:#e2e8f0;font-family:ui-sans-serif,system-ui,sans-serif;line-height:1.5}\n",
  )
  sb.write_string("    .wrap{max-width:980px;margin:0 auto}\n")
  sb.write_string("    h1{margin:0 0 6px;font-size:24px;color:#f8fafc}\n")
  sb.write_string(
    "    h2{margin:28px 0 12px;font-size:16px;color:#38bdf8;border-bottom:1px solid #1e293b;padding-bottom:6px}\n",
  )
  sb.write_string(
    "    .meta{color:#94a3b8;font-family:ui-monospace,monospace;font-size:12px;margin-bottom:18px}\n",
  )
  sb.write_string(
    "    .card{background:#0f172a;border:1px solid #1e293b;border-radius:10px;padding:16px;margin-bottom:18px;overflow-x:auto}\n",
  )
  sb.write_string(
    "    table{width:100%;border-collapse:collapse;font-size:13px;font-family:ui-monospace,monospace}\n",
  )
  sb.write_string(
    "    th,td{padding:7px 10px;border-bottom:1px solid #1e293b;text-align:left}\n",
  )
  sb.write_string("    th{color:#94a3b8;font-weight:600}\n")
  sb.write_string(
    "    .pass{color:#34d399;font-weight:700}.fail{color:#f87171;font-weight:700}\n",
  )
  sb.write_string("  </style>\n</head>\n<body>\n<div class=\"wrap\">\n")
  sb.write_string("  <h1>" + xml_escape(page_title) + "</h1>\n")
  sb.write_string(
    "  <div class=\"meta\">Format: " +
    xml_escape(cert.format) +
    " | BUG: " +
    xml_escape(metrics.bug_rating.rating_string) +
    " | CIE: " +
    xml_escape(metrics.cie_flux_code.code_string) +
    " | SHA-256: " +
    xml_escape(cert.canonical_sha256_hex) +
    "</div>\n",
  )
  sb.write_string("  <div class=\"card\">\n" + polar_svg + "  </div>\n")

  match grid {
    Some(g) => {
      let iso_svg = render_isolux_svg(
        g,
        title=page_title + " — Horizontal Iso-Lux Working Plane",
      )
      sb.write_string("  <h2>2D Working-Plane Iso-Lux Heatmap</h2>\n")
      sb.write_string("  <div class=\"card\">\n" + iso_svg + "  </div>\n")
    }
    None => ()
  }

  // IES TM-15 BUG Zonal Breakdown Table
  let bug = metrics.bug_rating
  sb.write_string(
    "  <h2>IES TM-15 BUG Rating (" + xml_escape(bug.rating_string) + ")</h2>\n",
  )
  sb.write_string(
    "  <div class=\"card\"><table><thead><tr><th>Zone</th><th>Angular Span</th><th>Lumens (lm)</th><th>Share (%)</th></tr></thead><tbody>\n",
  )
  let bug_rows : Array[(String, String, Double)] = [
    ("FL (Forward Low)", "0°-30°, C0°-180°", bug.fl_lumens),
    ("FM (Forward Mid)", "30°-60°, C0°-180°", bug.fm_lumens),
    ("FH (Forward High)", "60°-80°, C0°-180°", bug.fh_lumens),
    ("FVH (Forward Very High)", "80°-90°, C0°-180°", bug.fvh_lumens),
    ("BL (Back Low)", "0°-30°, C180°-360°", bug.bl_lumens),
    ("BM (Back Mid)", "30°-60°, C180°-360°", bug.bm_lumens),
    ("BH (Back High)", "60°-80°, C180°-360°", bug.bh_lumens),
    ("BVH (Back Very High)", "80°-90°, C180°-360°", bug.bvh_lumens),
    ("UL (Uplight Low)", "90°-100°, C0°-360°", bug.ul_lumens),
    ("UH (Uplight High)", "100°-180°, C0°-360°", bug.uh_lumens),
  ]
  for r in bug_rows {
    let (zname, span, lm) = r
    let pct = if metrics.total_lumens > 0.0 {
      lm / metrics.total_lumens * 100.0
    } else {
      0.0
    }
    sb.write_string(
      "    <tr><td>" +
      xml_escape(zname) +
      "</td><td>" +
      xml_escape(span) +
      "</td><td>" +
      format_fixed(lm, 2) +
      "</td><td>" +
      format_fixed(pct, 2) +
      "%</td></tr>\n",
    )
  }
  sb.write_string("  </tbody></table></div>\n")

  // Audit Certificate Table
  sb.write_string("  <h2>Independent Photometric Audit Certificate</h2>\n")
  sb.write_string(
    "  <div class=\"card\"><table><thead><tr><th>Check</th><th>Status</th><th>Measured</th><th>Threshold</th><th>Detail</th></tr></thead><tbody>\n",
  )
  for c in cert.checks {
    let cls = if c.passed { "pass" } else { "fail" }
    let st = if c.passed { "PASS" } else { "FAIL" }
    sb.write_string(
      "    <tr><td>" +
      xml_escape(c.name) +
      "</td><td class=\"" +
      cls +
      "\">" +
      st +
      "</td><td>" +
      xml_escape(c.measured) +
      "</td><td>" +
      xml_escape(c.threshold) +
      "</td><td>" +
      xml_escape(c.detail) +
      "</td></tr>\n",
    )
  }
  sb.write_string("  </tbody></table></div>\n")
  sb.write_string("</div>\n</body>\n</html>\n")
  sb.to_string()
}
