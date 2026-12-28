///|
/// Decode raw photometric file bytes strictly supporting UTF-8 (with optional BOM),
/// UTF-16 LE BOM (`FF FE`), and UTF-16 BE BOM (`FE FF`). Rejects invalid UTF-8 sequences,
/// truncated UTF-16 streams, and unpaired surrogates fail-closed.
pub fn decode_photometry_bytes(raw : Bytes) -> Result[String, PhotometryError] {
  let n = raw.length()
  if n == 0 {
    return Err(EmptyInput)
  }
  // Check UTF-16 LE BOM (FF FE) or UTF-16 BE BOM (FE FF)
  if n >= 2 &&
    (
      (raw[0].to_int() == 0xFF && raw[1].to_int() == 0xFE) ||
      (raw[0].to_int() == 0xFE && raw[1].to_int() == 0xFF)
    ) {
    let is_le = raw[0].to_int() == 0xFF
    let payload = n - 2
    if payload % 2 != 0 {
      return Err(
        InvalidEncoding(
          "Truncated UTF-16 byte stream (odd payload length " +
          payload.to_string() +
          ")",
        ),
      )
    }
    let sb = StringBuilder(capacity=payload / 2)
    let mut i = 2
    while i < n {
      let b0 = raw[i].to_int()
      let b1 = raw[i + 1].to_int()
      let unit = if is_le { b0 | (b1 << 8) } else { (b0 << 8) | b1 }
      i = i + 2
      if unit >= 0xD800 && unit <= 0xDBFF {
        if i + 2 > n {
          return Err(
            InvalidEncoding("Truncated UTF-16 surrogate pair at end of input"),
          )
        }
        let lb0 = raw[i].to_int()
        let lb1 = raw[i + 1].to_int()
        let low = if is_le { lb0 | (lb1 << 8) } else { (lb0 << 8) | lb1 }
        if low < 0xDC00 || low > 0xDFFF {
          return Err(
            InvalidEncoding(
              "Unpaired UTF-16 high surrogate before non-low unit",
            ),
          )
        }
        i = i + 2
        let cp = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
        sb.write_char(cp.unsafe_to_char())
      } else if unit >= 0xDC00 && unit <= 0xDFFF {
        return Err(InvalidEncoding("Unpaired UTF-16 low surrogate"))
      } else {
        sb.write_char(unit.unsafe_to_char())
      }
    }
    return Ok(sb.to_string())
  }

  // Strict RFC 3629 UTF-8 decoder with optional EF BB BF BOM
  let mut i = if n >= 3 &&
    raw[0].to_int() == 0xEF &&
    raw[1].to_int() == 0xBB &&
    raw[2].to_int() == 0xBF {
    3
  } else {
    0
  }
  let sb = StringBuilder(capacity=n - i)
  while i < n {
    let b0 = raw[i].to_int()
    if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= n {
        return Err(InvalidEncoding("Truncated 2-byte UTF-8 sequence"))
      }
      let b1 = raw[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "Invalid UTF-8 continuation byte at offset " + (i + 1).to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= n {
        return Err(InvalidEncoding("Truncated 3-byte UTF-8 sequence"))
      }
      let b1 = raw[i + 1].to_int()
      let b2 = raw[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "Invalid UTF-8 3-byte continuation at offset " + i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      if cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF) {
        return Err(
          InvalidEncoding(
            "Overlong or surrogate UTF-8 sequence at offset " + i.to_string(),
          ),
        )
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= n {
        return Err(InvalidEncoding("Truncated 4-byte UTF-8 sequence"))
      }
      let b1 = raw[i + 1].to_int()
      let b2 = raw[i + 2].to_int()
      let b3 = raw[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "Invalid UTF-8 4-byte continuation at offset " + i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        return Err(
          InvalidEncoding(
            "Overlong or out-of-range UTF-8 4-byte sequence at offset " +
            i.to_string(),
          ),
        )
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else {
      return Err(
        InvalidEncoding(
          "Invalid UTF-8 leading byte 0x" +
          b0.to_string() +
          " at offset " +
          i.to_string(),
        ),
      )
    }
  }
  Ok(sb.to_string())
}

///|
/// Parse an ANSI/IESNA LM-63 (`.ies`) document directly from raw bytes (UTF-8, UTF-8 BOM, UTF-16 LE/BE BOM).
pub fn parse_ies_bytes(raw : Bytes) -> Result[IesDocument, PhotometryError] {
  match decode_photometry_bytes(raw) {
    Ok(text) => parse_ies(text)
    Err(e) => Err(e)
  }
}

///|
/// Strip an optional leading UTF-8 BOM (`U+FEFF`).
fn strip_bom(input : String) -> String {
  if input.length() > 0 && input[0].to_int() == 0xFEFF {
    slice_string(input, 1, input.length())
  } else {
    input
  }
}

///|
/// Extract substring `[start, end)` safely by UTF-16 code unit indices.
fn slice_string(s : String, start : Int32, end : Int32) -> String {
  let sb = StringBuilder(capacity=if end > start { end - start } else { 0 })
  for i in start..<end {
    sb.write_char(s[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn is_ascii_space(code : Int32) -> Bool {
  code == 32 || code == 9 || code == 11 || code == 12
}

///|
/// Trim leading and trailing ASCII whitespace (` `, `\t`, `\r`).
fn trim_ascii(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n &&
        (is_ascii_space(s[start].to_int()) || s[start].to_int() == 13) {
    start = start + 1
  }
  let mut end = n
  while end > start &&
        (is_ascii_space(s[end - 1].to_int()) || s[end - 1].to_int() == 13) {
    end = end - 1
  }
  slice_string(s, start, end)
}

///|
/// Return true when `s` contains only ASCII whitespace (` `, `\t`, `\r`, `\n`, `\v`, `\f`).
fn is_blank_text(s : String) -> Bool {
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if !is_ascii_space(c) && c != 10 && c != 13 {
      return false
    }
  }
  true
}

///|
/// Split input text into 1-based line records handling CRLF, LF, and CR robustly.
fn split_lines_1based(raw : String) -> Array[(Int32, String)] {
  let text = strip_bom(raw)
  let lines : Array[(Int32, String)] = []
  let n = text.length()
  let mut line_start = 0
  let mut line_no = 1
  let mut i = 0
  while i < n {
    let c = text[i].to_int()
    if c == 13 {
      lines.push((line_no, slice_string(text, line_start, i)))
      if i + 1 < n && text[i + 1].to_int() == 10 {
        i = i + 2
      } else {
        i = i + 1
      }
      line_start = i
      line_no = line_no + 1
    } else if c == 10 {
      lines.push((line_no, slice_string(text, line_start, i)))
      i = i + 1
      line_start = i
      line_no = line_no + 1
    } else {
      i = i + 1
    }
  }
  if line_start < n || lines.length() == 0 {
    lines.push((line_no, slice_string(text, line_start, n)))
  }
  lines
}

///|
/// Split a single line into whitespace/comma-separated tokens along with its 1-based line number.
fn tokenize_lines_from(
  lines : Array[(Int32, String)],
  start_idx : Int32,
) -> Array[(Int32, String)] {
  let tokens : Array[(Int32, String)] = []
  for idx in start_idx..<lines.length() {
    let (line_no, line) = lines[idx]
    let n = line.length()
    let mut i = 0
    while i < n {
      while i < n &&
            (is_ascii_space(line[i].to_int()) || line[i].to_int() == 44) {
        i = i + 1
      }
      let tok_start = i
      while i < n && !is_ascii_space(line[i].to_int()) && line[i].to_int() != 44 {
        i = i + 1
      }
      if i > tok_start {
        tokens.push((line_no, slice_string(line, tok_start, i)))
      }
    }
  }
  tokens
}

///|
fn is_finite_double(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
/// Strictly parse an ASCII signed integer (rejecting decimals, spaces, or suffixes).
fn parse_strict_int(
  token : String,
  line : Int32,
  field : String,
) -> Result[Int32, PhotometryError] {
  let t = trim_ascii(token)
  let n = t.length()
  if n == 0 {
    return Err(InvalidNumber(line, field, token))
  }
  let mut i = 0
  if t[0].to_int() == 43 || t[0].to_int() == 45 {
    i = 1
  }
  if i >= n {
    return Err(InvalidNumber(line, field, token))
  }
  while i < n {
    let c = t[i].to_int()
    if c < 48 || c > 57 {
      return Err(InvalidNumber(line, field, token))
    }
    i = i + 1
  }
  try @string.parse_int(t[:]) catch {
    _ => Err(InvalidNumber(line, field, token))
  } noraise {
    v => Ok(v)
  }
}

///|
/// Strictly parse a finite ASCII decimal floating-point number (rejecting NaN/Inf/hex/junk).
fn parse_strict_double(
  token : String,
  line : Int32,
  field : String,
) -> Result[Double, PhotometryError] {
  let t = trim_ascii(token)
  let n = t.length()
  if n == 0 {
    return Err(InvalidNumber(line, field, token))
  }
  let mut i = 0
  if t[i].to_int() == 43 || t[i].to_int() == 45 {
    i = i + 1
  }
  let mut has_digits = false
  while i < n && t[i].to_int() >= 48 && t[i].to_int() <= 57 {
    has_digits = true
    i = i + 1
  }
  if i < n && t[i].to_int() == 46 {
    i = i + 1
    while i < n && t[i].to_int() >= 48 && t[i].to_int() <= 57 {
      has_digits = true
      i = i + 1
    }
  }
  if !has_digits {
    return Err(InvalidNumber(line, field, token))
  }
  if i < n && (t[i].to_int() == 101 || t[i].to_int() == 69) {
    i = i + 1
    if i < n && (t[i].to_int() == 43 || t[i].to_int() == 45) {
      i = i + 1
    }
    let mut exp_digits = false
    while i < n && t[i].to_int() >= 48 && t[i].to_int() <= 57 {
      exp_digits = true
      i = i + 1
    }
    if !exp_digits {
      return Err(InvalidNumber(line, field, token))
    }
  }
  if i != n {
    return Err(InvalidNumber(line, field, token))
  }
  try @string.parse_double(t[:]) catch {
    _ => Err(InvalidNumber(line, field, token))
  } noraise {
    v =>
      if is_finite_double(v) {
        Ok(v)
      } else {
        Err(InvalidNumber(line, field, token))
      }
  }
}

///|
fn abs_double(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn parse_ies_version(
  line : String,
  line_no : Int32,
) -> Result[IesVersion, PhotometryError] {
  let trimmed = trim_ascii(line)
  if trimmed == "IESNA91" {
    Ok(Lm63_1991)
  } else if trimmed == "IESNA:LM-63-1995" {
    Ok(Lm63_1995)
  } else if trimmed == "IESNA:LM-63-2002" {
    Ok(Lm63_2002)
  } else if trimmed == "ANSI/IES LM-63-2019" {
    Ok(Lm63_2019)
  } else {
    Err(
      InvalidHeader(
        line_no,
        "Unrecognized IES version header '" +
        trimmed +
        "' (expected IESNA91, IESNA:LM-63-1995, IESNA:LM-63-2002, or ANSI/IES LM-63-2019)",
      ),
    )
  }
}

///|
fn find_char_index(s : String, target_code : Int32) -> Int32 {
  for i in 0..<s.length() {
    if s[i].to_int() == target_code {
      return i
    }
  }
  -1
}

///|
fn classify_horizontal_symmetry(
  ptype : PhotometricType,
  h : Array[Double],
  line : Int32,
) -> Result[HorizontalSymmetry, PhotometryError] {
  let n = h.length()
  if n < 1 {
    return Err(InvalidHorizontalSymmetry(line, "Empty horizontal angle list"))
  }
  let first = h[0]
  let last = h[n - 1]
  let eps = 1.0e-7
  match ptype {
    TypeC =>
      if n == 1 {
        if abs_double(first) <= eps {
          Ok(AxialSymmetric)
        } else {
          Err(
            InvalidHorizontalSymmetry(
              line, "Single Type C horizontal plane must be 0 degrees",
            ),
          )
        }
      } else if abs_double(first) <= eps && abs_double(last - 90.0) <= eps {
        Ok(QuadrantSymmetric)
      } else if abs_double(first) <= eps && abs_double(last - 180.0) <= eps {
        Ok(Bilateral0To180)
      } else if abs_double(first - 90.0) <= eps &&
        abs_double(last - 270.0) <= eps {
        Ok(Bilateral90To270)
      } else if abs_double(first) <= eps &&
        last > 180.0 + eps &&
        last <= 360.0 + eps {
        Ok(FullAsymmetric)
      } else {
        Err(
          InvalidHorizontalSymmetry(
            line,
            "Type C horizontal angle span [" +
            first.to_string() +
            ", " +
            last.to_string() +
            "] violates LM-63 symmetry rules (expected {0}, 0..90, 0..180, 90..270, or 0..360)",
          ),
        )
      }
    TypeB | TypeA =>
      if n < 2 {
        Err(
          InvalidHorizontalSymmetry(
            line, "Type B/A photometry requires >= 2 horizontal angles spanning [0, 90] or [-90, 90]",
          ),
        )
      } else if abs_double(first) <= eps && last <= 90.0 + eps {
        Ok(LateralHalfSymmetric)
      } else if first >= -90.0 - eps && first < -eps && last <= 90.0 + eps {
        Ok(LateralFull)
      } else {
        Err(
          InvalidHorizontalSymmetry(
            line,
            "Type B/A horizontal angle span [" +
            first.to_string() +
            ", " +
            last.to_string() +
            "] must lie in [0, 90] or [-90, 90]",
          ),
        )
      }
  }
}

///|
/// Parse an ANSI/IESNA LM-63-1991/1995/2002/2019 (`.ies`) text file with fail-closed 1-based line diagnostics.
pub fn parse_ies(input : String) -> Result[IesDocument, PhotometryError] {
  if is_blank_text(strip_bom(input)) {
    return Err(EmptyInput)
  }
  let lines = split_lines_1based(input)
  let (first_line_no, first_line) = lines[0]
  let version = match parse_ies_version(first_line, first_line_no) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let keywords : Array[IesKeyword] = []
  let mut tilt_line_idx = -1
  let mut tilt_rhs = ""
  let mut tilt_line_no = 0
  let mut idx = 1
  while idx < lines.length() {
    let (line_no, raw_line) = lines[idx]
    let trimmed = trim_ascii(raw_line)
    if trimmed.has_prefix("TILT=") {
      tilt_line_idx = idx
      tilt_line_no = line_no
      tilt_rhs = trim_ascii(slice_string(trimmed, 5, trimmed.length()))
      break
    } else if trimmed.length() == 0 {
      idx = idx + 1
    } else if trimmed[0].to_int() == 91 {
      let close_idx = find_char_index(trimmed, 93)
      if close_idx <= 1 {
        return Err(
          InvalidKeywordLine(
            line_no,
            "Malformed keyword tag (expected '[KEYWORD] value'): " + trimmed,
          ),
        )
      }
      let kw = trim_ascii(slice_string(trimmed, 1, close_idx))
      if kw.length() == 0 {
        return Err(InvalidKeywordLine(line_no, "Empty keyword bracket '[]'"))
      }
      let val = trim_ascii(
        slice_string(trimmed, close_idx + 1, trimmed.length()),
      )
      keywords.push({ keyword: kw, value: val, })
      idx = idx + 1
    } else {
      return Err(
        InvalidKeywordLine(
          line_no,
          "Unexpected non-keyword line before TILT= directive: " + trimmed,
        ),
      )
    }
  }

  if tilt_line_idx < 0 {
    let last_no = lines[lines.length() - 1].0
    return Err(MissingTiltDirective(last_no))
  }

  let tokens = tokenize_lines_from(lines, tilt_line_idx + 1)
  let mut pos = 0
  let total_tokens = tokens.length()

  let tilt : TiltData = if tilt_rhs == "NONE" {
    TiltData::None
  } else if tilt_rhs == "INCLUDE" {
    if pos + 2 > total_tokens {
      return Err(
        InvalidTilt(
          tilt_line_no, "TILT=INCLUDE requires geometry, angle count, angles, and multiplying factors",
        ),
      )
    }
    let (geom_line, geom_tok) = tokens[pos]
    pos = pos + 1
    let geom = match
      parse_strict_int(geom_tok, geom_line, "lamp_to_luminaire_geometry") {
      Ok(g) =>
        if g >= 1 && g <= 3 {
          g
        } else {
          return Err(
            InvalidTilt(
              geom_line,
              "lamp_to_luminaire_geometry must be 1, 2, or 3, got " +
              g.to_string(),
            ),
          )
        }
      Err(e) => return Err(e)
    }
    let (cnt_line, cnt_tok) = tokens[pos]
    pos = pos + 1
    let n_tilt = match parse_strict_int(cnt_tok, cnt_line, "tilt_num_angles") {
      Ok(c) =>
        if c >= 1 {
          c
        } else {
          return Err(
            InvalidTilt(
              cnt_line,
              "TILT=INCLUDE angle count must be >= 1, got " + c.to_string(),
            ),
          )
        }
      Err(e) => return Err(e)
    }
    if pos + n_tilt * 2 > total_tokens {
      return Err(TruncatedData(cnt_line, n_tilt * 2, total_tokens - pos))
    }
    let t_angles : Array[Double] = []
    for k in 0..<n_tilt {
      let (ln, tok) = tokens[pos]
      pos = pos + 1
      let a = match parse_strict_double(tok, ln, "tilt_angle") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if a < 0.0 || a > 180.0 {
        return Err(
          InvalidTilt(ln, "TILT angle out of [0, 180] range: " + a.to_string()),
        )
      }
      if k > 0 && a <= t_angles[k - 1] {
        return Err(
          InvalidTilt(
            ln,
            "TILT angles must be strictly increasing at index " + k.to_string(),
          ),
        )
      }
      t_angles.push(a)
    }
    let t_factors : Array[Double] = []
    let mut max_factor = 0.0
    for k in 0..<n_tilt {
      let (ln, tok) = tokens[pos]
      pos = pos + 1
      let f = match parse_strict_double(tok, ln, "tilt_multiplying_factor") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if f < 0.0 {
        return Err(
          InvalidTilt(
            ln,
            "Negative TILT multiplying factor at index " +
            k.to_string() +
            ": " +
            f.to_string(),
          ),
        )
      }
      if f > max_factor {
        max_factor = f
      }
      t_factors.push(f)
    }
    if max_factor <= 0.0 {
      return Err(
        InvalidTilt(
          cnt_line, "TILT=INCLUDE multiplying factors must have at least one positive value",
        ),
      )
    }
    TiltData::Include({
      lamp_to_luminaire_geometry: geom,
      angles: t_angles,
      multiplying_factors: t_factors,
    })
  } else {
    return Err(UnsupportedExternalTilt(tilt_line_no, tilt_rhs))
  }

  // 13 core numeric parameters
  if pos + 13 > total_tokens {
    return Err(TruncatedData(tilt_line_no, 13, total_tokens - pos))
  }

  let (l_lamps, t_lamps) = tokens[pos]
  pos = pos + 1
  let num_lamps = match parse_strict_int(t_lamps, l_lamps, "num_lamps") {
    Ok(v) =>
      if v >= 1 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_lamps,
            "num_lamps",
            "must be >= 1, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_lpl, t_lpl) = tokens[pos]
  pos = pos + 1
  let lumens_per_lamp = match
    parse_strict_double(t_lpl, l_lpl, "lumens_per_lamp") {
    Ok(v) =>
      if v > 0.0 || abs_double(v + 1.0) <= 1.0e-12 {
        if abs_double(v + 1.0) <= 1.0e-12 {
          -1.0
        } else {
          v
        }
      } else {
        return Err(
          InvalidParameter(
            l_lpl,
            "lumens_per_lamp",
            "must be > 0 or -1 (absolute photometry), got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_cm, t_cm) = tokens[pos]
  pos = pos + 1
  let candela_multiplier = match
    parse_strict_double(t_cm, l_cm, "candela_multiplier") {
    Ok(v) =>
      if v > 0.0 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_cm,
            "candela_multiplier",
            "must be > 0, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_nv, t_nv) = tokens[pos]
  pos = pos + 1
  let num_v = match parse_strict_int(t_nv, l_nv, "num_vertical_angles") {
    Ok(v) =>
      if v >= 2 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_nv,
            "num_vertical_angles",
            "must be >= 2, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_nh, t_nh) = tokens[pos]
  pos = pos + 1
  let num_h = match parse_strict_int(t_nh, l_nh, "num_horizontal_angles") {
    Ok(v) =>
      if v >= 1 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_nh,
            "num_horizontal_angles",
            "must be >= 1, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_pt, t_pt) = tokens[pos]
  pos = pos + 1
  let photometric_type : PhotometricType = match
    parse_strict_int(t_pt, l_pt, "photometric_type") {
    Ok(1) => TypeC
    Ok(2) => TypeB
    Ok(3) => TypeA
    Ok(code) => return Err(InvalidPhotometricType(l_pt, code))
    Err(e) => return Err(e)
  }

  let (l_ut, t_ut) = tokens[pos]
  pos = pos + 1
  let units_type : UnitsType = match
    parse_strict_int(t_ut, l_ut, "units_type") {
    Ok(1) => Feet
    Ok(2) => Meters
    Ok(code) => return Err(InvalidUnitsType(l_ut, code))
    Err(e) => return Err(e)
  }

  let (l_w, t_w) = tokens[pos]
  pos = pos + 1
  let width_raw = match parse_strict_double(t_w, l_w, "width") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let (l_len, t_len) = tokens[pos]
  pos = pos + 1
  let length_raw = match parse_strict_double(t_len, l_len, "length") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let (l_ht, t_ht) = tokens[pos]
  pos = pos + 1
  let height_raw = match parse_strict_double(t_ht, l_ht, "height") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let (l_bf, t_bf) = tokens[pos]
  pos = pos + 1
  let ballast_factor = match parse_strict_double(t_bf, l_bf, "ballast_factor") {
    Ok(v) =>
      if v > 0.0 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_bf,
            "ballast_factor",
            "must be > 0, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_blf, t_blf) = tokens[pos]
  pos = pos + 1
  let ballast_lamp_factor = match
    parse_strict_double(t_blf, l_blf, "ballast_lamp_factor") {
    Ok(v) =>
      if v > 0.0 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_blf,
            "ballast_lamp_factor",
            "must be > 0, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let (l_iw, t_iw) = tokens[pos]
  pos = pos + 1
  let input_watts = match parse_strict_double(t_iw, l_iw, "input_watts") {
    Ok(v) =>
      if v >= 0.0 {
        v
      } else {
        return Err(
          InvalidParameter(
            l_iw,
            "input_watts",
            "must be >= 0, got " + v.to_string(),
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let needed_after_header = num_v + num_h + num_h * num_v
  if pos + needed_after_header > total_tokens {
    return Err(TruncatedData(l_iw, needed_after_header, total_tokens - pos))
  }

  // Vertical angles
  let (v_min_bound, v_max_bound) = match photometric_type {
    TypeC => (0.0, 180.0)
    TypeB | TypeA => (-90.0, 90.0)
  }
  let vertical_angles : Array[Double] = []
  for i in 0..<num_v {
    let (ln, tok) = tokens[pos]
    pos = pos + 1
    let a = match parse_strict_double(tok, ln, "vertical_angle") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if a < v_min_bound - 1.0e-9 || a > v_max_bound + 1.0e-9 {
      return Err(
        InvalidAngles(
          ln,
          "vertical",
          "angle " +
          a.to_string() +
          " outside [" +
          v_min_bound.to_string() +
          ", " +
          v_max_bound.to_string() +
          "]",
        ),
      )
    }
    if i > 0 && a <= vertical_angles[i - 1] {
      return Err(
        InvalidAngles(
          ln,
          "vertical",
          "vertical angles must be strictly increasing (" +
          vertical_angles[i - 1].to_string() +
          " >= " +
          a.to_string() +
          ")",
        ),
      )
    }
    vertical_angles.push(a)
  }

  // Horizontal angles
  let h_start_line = tokens[pos].0
  let horizontal_angles : Array[Double] = []
  for i in 0..<num_h {
    let (ln, tok) = tokens[pos]
    pos = pos + 1
    let a = match parse_strict_double(tok, ln, "horizontal_angle") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if i > 0 && a <= horizontal_angles[i - 1] {
      return Err(
        InvalidAngles(
          ln,
          "horizontal",
          "horizontal angles must be strictly increasing (" +
          horizontal_angles[i - 1].to_string() +
          " >= " +
          a.to_string() +
          ")",
        ),
      )
    }
    horizontal_angles.push(a)
  }

  let symmetry = match
    classify_horizontal_symmetry(
      photometric_type, horizontal_angles, h_start_line,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }

  // Candela matrix [num_h][num_v]
  let candela_raw : Array[Array[Double]] = []
  for h_idx in 0..<num_h {
    let plane : Array[Double] = []
    for v_idx in 0..<num_v {
      let (ln, tok) = tokens[pos]
      pos = pos + 1
      let cd = match parse_strict_double(tok, ln, "candela") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if cd < 0.0 {
        return Err(NegativeCandela(ln, h_idx, v_idx, cd))
      }
      plane.push(cd)
    }
    candela_raw.push(plane)
  }

  if pos < total_tokens {
    let (extra_ln, extra_tok) = tokens[pos]
    return Err(UnexpectedTrailingData(extra_ln, extra_tok))
  }

  let scale = units_type.to_meters_factor()
  Ok({
    version,
    keywords,
    tilt,
    num_lamps,
    lumens_per_lamp,
    candela_multiplier,
    photometric_type,
    units_type,
    width_raw,
    length_raw,
    height_raw,
    width_m: width_raw * scale,
    length_m: length_raw * scale,
    height_m: height_raw * scale,
    ballast_factor,
    ballast_lamp_factor,
    input_watts,
    symmetry,
    vertical_angles,
    horizontal_angles,
    candela_raw,
  })
}

///|
/// Format a numeric array wrapped cleanly at `per_line` values per line (LM-63 compliant).
fn write_wrapped_doubles(
  sb : StringBuilder,
  values : Array[Double],
  per_line : Int32,
) -> Unit {
  let n = values.length()
  for i in 0..<n {
    if i > 0 {
      if i % per_line == 0 {
        sb.write_char('\n')
      } else {
        sb.write_char(' ')
      }
    }
    sb.write_string(values[i].to_string())
  }
  sb.write_char('\n')
}

///|
/// Serialize an `IesDocument` losslessly to canonical ANSI/IESNA LM-63 text format.
pub fn serialize_ies(doc : IesDocument) -> String {
  let sb = StringBuilder(capacity=4096)
  sb.write_string(doc.version.header_string())
  sb.write_char('\n')
  for kw in doc.keywords {
    sb.write_char('[')
    sb.write_string(kw.keyword)
    sb.write_char(']')
    if kw.value.length() > 0 {
      sb.write_char(' ')
      sb.write_string(kw.value)
    }
    sb.write_char('\n')
  }
  match doc.tilt {
    TiltData::None => sb.write_string("TILT=NONE\n")
    TiltData::Include(t) => {
      sb.write_string("TILT=INCLUDE\n")
      sb.write_string(t.lamp_to_luminaire_geometry.to_string())
      sb.write_char('\n')
      sb.write_string(t.angles.length().to_string())
      sb.write_char('\n')
      write_wrapped_doubles(sb, t.angles, 10)
      write_wrapped_doubles(sb, t.multiplying_factors, 10)
    }
  }

  // Line 1 of parameters (10 fields)
  sb.write_string(doc.num_lamps.to_string())
  sb.write_char(' ')
  sb.write_string(doc.lumens_per_lamp.to_string())
  sb.write_char(' ')
  sb.write_string(doc.candela_multiplier.to_string())
  sb.write_char(' ')
  sb.write_string(doc.vertical_angles.length().to_string())
  sb.write_char(' ')
  sb.write_string(doc.horizontal_angles.length().to_string())
  sb.write_char(' ')
  sb.write_string(doc.photometric_type.code().to_string())
  sb.write_char(' ')
  sb.write_string(doc.units_type.code().to_string())
  sb.write_char(' ')
  sb.write_string(doc.width_raw.to_string())
  sb.write_char(' ')
  sb.write_string(doc.length_raw.to_string())
  sb.write_char(' ')
  sb.write_string(doc.height_raw.to_string())
  sb.write_char('\n')

  // Line 2 of parameters (3 fields)
  sb.write_string(doc.ballast_factor.to_string())
  sb.write_char(' ')
  sb.write_string(doc.ballast_lamp_factor.to_string())
  sb.write_char(' ')
  sb.write_string(doc.input_watts.to_string())
  sb.write_char('\n')

  // Angle tables and candela planes
  write_wrapped_doubles(sb, doc.vertical_angles, 10)
  write_wrapped_doubles(sb, doc.horizontal_angles, 10)
  for plane in doc.candela_raw {
    write_wrapped_doubles(sb, plane, 10)
  }
  sb.to_string()
}

///|
/// Look up the first matching keyword value (case-insensitive exact tag name) in an `IesDocument`,
/// automatically concatenating any immediately following LM-63 `[MORE]` continuation lines.
pub fn IesDocument::get_keyword(self : IesDocument, name : String) -> String? {
  let target = ascii_to_upper(name)
  let n = self.keywords.length()
  for i in 0..<n {
    if ascii_to_upper(self.keywords[i].keyword) == target {
      let sb = StringBuilder(capacity=self.keywords[i].value.length() + 32)
      sb.write_string(self.keywords[i].value)
      let mut j = i + 1
      while j < n && ascii_to_upper(self.keywords[j].keyword) == "MORE" {
        let extra = self.keywords[j].value
        if extra.length() > 0 {
          if sb.to_string().length() > 0 {
            sb.write_char(' ')
          }
          sb.write_string(extra)
        }
        j = j + 1
      }
      return Some(sb.to_string())
    }
  }
  None
}

///|
fn ascii_to_upper(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c >= 97 && c <= 122 {
      sb.write_char((c - 32).unsafe_to_char())
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
/// Return a human-readable luminaire title from `[LUMINAIRE]`, `[LUMCAT]`, or fallback string.
pub fn IesDocument::display_name(self : IesDocument) -> String {
  match self.get_keyword("LUMINAIRE") {
    Some(s) => if s.length() > 0 { return s }
    None => ()
  }
  match self.get_keyword("LUMCAT") {
    Some(s) => if s.length() > 0 { return s }
    None => ()
  }
  "Unnamed IES Luminaire"
}
