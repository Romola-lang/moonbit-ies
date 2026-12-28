///|
const SCHEMA_V1 : String = "moonbit.ies.v1"

///|
fn error_envelope(e : @ies.PhotometryError) -> Json {
  {
    "ok": ToJson::to_json(false),
    "schema": ToJson::to_json(SCHEMA_V1),
    "error": ToJson::to_json(e),
  }
}

///|
fn detect_is_ies(text : String, format_hint : String) -> Bool {
  if format_hint == "ies" {
    return true
  }
  if format_hint == "ldt" {
    return false
  }
  // Auto-detect from first line after optional UTF-8 BOM
  let start = if text.length() > 0 && text[0].to_int() == 0xFEFF {
    1
  } else {
    0
  }
  let sb = StringBuilder(capacity=32)
  let mut i = start
  while i < text.length() {
    let c = text[i].to_int()
    if c == 10 || c == 13 {
      break
    }
    sb.write_char(c.unsafe_to_char())
    i = i + 1
  }
  let first = sb.to_string()
  first.contains("IESNA") || first.contains("ANSI/IES")
}

///|
fn parse_as_ies(
  text : String,
  format_hint : String,
) -> Result[(@ies.IesDocument, String), @ies.PhotometryError] {
  if detect_is_ies(text, format_hint) {
    match @ies.parse_ies(text) {
      Ok(doc) => Ok((doc, "ies"))
      Err(e) => Err(e)
    }
  } else {
    match @ies.parse_ldt(text) {
      Err(e) => Err(e)
      Ok(ldt) =>
        match @ies.ldt_to_ies(ldt) {
          Ok(ies) => Ok((ies, "ldt"))
          Err(e) => Err(e)
        }
    }
  }
}

///|
/// Inspect an `.ies` or `.ldt` photometric document and return structured JSON metadata.
#export_name("inspect_json")
pub fn inspect_json(text : String, format_hint : String) -> String {
  let out : Json = if detect_is_ies(text, format_hint) {
    match @ies.parse_ies(text) {
      Err(e) => error_envelope(e)
      Ok(doc) => {
        let canonical = @ies.serialize_ies(doc)
        {
          "ok": ToJson::to_json(true),
          "schema": ToJson::to_json(SCHEMA_V1),
          "format": ToJson::to_json("ies"),
          "version": ToJson::to_json(doc.version.header_string()),
          "luminaire_name": ToJson::to_json(doc.display_name()),
          "photometric_type": ToJson::to_json(doc.photometric_type),
          "units_type": ToJson::to_json(doc.units_type),
          "symmetry": ToJson::to_json(doc.symmetry),
          "num_lamps": ToJson::to_json(doc.num_lamps),
          "lumens_per_lamp": ToJson::to_json(doc.lumens_per_lamp),
          "is_absolute_photometry": ToJson::to_json(doc.lumens_per_lamp < 0.0),
          "candela_multiplier": ToJson::to_json(doc.candela_multiplier),
          "input_watts": ToJson::to_json(doc.input_watts),
          "dimensions_m": {
            "width": ToJson::to_json(doc.width_m),
            "length": ToJson::to_json(doc.length_m),
            "height": ToJson::to_json(doc.height_m),
          },
          "num_vertical_angles": ToJson::to_json(doc.vertical_angles.length()),
          "num_horizontal_angles": ToJson::to_json(
            doc.horizontal_angles.length(),
          ),
          "tilt": ToJson::to_json(doc.tilt),
          "keywords": ToJson::to_json(doc.keywords),
          "canonical_sha256_hex": ToJson::to_json(
            @ies.sha256_string_hex(canonical),
          ),
        }
      }
    }
  } else {
    match @ies.parse_ldt(text) {
      Err(e) => error_envelope(e)
      Ok(ldt) => {
        let canonical = @ies.serialize_ldt(ldt)
        {
          "ok": ToJson::to_json(true),
          "schema": ToJson::to_json(SCHEMA_V1),
          "format": ToJson::to_json("ldt"),
          "company_id": ToJson::to_json(ldt.company_id),
          "luminaire_name": ToJson::to_json(ldt.luminaire_name),
          "luminaire_number": ToJson::to_json(ldt.luminaire_number),
          "ityp": ToJson::to_json(ldt.ityp),
          "isym": ToJson::to_json(ldt.isym),
          "mc": ToJson::to_json(ldt.mc),
          "dc": ToJson::to_json(ldt.dc),
          "ng": ToJson::to_json(ldt.ng),
          "dg": ToJson::to_json(ldt.dg),
          "dff": ToJson::to_json(ldt.dff),
          "lorl": ToJson::to_json(ldt.lorl),
          "cff": ToJson::to_json(ldt.cff),
          "total_lamp_lumens": ToJson::to_json(ldt.total_lamp_lumens()),
          "total_watts": ToJson::to_json(ldt.total_watts()),
          "dimensions_mm": {
            "length": ToJson::to_json(ldt.length_mm),
            "width": ToJson::to_json(ldt.width_mm),
            "height": ToJson::to_json(ldt.height_mm),
          },
          "lamp_sets": ToJson::to_json(ldt.lamp_sets),
          "canonical_sha256_hex": ToJson::to_json(
            @ies.sha256_string_hex(canonical),
          ),
        }
      }
    }
  }
  out.stringify()
}

///|
/// Convert between ANSI/IESNA LM-63 (`.ies`) and European EULUMDAT (`.ldt`) losslessly.
#export_name("convert_json")
pub fn convert_json(
  text : String,
  from_fmt : String,
  to_fmt : String,
) -> String {
  let out : Json = match parse_as_ies(text, from_fmt) {
    Err(e) => error_envelope(e)
    Ok((ies_doc, src_fmt)) =>
      if to_fmt == "ldt" {
        match @ies.ies_to_ldt(ies_doc) {
          Err(e) => error_envelope(e)
          Ok(ldt) => {
            let rendered = @ies.serialize_ldt(ldt)
            let m_src = @ies.analyze_ies(ies_doc)
            match @ies.analyze_ldt(ldt) {
              Err(e) => error_envelope(e)
              Ok(m_dst) =>
                {
                  "ok": ToJson::to_json(true),
                  "schema": ToJson::to_json(SCHEMA_V1),
                  "source_format": ToJson::to_json(src_fmt),
                  "target_format": ToJson::to_json("ldt"),
                  "source_lumens": ToJson::to_json(m_src.total_lumens),
                  "target_lumens": ToJson::to_json(m_dst.total_lumens),
                  "flux_rel_diff": ToJson::to_json(
                    (m_src.total_lumens - m_dst.total_lumens).abs() /
                    (if m_src.total_lumens > 1.0 {
                      m_src.total_lumens
                    } else {
                      1.0
                    }),
                  ),
                  "sha256_hex": ToJson::to_json(
                    @ies.sha256_string_hex(rendered),
                  ),
                  "content": ToJson::to_json(rendered),
                }
            }
          }
        }
      } else if to_fmt == "ies" {
        let rendered = @ies.serialize_ies(ies_doc)
        let m_dst = @ies.analyze_ies(ies_doc)
        {
          "ok": ToJson::to_json(true),
          "schema": ToJson::to_json(SCHEMA_V1),
          "source_format": ToJson::to_json(src_fmt),
          "target_format": ToJson::to_json("ies"),
          "source_lumens": ToJson::to_json(m_dst.total_lumens),
          "target_lumens": ToJson::to_json(m_dst.total_lumens),
          "flux_rel_diff": ToJson::to_json(0.0),
          "sha256_hex": ToJson::to_json(@ies.sha256_string_hex(rendered)),
          "content": ToJson::to_json(rendered),
        }
      } else {
        error_envelope(
          @ies.PhotometryError::UnsupportedConversion(
            "Target format must be 'ies' or 'ldt', got '" + to_fmt + "'",
          ),
        )
      }
  }
  out.stringify()
}

///|
/// Compute full spherical luminous flux, LOR/DFF/UFF, Beam/Field angles, SC, CIE Flux Code, and TM-15 BUG rating.
#export_name("flux_json")
pub fn flux_json(
  text : String,
  format_hint : String,
  tilt_deg : Double,
) -> String {
  let out : Json = match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e)
    Ok((ies_doc, src_fmt)) => {
      let metrics = @ies.analyze_ies(ies_doc, tilt_deg~)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "format": ToJson::to_json(src_fmt),
        "luminaire_name": ToJson::to_json(ies_doc.display_name()),
        "tilt_deg": ToJson::to_json(tilt_deg),
        "metrics": ToJson::to_json(metrics),
      }
    }
  }
  out.stringify()
}

///|
/// Compute a 2D horizontal working-plane illuminance grid from a centered luminaire placement.
#export_name("illuminance_json")
pub fn illuminance_json(
  text : String,
  format_hint : String,
  x_min : Double,
  x_max : Double,
  y_min : Double,
  y_max : Double,
  z_plane : Double,
  mount_z : Double,
  nx : Int32,
  ny : Int32,
  maintenance_factor : Double,
  yaw_deg : Double,
) -> String {
  let out : Json = match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e)
    Ok((ies_doc, src_fmt)) => {
      let cx = 0.5 * (x_min + x_max)
      let cy = 0.5 * (y_min + y_max)
      let placements : Array[@ies.LuminairePlacement] = [
        {
          label: "L1",
          doc: ies_doc,
          x_m: cx,
          y_m: cy,
          z_m: mount_z,
          yaw_deg,
          maintenance_factor,
        },
      ]
      let spec : @ies.IlluminanceGridSpec = {
        x_min_m: x_min,
        x_max_m: x_max,
        y_min_m: y_min,
        y_max_m: y_max,
        z_plane_m: z_plane,
        nx,
        ny,
      }
      match @ies.compute_illuminance_grid(placements, spec) {
        Err(e) => error_envelope(e)
        Ok(grid) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "format": ToJson::to_json(src_fmt),
            "luminaire_name": ToJson::to_json(ies_doc.display_name()),
            "grid": ToJson::to_json(grid),
          }
      }
    }
  }
  out.stringify()
}

///|
/// Run independent photometric integrity and flux conservation audit returning an `IesAuditCertificate`.
#export_name("audit_json")
pub fn audit_json(
  text : String,
  format_hint : String,
  min_lor : Double,
  max_lor : Double,
  min_efficacy : Double,
  max_closure_rel : Double,
  max_ldt_drift : Double,
) -> String {
  let cfg : @ies.AuditConfig = {
    min_lor_pct: min_lor,
    max_lor_pct: max_lor,
    min_efficacy_lm_per_w: min_efficacy,
    max_closure_rel_err: max_closure_rel,
    max_ldt_header_drift_pct: max_ldt_drift,
  }
  let out : Json = if detect_is_ies(text, format_hint) {
    match @ies.parse_ies(text) {
      Err(e) => error_envelope(e)
      Ok(doc) => {
        let cert = @ies.audit_ies(doc, config=cfg)
        {
          "ok": ToJson::to_json(true),
          "schema": ToJson::to_json(SCHEMA_V1),
          "audit": ToJson::to_json(cert),
        }
      }
    }
  } else {
    match @ies.parse_ldt(text) {
      Err(e) => error_envelope(e)
      Ok(ldt) =>
        match @ies.audit_ldt(ldt, config=cfg) {
          Err(e) => error_envelope(e)
          Ok(cert) =>
            {
              "ok": ToJson::to_json(true),
              "schema": ToJson::to_json(SCHEMA_V1),
              "audit": ToJson::to_json(cert),
            }
        }
    }
  }
  out.stringify()
}

///|
/// Compare two photometric files (`.ies` or `.ldt`) and return a `PhotometryDiffReport`.
#export_name("diff_json")
pub fn diff_json(
  text_a : String,
  fmt_a : String,
  text_b : String,
  fmt_b : String,
  max_candela_rel : Double,
  max_flux_rel : Double,
) -> String {
  let out : Json = match parse_as_ies(text_a, fmt_a) {
    Err(e) => error_envelope(e)
    Ok((doc_a, _)) =>
      match parse_as_ies(text_b, fmt_b) {
        Err(e) => error_envelope(e)
        Ok((doc_b, _)) => {
          let report = @ies.diff_photometry(
            doc_a,
            doc_b,
            max_candela_rel_tol=max_candela_rel,
            max_flux_rel_tol=max_flux_rel,
          )
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "diff": ToJson::to_json(report),
          }
        }
      }
  }
  out.stringify()
}

///|
/// Render Polar Candela SVG chart (or JSON error envelope on parse failure).
#export_name("render_svg_polar")
pub fn render_svg_polar(
  text : String,
  format_hint : String,
  title : String,
) -> String {
  match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e).stringify()
    Ok((doc, _)) => {
      let metrics = @ies.analyze_ies(doc)
      let cert = @ies.audit_ies(doc)
      @ies.render_polar_svg(doc, metrics, cert, title~)
    }
  }
}

///|
/// Render 2D Working-Plane Iso-Lux Heatmap SVG chart (or JSON error envelope).
#export_name("render_svg_isolux")
pub fn render_svg_isolux(
  text : String,
  format_hint : String,
  title : String,
  x_min : Double,
  x_max : Double,
  y_min : Double,
  y_max : Double,
  z_plane : Double,
  mount_z : Double,
  nx : Int32,
  ny : Int32,
  maintenance_factor : Double,
  yaw_deg : Double,
) -> String {
  match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e).stringify()
    Ok((doc, _)) => {
      let placements : Array[@ies.LuminairePlacement] = [
        {
          label: "L1",
          doc,
          x_m: 0.5 * (x_min + x_max),
          y_m: 0.5 * (y_min + y_max),
          z_m: mount_z,
          yaw_deg,
          maintenance_factor,
        },
      ]
      let spec : @ies.IlluminanceGridSpec = {
        x_min_m: x_min,
        x_max_m: x_max,
        y_min_m: y_min,
        y_max_m: y_max,
        z_plane_m: z_plane,
        nx,
        ny,
      }
      match @ies.compute_illuminance_grid(placements, spec) {
        Err(e) => error_envelope(e).stringify()
        Ok(grid) => {
          let label = if title.length() > 0 {
            title
          } else {
            doc.display_name() + " — Iso-Lux Grid (lux)"
          }
          @ies.render_isolux_svg(grid, title=label)
        }
      }
    }
  }
}

///|
/// Render self-contained offline HTML5 Photometric Datasheet Report (or JSON error envelope).
#export_name("render_html_report")
pub fn render_html_report(
  text : String,
  format_hint : String,
  title : String,
  with_grid : Bool,
  mount_z : Double,
) -> String {
  match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e).stringify()
    Ok((doc, _)) => {
      let metrics = @ies.analyze_ies(doc)
      let cert = @ies.audit_ies(doc)
      let grid : @ies.IlluminanceGridResult? = if with_grid {
        match doc.photometric_type {
          TypeC =>
            match
              @ies.compute_illuminance_grid(
                [
                  {
                    label: "L1",
                    doc,
                    x_m: 3.0,
                    y_m: 3.0,
                    z_m: mount_z,
                    yaw_deg: 0.0,
                    maintenance_factor: 0.85,
                  },
                ],
                {
                  x_min_m: 0.0,
                  x_max_m: 6.0,
                  y_min_m: 0.0,
                  y_max_m: 6.0,
                  z_plane_m: 0.75,
                  nx: 9,
                  ny: 9,
                },
              ) {
              Ok(g) => Some(g)
              Err(_) => None
            }
          TypeB | TypeA => None
        }
      } else {
        None
      }
      @ies.render_report_html(doc, metrics, cert, grid~, title~)
    }
  }
}

///|
/// Compute a 2D horizontal working-plane illuminance grid from a regular `cols x rows` luminaire array.
#export_name("illuminance_array_json")
pub fn illuminance_array_json(
  text : String,
  format_hint : String,
  x_min : Double,
  x_max : Double,
  y_min : Double,
  y_max : Double,
  z_plane : Double,
  mount_z : Double,
  nx : Int32,
  ny : Int32,
  cols : Int32,
  rows : Int32,
  maintenance_factor : Double,
  yaw_deg : Double,
) -> String {
  let out : Json = match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e)
    Ok((ies_doc, src_fmt)) =>
      match
        @ies.generate_rectangular_layout(
          ies_doc,
          x_min,
          x_max,
          y_min,
          y_max,
          mount_z,
          cols,
          rows,
          yaw_deg~,
          maintenance_factor~,
        ) {
        Err(e) => error_envelope(e)
        Ok(placements) => {
          let spec : @ies.IlluminanceGridSpec = {
            x_min_m: x_min,
            x_max_m: x_max,
            y_min_m: y_min,
            y_max_m: y_max,
            z_plane_m: z_plane,
            nx,
            ny,
          }
          match @ies.compute_illuminance_grid(placements, spec) {
            Err(e) => error_envelope(e)
            Ok(grid) =>
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "format": ToJson::to_json(src_fmt),
                "luminaire_name": ToJson::to_json(ies_doc.display_name()),
                "grid": ToJson::to_json(grid),
              }
          }
        }
      }
  }
  out.stringify()
}

///|
/// Generate a 2D spherical photometric lookup table (LUT) JSON for WebGL/WebGPU 3D renderers.
#export_name("lut_json")
pub fn lut_json(
  text : String,
  format_hint : String,
  width : Int32,
  height : Int32,
  normalized : Bool,
  tilt_deg : Double,
) -> String {
  let out : Json = match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e)
    Ok((ies_doc, src_fmt)) =>
      match
        @ies.generate_spherical_lut(
          ies_doc,
          width,
          height,
          normalized~,
          tilt_deg~,
        ) {
        Err(e) => error_envelope(e)
        Ok(lut) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "format": ToJson::to_json(src_fmt),
            "luminaire_name": ToJson::to_json(ies_doc.display_name()),
            "lut": ToJson::to_json(lut),
          }
      }
  }
  out.stringify()
}

///|
/// Render 2D Working-Plane Iso-Lux Heatmap SVG chart for a `cols x rows` luminaire array.
#export_name("render_svg_isolux_array")
pub fn render_svg_isolux_array(
  text : String,
  format_hint : String,
  title : String,
  x_min : Double,
  x_max : Double,
  y_min : Double,
  y_max : Double,
  z_plane : Double,
  mount_z : Double,
  nx : Int32,
  ny : Int32,
  cols : Int32,
  rows : Int32,
  maintenance_factor : Double,
  yaw_deg : Double,
) -> String {
  match parse_as_ies(text, format_hint) {
    Err(e) => error_envelope(e).stringify()
    Ok((doc, _)) =>
      match
        @ies.generate_rectangular_layout(
          doc,
          x_min,
          x_max,
          y_min,
          y_max,
          mount_z,
          cols,
          rows,
          yaw_deg~,
          maintenance_factor~,
        ) {
        Err(e) => error_envelope(e).stringify()
        Ok(placements) => {
          let spec : @ies.IlluminanceGridSpec = {
            x_min_m: x_min,
            x_max_m: x_max,
            y_min_m: y_min,
            y_max_m: y_max,
            z_plane_m: z_plane,
            nx,
            ny,
          }
          match @ies.compute_illuminance_grid(placements, spec) {
            Err(e) => error_envelope(e).stringify()
            Ok(grid) => {
              let label = if title.length() > 0 {
                title
              } else {
                doc.display_name() + " — Iso-Lux Grid (lux)"
              }
              @ies.render_isolux_svg(grid, title=label)
            }
          }
        }
      }
  }
}

///|
/// Export any built-in original fixture as canonical `.ies` or `.ldt` text (for reproducible examples).
#export_name("export_fixture_text")
pub fn export_fixture_text(name : String) -> String {
  if name == "office_panel_ldt" {
    return @ies.serialize_ldt(@ies.fixture_office_panel_ldt())
  }
  match @ies.generate_fixture_ies(name) {
    Ok(doc) => @ies.serialize_ies(doc)
    Err(e) => error_envelope(e).stringify()
  }
}
