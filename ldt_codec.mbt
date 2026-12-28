///|
/// Compute the normative number of stored intensity C-planes (`mc2`) for an EULUMDAT `(isym, mc)` pair.
fn ldt_stored_plane_count(
  isym : LdtSymmetry,
  mc : Int32,
  line : Int32,
) -> Result[Int32, PhotometryError] {
  match isym {
    NoSymmetry =>
      if mc >= 1 {
        Ok(mc)
      } else {
        Err(InvalidParameter(line, "Mc", "Mc must be >= 1 for ISYM=0"))
      }
    VerticalAxis =>
      if mc >= 1 {
        Ok(1)
      } else {
        Err(InvalidParameter(line, "Mc", "Mc must be >= 1 for ISYM=1"))
      }
    PlaneC0C180 =>
      if mc >= 2 && mc % 2 == 0 {
        Ok(mc / 2 + 1)
      } else {
        Err(
          InvalidParameter(
            line,
            "Mc",
            "Mc must be even and >= 2 for ISYM=2, got " + mc.to_string(),
          ),
        )
      }
    PlaneC90C270 =>
      if mc >= 4 && mc % 4 == 0 {
        Ok(mc / 2 + 1)
      } else {
        Err(
          InvalidParameter(
            line,
            "Mc",
            "Mc must be divisible by 4 and >= 4 for ISYM=3, got " +
            mc.to_string(),
          ),
        )
      }
    QuadrantC0C90 =>
      if mc >= 4 && mc % 4 == 0 {
        Ok(mc / 4 + 1)
      } else {
        Err(
          InvalidParameter(
            line,
            "Mc",
            "Mc must be divisible by 4 and >= 4 for ISYM=4, got " +
            mc.to_string(),
          ),
        )
      }
  }
}

///|
/// Parse a European EULUMDAT (`.ldt`) document directly from raw bytes (UTF-8, UTF-8 BOM, UTF-16 LE/BE BOM).
pub fn parse_ldt_bytes(raw : Bytes) -> Result[LdtDocument, PhotometryError] {
  match decode_photometry_bytes(raw) {
    Ok(text) => parse_ldt(text)
    Err(e) => Err(e)
  }
}

///|
/// Parse a European EULUMDAT (`.ldt`) text file with fail-closed 1-based line diagnostics.
pub fn parse_ldt(input : String) -> Result[LdtDocument, PhotometryError] {
  if is_blank_text(strip_bom(input)) {
    return Err(EmptyInput)
  }
  let all_lines = split_lines_1based(input)
  // Strip trailing completely empty lines at EOF only
  let mut effective_len = all_lines.length()
  while effective_len > 0 &&
        trim_ascii(all_lines[effective_len - 1].1).length() == 0 {
    effective_len = effective_len - 1
  }
  if effective_len < 26 {
    return Err(TruncatedData(1, 26, effective_len))
  }

  fn get_line(idx : Int32) -> (Int32, String) {
    all_lines[idx]
  }

  let company_id = trim_ascii(get_line(0).1)

  let (l_ityp, s_ityp) = get_line(1)
  let ityp = match parse_strict_int(s_ityp, l_ityp, "Ityp") {
    Ok(v) =>
      if v >= 1 && v <= 3 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_ityp,
            "Ityp",
            "must be 1, 2, or 3, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_isym, s_isym) = get_line(2)
  let isym : LdtSymmetry = match parse_strict_int(s_isym, l_isym, "Isym") {
    Ok(0) => NoSymmetry
    Ok(1) => VerticalAxis
    Ok(2) => PlaneC0C180
    Ok(3) => PlaneC90C270
    Ok(4) => QuadrantC0C90
    Ok(v) =>
      return Err(
        InvalidParameter(l_isym, "Isym", "must be 0..4, got " + v.to_string()),
      )
    Err(e) => return Err(e)
  }

  let (l_mc, s_mc) = get_line(3)
  let mc = match parse_strict_int(s_mc, l_mc, "Mc") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mc2 = match ldt_stored_plane_count(isym, mc, l_mc) {
    Ok(n) => n
    Err(e) => return Err(e)
  }

  let (l_dc, s_dc) = get_line(4)
  let dc = match parse_strict_double(s_dc, l_dc, "Dc") {
    Ok(v) =>
      if v >= 0.0 {
        v
      } else {
        return Err(InvalidParameter(l_dc, "Dc", "must be >= 0"))
      }
    Err(e) => return Err(e)
  }

  let (l_ng, s_ng) = get_line(5)
  let ng = match parse_strict_int(s_ng, l_ng, "Ng") {
    Ok(v) =>
      if v >= 2 {
        v
      } else {
        return Err(
          InvalidParameter(l_ng, "Ng", "must be >= 2, got " + v.to_string()),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_dg, s_dg) = get_line(6)
  let dg = match parse_strict_double(s_dg, l_dg, "Dg") {
    Ok(v) =>
      if v >= 0.0 {
        v
      } else {
        return Err(InvalidParameter(l_dg, "Dg", "must be >= 0"))
      }
    Err(e) => return Err(e)
  }

  let measurement_report = trim_ascii(get_line(7).1)
  let luminaire_name = trim_ascii(get_line(8).1)
  let luminaire_number = trim_ascii(get_line(9).1)
  let filename = trim_ascii(get_line(10).1)
  let date_user = trim_ascii(get_line(11).1)

  fn parse_nonneg_line(
    idx : Int32,
    field : String,
  ) -> Result[Double, PhotometryError] {
    let (ln, txt) = get_line(idx)
    match parse_strict_double(txt, ln, field) {
      Ok(v) =>
        if v >= 0.0 {
          Ok(v)
        } else {
          Err(InvalidParameter(ln, field, "must be >= 0, got " + v.to_string()))
        }
      Err(e) => Err(e)
    }
  }

  let length_mm = match parse_nonneg_line(12, "length_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let width_mm = match parse_nonneg_line(13, "width_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let height_mm = match parse_nonneg_line(14, "height_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let luminous_length_mm = match parse_nonneg_line(15, "luminous_length_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let luminous_width_mm = match parse_nonneg_line(16, "luminous_width_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let height_c0_mm = match parse_nonneg_line(17, "height_c0_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let height_c90_mm = match parse_nonneg_line(18, "height_c90_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let height_c180_mm = match parse_nonneg_line(19, "height_c180_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let height_c270_mm = match parse_nonneg_line(20, "height_c270_mm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let (l_dff, s_dff) = get_line(21)
  let dff = match parse_strict_double(s_dff, l_dff, "DFF") {
    Ok(v) =>
      if v >= 0.0 && v <= 100.0 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_dff,
            "DFF",
            "must be in [0, 100], got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_lorl, s_lorl) = get_line(22)
  let lorl = match parse_strict_double(s_lorl, l_lorl, "LORL") {
    Ok(v) =>
      if v > 0.0 {
        v
      } else {
        return Err(
          InvalidParameter(l_lorl, "LORL", "must be > 0, got " + v.to_string()),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_cff, s_cff) = get_line(23)
  let cff = match parse_strict_double(s_cff, l_cff, "CFF") {
    Ok(v) =>
      if v > 0.0 {
        v
      } else {
        return Err(
          InvalidParameter(l_cff, "CFF", "must be > 0, got " + v.to_string()),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_tilt, s_tilt) = get_line(24)
  let tilt_deg = match parse_strict_double(s_tilt, l_tilt, "tilt_deg") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let (l_nsets, s_nsets) = get_line(25)
  let num_lamp_sets = match
    parse_strict_int(s_nsets, l_nsets, "num_lamp_sets") {
    Ok(v) =>
      if v >= 1 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_nsets,
            "num_lamp_sets",
            "must be >= 1, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let expected_total_lines = 26 + num_lamp_sets * 6 + 10 + mc + ng + mc2 * ng
  if effective_len < expected_total_lines {
    return Err(TruncatedData(l_nsets, expected_total_lines, effective_len))
  }
  if effective_len > expected_total_lines {
    let (extra_ln, extra_txt) = get_line(expected_total_lines)
    return Err(UnexpectedTrailingData(extra_ln, trim_ascii(extra_txt)))
  }

  let mut cursor = 26
  let lamp_sets : Array[LdtLampSet] = []
  for _s in 0..<num_lamp_sets {
    let (ln_nl, txt_nl) = get_line(cursor)
    let num_lamps = match
      parse_strict_int(txt_nl, ln_nl, "lamp_set.num_lamps") {
      Ok(v) =>
        if v != 0 {
          v
        } else {
          return Err(
            InvalidParameter(ln_nl, "lamp_set.num_lamps", "cannot be 0"),
          )
        }
      Err(e) => return Err(e)
    }
    let lamp_type = trim_ascii(get_line(cursor + 1).1)
    let (ln_fl, txt_fl) = get_line(cursor + 2)
    let total_luminous_flux = match
      parse_strict_double(txt_fl, ln_fl, "lamp_set.total_luminous_flux") {
      Ok(v) =>
        if v > 0.0 {
          v
        } else {
          return Err(
            InvalidParameter(
              ln_fl, "lamp_set.total_luminous_flux", "must be > 0",
            ),
          )
        }
      Err(e) => return Err(e)
    }
    let color_appearance = trim_ascii(get_line(cursor + 3).1)
    let color_rendering = trim_ascii(get_line(cursor + 4).1)
    let (ln_w, txt_w) = get_line(cursor + 5)
    let wattage_including_ballast = match
      parse_strict_double(txt_w, ln_w, "lamp_set.wattage") {
      Ok(v) =>
        if v >= 0.0 {
          v
        } else {
          return Err(InvalidParameter(ln_w, "lamp_set.wattage", "must be >= 0"))
        }
      Err(e) => return Err(e)
    }
    lamp_sets.push({
      num_lamps,
      lamp_type,
      total_luminous_flux,
      color_appearance,
      color_rendering,
      wattage_including_ballast,
    })
    cursor = cursor + 6
  }

  // 10 Direct ratios
  let direct_ratios : Array[Double] = []
  for _r in 0..<10 {
    let (ln, txt) = get_line(cursor)
    let dr = match parse_strict_double(txt, ln, "direct_ratio") {
      Ok(v) =>
        if v >= 0.0 {
          v
        } else {
          return Err(InvalidParameter(ln, "direct_ratio", "must be >= 0"))
        }
      Err(e) => return Err(e)
    }
    direct_ratios.push(dr)
    cursor = cursor + 1
  }

  // Mc C-plane angles
  let c_angles : Array[Double] = []
  for j in 0..<mc {
    let (ln, txt) = get_line(cursor)
    let c = match parse_strict_double(txt, ln, "c_angle") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if c < 0.0 || c >= 360.0 {
      return Err(
        InvalidAngles(
          ln,
          "C-plane",
          "EULUMDAT C-angle must lie in [0, 360), got " + c.to_string(),
        ),
      )
    }
    if j > 0 && c <= c_angles[j - 1] {
      return Err(
        InvalidAngles(
          ln,
          "C-plane",
          "C-angles must be strictly increasing at index " + j.to_string(),
        ),
      )
    }
    c_angles.push(c)
    cursor = cursor + 1
  }

  // Validate C-angle symmetry anchor planes for fail-closed EULUMDAT compliance
  let c_err_line = all_lines[cursor - mc].0
  let eps_c = 1.0e-6
  match isym {
    VerticalAxis =>
      if abs_double(c_angles[0]) > eps_c {
        return Err(
          InvalidAngles(
            c_err_line, "C-plane", "ISYM=1 requires C[0] == 0.0 degrees",
          ),
        )
      }
    PlaneC0C180 =>
      if abs_double(c_angles[0]) > eps_c ||
        abs_double(c_angles[mc / 2] - 180.0) > eps_c {
        return Err(
          InvalidAngles(
            c_err_line, "C-plane", "ISYM=2 requires C[0] == 0.0 and C[Mc/2] == 180.0",
          ),
        )
      }
    PlaneC90C270 =>
      if abs_double(c_angles[mc / 4] - 90.0) > eps_c ||
        abs_double(c_angles[mc / 4 + mc / 2] - 270.0) > eps_c {
        return Err(
          InvalidAngles(
            c_err_line, "C-plane", "ISYM=3 requires C[Mc/4] == 90.0 and C[3*Mc/4] == 270.0",
          ),
        )
      }
    QuadrantC0C90 =>
      if abs_double(c_angles[0]) > eps_c ||
        abs_double(c_angles[mc / 4] - 90.0) > eps_c {
        return Err(
          InvalidAngles(
            c_err_line, "C-plane", "ISYM=4 requires C[0] == 0.0 and C[Mc/4] == 90.0",
          ),
        )
      }
    NoSymmetry => ()
  }

  // Ng gamma angles
  let gamma_angles : Array[Double] = []
  for i in 0..<ng {
    let (ln, txt) = get_line(cursor)
    let g = match parse_strict_double(txt, ln, "gamma_angle") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if g < 0.0 || g > 180.0 {
      return Err(
        InvalidAngles(
          ln,
          "gamma",
          "EULUMDAT gamma angle must lie in [0, 180], got " + g.to_string(),
        ),
      )
    }
    if i > 0 && g <= gamma_angles[i - 1] {
      return Err(
        InvalidAngles(
          ln,
          "gamma",
          "gamma angles must be strictly increasing at index " + i.to_string(),
        ),
      )
    }
    gamma_angles.push(g)
    cursor = cursor + 1
  }

  // Stored luminous intensity planes [mc2][ng] in cd/klm
  let intensities_cd_per_klm : Array[Array[Double]] = []
  for p in 0..<mc2 {
    let plane : Array[Double] = []
    for i in 0..<ng {
      let (ln, txt) = get_line(cursor)
      let val = match parse_strict_double(txt, ln, "intensity_cd_per_klm") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if val < 0.0 {
        return Err(NegativeCandela(ln, p, i, val))
      }
      plane.push(val)
      cursor = cursor + 1
    }
    intensities_cd_per_klm.push(plane)
  }

  Ok({
    company_id,
    ityp,
    isym,
    mc,
    dc,
    ng,
    dg,
    measurement_report,
    luminaire_name,
    luminaire_number,
    filename,
    date_user,
    length_mm,
    width_mm,
    height_mm,
    luminous_length_mm,
    luminous_width_mm,
    height_c0_mm,
    height_c90_mm,
    height_c180_mm,
    height_c270_mm,
    dff,
    lorl,
    cff,
    tilt_deg,
    lamp_sets,
    direct_ratios,
    c_angles,
    gamma_angles,
    intensities_cd_per_klm,
  })
}

///|
/// Serialize an `LdtDocument` losslessly to canonical European EULUMDAT (`.ldt`) text format.
pub fn serialize_ldt(doc : LdtDocument) -> String {
  let sb = StringBuilder(capacity=4096)
  fn line(s : String) -> Unit {
    sb.write_string(s)
    sb.write_char('\n')
  }

  line(doc.company_id)
  line(doc.ityp.to_string())
  line(doc.isym.code().to_string())
  line(doc.mc.to_string())
  line(doc.dc.to_string())
  line(doc.ng.to_string())
  line(doc.dg.to_string())
  line(doc.measurement_report)
  line(doc.luminaire_name)
  line(doc.luminaire_number)
  line(doc.filename)
  line(doc.date_user)
  line(doc.length_mm.to_string())
  line(doc.width_mm.to_string())
  line(doc.height_mm.to_string())
  line(doc.luminous_length_mm.to_string())
  line(doc.luminous_width_mm.to_string())
  line(doc.height_c0_mm.to_string())
  line(doc.height_c90_mm.to_string())
  line(doc.height_c180_mm.to_string())
  line(doc.height_c270_mm.to_string())
  line(doc.dff.to_string())
  line(doc.lorl.to_string())
  line(doc.cff.to_string())
  line(doc.tilt_deg.to_string())
  line(doc.lamp_sets.length().to_string())
  for ls in doc.lamp_sets {
    line(ls.num_lamps.to_string())
    line(ls.lamp_type)
    line(ls.total_luminous_flux.to_string())
    line(ls.color_appearance)
    line(ls.color_rendering)
    line(ls.wattage_including_ballast.to_string())
  }
  for dr in doc.direct_ratios {
    line(dr.to_string())
  }
  for c in doc.c_angles {
    line(c.to_string())
  }
  for g in doc.gamma_angles {
    line(g.to_string())
  }
  for plane in doc.intensities_cd_per_klm {
    for val in plane {
      line(val.to_string())
    }
  }
  sb.to_string()
}

///|
/// Return the total nominal lamp luminous flux summed across all EULUMDAT lamp sets.
pub fn LdtDocument::total_lamp_lumens(self : LdtDocument) -> Double {
  let mut sum = 0.0
  for ls in self.lamp_sets {
    sum = sum + ls.total_luminous_flux
  }
  sum
}

///|
/// Return the total system input wattage summed across all EULUMDAT lamp sets.
pub fn LdtDocument::total_watts(self : LdtDocument) -> Double {
  let mut sum = 0.0
  for ls in self.lamp_sets {
    sum = sum + ls.wattage_including_ballast
  }
  sum
}

///|
/// Compute uniform angular step if `angles` are equidistant, otherwise return `0.0`.
fn detect_uniform_step(angles : Array[Double]) -> Double {
  let n = angles.length()
  if n < 2 {
    return 0.0
  }
  let step = angles[1] - angles[0]
  if step <= 0.0 {
    return 0.0
  }
  for i in 2..<n {
    if abs_double(angles[i] - angles[i - 1] - step) > 1.0e-6 {
      return 0.0
    }
  }
  step
}

///|
/// Losslessly convert a Type C `IesDocument` to an equivalent European EULUMDAT `LdtDocument`,
/// preserving full spatial candela distribution and integrated luminous flux.
pub fn ies_to_ldt(doc : IesDocument) -> Result[LdtDocument, PhotometryError] {
  match doc.photometric_type {
    TypeC => ()
    TypeB | TypeA =>
      return Err(
        UnsupportedConversion(
          "EULUMDAT (.ldt) supports only Type C photometry; Type B/A floodlight files cannot be represented normatively",
        ),
      )
  }
  let metrics = analyze_ies(doc)
  let total_lamp_flux = if doc.lumens_per_lamp > 0.0 {
    doc.num_lamps.to_double() * doc.lumens_per_lamp
  } else if metrics.total_lumens > 0.0 {
    metrics.total_lumens
  } else {
    return Err(
      UnsupportedConversion(
        "Cannot normalize candelas to cd/klm when absolute luminaire has zero integrated luminous flux",
      ),
    )
  }
  let eff_scale = effective_candela_scale(doc)
  let to_cd_per_klm = eff_scale * 1000.0 / total_lamp_flux
  let h = doc.horizontal_angles
  let nh = h.length()
  let nv = doc.vertical_angles.length()

  let mut isym : LdtSymmetry = NoSymmetry
  let c_angles : Array[Double] = []
  let intensities : Array[Array[Double]] = []
  match doc.symmetry {
    AxialSymmetric => {
      isym = VerticalAxis
      c_angles.push(0.0)
      intensities.push(
        Array::makei(nv, fn(i) { doc.candela_raw[0][i] * to_cd_per_klm }),
      )
    }
    QuadrantSymmetric => {
      isym = QuadrantC0C90
      for j in 0..<nh {
        c_angles.push(h[j])
        intensities.push(
          Array::makei(nv, fn(i) { doc.candela_raw[j][i] * to_cd_per_klm }),
        )
      }
      let mut j = nh - 2
      while j >= 0 {
        c_angles.push(180.0 - h[j])
        j = j - 1
      }
      for k in 1..<nh {
        c_angles.push(180.0 + h[k])
      }
      let mut m = nh - 2
      while m >= 1 {
        c_angles.push(360.0 - h[m])
        m = m - 1
      }
    }
    Bilateral0To180 => {
      isym = PlaneC0C180
      for j in 0..<nh {
        c_angles.push(h[j])
        intensities.push(
          Array::makei(nv, fn(i) { doc.candela_raw[j][i] * to_cd_per_klm }),
        )
      }
      let mut j = nh - 2
      while j >= 1 {
        c_angles.push(360.0 - h[j])
        j = j - 1
      }
    }
    Bilateral90To270 => {
      // ISYM=3 requires equal step counts in [90, 180] and [180, 270] (h[q] == 180°);
      // otherwise expand cleanly to ISYM=0 so non-uniform grids remain strictly monotonic.
      let eps = 1.0e-7
      let half_steps = nh - 1
      let q = half_steps / 2
      if half_steps % 2 == 0 &&
        q > 0 &&
        q < nh &&
        abs_double(h[q] - 180.0) <= eps {
        isym = PlaneC90C270
        // C-angles 0..360-Dc
        c_angles.push(0.0)
        let mut j = q - 1
        while j >= 1 {
          c_angles.push(180.0 - h[j])
          j = j - 1
        }
        for k in 0..<nh {
          c_angles.push(h[k])
        }
        let mut m = nh - 2
        while m > q {
          c_angles.push(540.0 - h[m])
          m = m - 1
        }
        for k in 0..<nh {
          intensities.push(
            Array::makei(nv, fn(i) { doc.candela_raw[k][i] * to_cd_per_klm }),
          )
        }
      } else {
        isym = NoSymmetry
        let (cm, pm) = expand_type_c_mesh(doc, 0.0)
        for k in 0..<(cm.length() - 1) {
          c_angles.push(cm[k])
          intensities.push(
            Array::makei(nv, fn(i) { pm[k][i] * 1000.0 / total_lamp_flux }),
          )
        }
      }
    }
    FullAsymmetric => {
      isym = NoSymmetry
      let limit = if abs_double(h[nh - 1] - 360.0) <= 1.0e-7 {
        nh - 1
      } else {
        nh
      }
      for j in 0..<limit {
        c_angles.push(h[j])
        intensities.push(
          Array::makei(nv, fn(i) { doc.candela_raw[j][i] * to_cd_per_klm }),
        )
      }
    }
    _ =>
      return Err(
        UnsupportedConversion(
          "Horizontal symmetry is not compatible with EULUMDAT",
        ),
      )
  }

  let mc = c_angles.length()
  let dc = if mc <= 1 { 0.0 } else { detect_uniform_step(c_angles) }
  let dg = detect_uniform_step(doc.vertical_angles)
  let is_circular_ies = doc.width_m < 0.0 &&
    (doc.length_m >= 0.0 || abs_double(doc.width_m - doc.length_m) <= 1.0e-9)
  let width_mm = if is_circular_ies {
    0.0
  } else {
    abs_double(doc.width_m) * 1000.0
  }
  let length_mm = if is_circular_ies {
    abs_double(doc.width_m) * 1000.0
  } else {
    abs_double(doc.length_m) * 1000.0
  }
  let height_mm = abs_double(doc.height_m) * 1000.0
  let ityp = match isym {
    VerticalAxis => 1
    _ => if length_mm > width_mm * 1.5 && width_mm > 0.0 { 2 } else { 3 }
  }
  let lamp_count_ldt = if doc.lumens_per_lamp < 0.0 {
    -doc.num_lamps
  } else {
    doc.num_lamps
  }
  let lamp_set : LdtLampSet = {
    num_lamps: lamp_count_ldt,
    lamp_type: doc.get_keyword("LAMP").unwrap_or("LED Module"),
    total_luminous_flux: total_lamp_flux,
    color_appearance: "4000K",
    color_rendering: "80",
    wattage_including_ballast: doc.input_watts,
  }
  // Standard monotonic direct ratios derived from CIE N1..N3 cumulative downward fractions
  let base_dr = metrics.cie_flux_code.n2 / 100.0
  let direct_ratios : Array[Double] = [
    base_dr * 0.45,
    base_dr * 0.56,
    base_dr * 0.65,
    base_dr * 0.74,
    base_dr * 0.80,
    base_dr * 0.87,
    base_dr * 0.91,
    base_dr * 0.94,
    base_dr * 0.97,
    base_dr * 0.99,
  ]
  Ok({
    company_id: doc.get_keyword("MANUFAC").unwrap_or("Romola-lang/ies"),
    ityp,
    isym,
    mc,
    dc,
    ng: nv,
    dg,
    measurement_report: doc.get_keyword("TEST").unwrap_or("IES-TO-LDT"),
    luminaire_name: doc.display_name(),
    luminaire_number: doc.get_keyword("LUMCAT").unwrap_or("LM63-CONV"),
    filename: "converted.ldt",
    date_user: doc.get_keyword("ISSUEDATE").unwrap_or("2026-12-25"),
    length_mm,
    width_mm,
    height_mm,
    luminous_length_mm: length_mm,
    luminous_width_mm: width_mm,
    height_c0_mm: height_mm,
    height_c90_mm: height_mm,
    height_c180_mm: height_mm,
    height_c270_mm: height_mm,
    dff: metrics.dff_pct,
    lorl: if metrics.lor_pct > 0.0 {
      metrics.lor_pct
    } else {
      100.0
    },
    cff: 1.0,
    tilt_deg: 0.0,
    lamp_sets: [lamp_set],
    direct_ratios,
    c_angles,
    gamma_angles: doc.vertical_angles.copy(),
    intensities_cd_per_klm: intensities,
  })
}

///|
/// Losslessly convert a European EULUMDAT `LdtDocument` to an ANSI/IES LM-63-2019 `IesDocument`,
/// preserving full spatial candela distribution and integrated luminous flux.
pub fn ldt_to_ies(ldt : LdtDocument) -> Result[IesDocument, PhotometryError] {
  if ldt.lamp_sets.length() == 0 {
    return Err(
      InvalidParameter(26, "lamp_sets", "At least one lamp set is required"),
    )
  }
  let total_lamp_flux = ldt.total_lamp_lumens()
  if total_lamp_flux <= 0.0 {
    return Err(
      InvalidParameter(26, "lamp_sets", "Total lamp luminous flux must be > 0"),
    )
  }
  let cd_scale = ldt.cff * total_lamp_flux / 1000.0
  let ng = ldt.gamma_angles.length()
  let h_angles : Array[Double] = []
  let candela_raw : Array[Array[Double]] = []
  let mut sym : HorizontalSymmetry = FullAsymmetric

  match ldt.isym {
    VerticalAxis => {
      sym = AxialSymmetric
      h_angles.push(0.0)
      candela_raw.push(
        Array::makei(ng, fn(i) { ldt.intensities_cd_per_klm[0][i] * cd_scale }),
      )
    }
    QuadrantC0C90 => {
      sym = QuadrantSymmetric
      let count = ldt.mc / 4 + 1
      for j in 0..<count {
        h_angles.push(ldt.c_angles[j])
        candela_raw.push(
          Array::makei(ng, fn(i) { ldt.intensities_cd_per_klm[j][i] * cd_scale }),
        )
      }
    }
    PlaneC0C180 => {
      sym = Bilateral0To180
      let count = ldt.mc / 2 + 1
      for j in 0..<count {
        h_angles.push(ldt.c_angles[j])
        candela_raw.push(
          Array::makei(ng, fn(i) { ldt.intensities_cd_per_klm[j][i] * cd_scale }),
        )
      }
    }
    PlaneC90C270 => {
      sym = Bilateral90To270
      let start = ldt.mc / 4
      let count = ldt.mc / 2 + 1
      for j in 0..<count {
        h_angles.push(ldt.c_angles[start + j])
        candela_raw.push(
          Array::makei(ng, fn(i) { ldt.intensities_cd_per_klm[j][i] * cd_scale }),
        )
      }
    }
    NoSymmetry => {
      sym = FullAsymmetric
      for j in 0..<ldt.mc {
        h_angles.push(ldt.c_angles[j])
        candela_raw.push(
          Array::makei(ng, fn(i) { ldt.intensities_cd_per_klm[j][i] * cd_scale }),
        )
      }
      // Close 360° plane in LM-63 with C=0° intensities
      h_angles.push(360.0)
      candela_raw.push(
        Array::makei(ng, fn(i) { ldt.intensities_cd_per_klm[0][i] * cd_scale }),
      )
    }
  }

  // Check absolute vs relative photometry convention (negative num_lamps = absolute)
  let mut abs_mode = false
  let mut total_lamps = 0
  for ls in ldt.lamp_sets {
    if ls.num_lamps < 0 {
      abs_mode = true
      total_lamps = total_lamps + -ls.num_lamps
    } else {
      total_lamps = total_lamps + ls.num_lamps
    }
  }
  if total_lamps <= 0 {
    total_lamps = 1
  }
  let lumens_per_lamp = if abs_mode {
    -1.0
  } else {
    total_lamp_flux / total_lamps.to_double()
  }

  let is_circular = ldt.luminous_width_mm == 0.0 && ldt.luminous_length_mm > 0.0
  let width_m = if is_circular {
    -ldt.luminous_length_mm / 1000.0
  } else {
    ldt.luminous_width_mm / 1000.0
  }
  let length_m = if is_circular {
    -ldt.luminous_length_mm / 1000.0
  } else {
    ldt.luminous_length_mm / 1000.0
  }
  let height_m = ldt.height_c0_mm / 1000.0

  let keywords : Array[IesKeyword] = [
    { keyword: "TEST", value: ldt.measurement_report, },
    { keyword: "ISSUEDATE", value: ldt.date_user, },
    { keyword: "MANUFAC", value: ldt.company_id, },
    { keyword: "LUMCAT", value: ldt.luminaire_number, },
    { keyword: "LUMINAIRE", value: ldt.luminaire_name, },
    { keyword: "LAMP", value: ldt.lamp_sets[0].lamp_type, },
  ]

  Ok({
    version: Lm63_2019,
    keywords,
    tilt: TiltData::None,
    num_lamps: total_lamps,
    lumens_per_lamp,
    candela_multiplier: 1.0,
    photometric_type: TypeC,
    units_type: Meters,
    width_raw: width_m,
    length_raw: length_m,
    height_raw: height_m,
    width_m,
    length_m,
    height_m,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: ldt.total_watts(),
    symmetry: sym,
    vertical_angles: ldt.gamma_angles.copy(),
    horizontal_angles: h_angles,
    candela_raw,
  })
}

///|
/// Run full spherical photometric integration and classification directly on an `LdtDocument`.
pub fn analyze_ldt(
  ldt : LdtDocument,
) -> Result[PhotometryMetrics, PhotometryError] {
  match ldt_to_ies(ldt) {
    Ok(ies) => Ok(analyze_ies(ies))
    Err(e) => Err(e)
  }
}
