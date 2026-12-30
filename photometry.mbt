///|
/// Linearly interpolate the lamp-tilt multiplying factor for `tilt_deg`.
pub fn interpolate_tilt_factor(tilt : TiltData, tilt_deg : Double) -> Double {
  match tilt {
    TiltData::None => 1.0
    TiltData::Include(t) => {
      let n = t.angles.length()
      if n == 0 {
        return 1.0
      }
      if n == 1 || tilt_deg <= t.angles[0] {
        return t.multiplying_factors[0]
      }
      if tilt_deg >= t.angles[n - 1] {
        return t.multiplying_factors[n - 1]
      }
      let mut lo = 0
      let mut hi = n - 1
      while hi - lo > 1 {
        let mid = (lo + hi) / 2
        if t.angles[mid] <= tilt_deg {
          lo = mid
        } else {
          hi = mid
        }
      }
      let span = t.angles[hi] - t.angles[lo]
      if span <= 0.0 {
        return t.multiplying_factors[lo]
      }
      let frac = (tilt_deg - t.angles[lo]) / span
      t.multiplying_factors[lo] +
      frac * (t.multiplying_factors[hi] - t.multiplying_factors[lo])
    }
  }
}

///|
/// Return the combined multiplicative candela scaling factor for an `IesDocument` at `tilt_deg`.
pub fn effective_candela_scale(
  doc : IesDocument,
  tilt_deg~ : Double = 0.0,
) -> Double {
  doc.candela_multiplier *
  doc.ballast_factor *
  doc.ballast_lamp_factor *
  interpolate_tilt_factor(doc.tilt, tilt_deg)
}

///|
/// Normalize an angle in degrees into `[0.0, 360.0)`.
fn wrap_deg_360(deg : Double) -> Double {
  let rem = deg - @math.floor(deg / 360.0) * 360.0
  if rem >= 360.0 || rem < 0.0 {
    0.0
  } else {
    rem
  }
}

///|
/// Fold an arbitrary horizontal azimuth `h_deg` into the stored horizontal domain of `sym`.
pub fn fold_horizontal_angle(
  sym : HorizontalSymmetry,
  h_deg : Double,
) -> Double {
  match sym {
    AxialSymmetric => 0.0
    QuadrantSymmetric => {
      let c = wrap_deg_360(h_deg)
      if c <= 90.0 {
        c
      } else if c <= 180.0 {
        180.0 - c
      } else if c <= 270.0 {
        c - 180.0
      } else {
        360.0 - c
      }
    }
    Bilateral0To180 => {
      let c = wrap_deg_360(h_deg)
      if c <= 180.0 {
        c
      } else {
        360.0 - c
      }
    }
    Bilateral90To270 => {
      let c = wrap_deg_360(h_deg)
      if c < 90.0 {
        180.0 - c
      } else if c <= 270.0 {
        c
      } else {
        540.0 - c
      }
    }
    FullAsymmetric => wrap_deg_360(h_deg)
    LateralHalfSymmetric => abs_double(h_deg)
    LateralFull => h_deg
  }
}

///|
/// Linearly interpolate `values` at `x` over strictly increasing sorted `xs`.
/// Returns `0.0` if `x` lies strictly outside `[xs[0], xs[last]]`.
fn interp_1d_zero_outside(
  xs : Array[Double],
  values : Array[Double],
  x : Double,
) -> Double {
  let n = xs.length()
  if n == 0 {
    return 0.0
  }
  let eps = 1.0e-9
  if x < xs[0] - eps || x > xs[n - 1] + eps {
    return 0.0
  }
  if x <= xs[0] {
    return values[0]
  }
  if x >= xs[n - 1] {
    return values[n - 1]
  }
  let mut lo = 0
  let mut hi = n - 1
  while hi - lo > 1 {
    let mid = (lo + hi) / 2
    if xs[mid] <= x {
      lo = mid
    } else {
      hi = mid
    }
  }
  let span = xs[hi] - xs[lo]
  if span <= 0.0 {
    return values[lo]
  }
  let t = (x - xs[lo]) / span
  values[lo] + t * (values[hi] - values[lo])
}

///|
/// Bilinearly sample the effective luminous intensity in candelas (`cd`) at `(vertical_deg, horizontal_deg)`.
pub fn sample_candela(
  doc : IesDocument,
  vertical_deg : Double,
  horizontal_deg : Double,
  tilt_deg~ : Double = 0.0,
) -> Double {
  let scale = effective_candela_scale(doc, tilt_deg~)
  let h = doc.horizontal_angles
  let v = doc.vertical_angles
  let nh = h.length()
  if nh == 0 || v.length() == 0 {
    return 0.0
  }
  let v_eff = match doc.photometric_type {
    TypeB | TypeA =>
      if v[0] >= -1.0e-7 {
        abs_double(vertical_deg)
      } else {
        vertical_deg
      }
    TypeC => vertical_deg
  }
  let c_eff = fold_horizontal_angle(doc.symmetry, horizontal_deg)
  if nh == 1 {
    return interp_1d_zero_outside(v, doc.candela_raw[0], v_eff) * scale
  }
  match doc.symmetry {
    FullAsymmetric => {
      // Handle periodic wraparound when last stored angle < 360°
      let last_h = h[nh - 1]
      if c_eff >= last_h && last_h < 360.0 - 1.0e-7 {
        let span = 360.0 - last_h
        let t = (c_eff - last_h) / span
        let i0 = interp_1d_zero_outside(v, doc.candela_raw[nh - 1], v_eff)
        let i1 = interp_1d_zero_outside(v, doc.candela_raw[0], v_eff)
        return (i0 + t * (i1 - i0)) * scale
      }
    }
    LateralHalfSymmetric | LateralFull =>
      if c_eff < h[0] - 1.0e-9 || c_eff > h[nh - 1] + 1.0e-9 {
        return 0.0
      }
    AxialSymmetric | QuadrantSymmetric | Bilateral0To180 | Bilateral90To270 =>
      ()
  }
  if c_eff <= h[0] {
    return interp_1d_zero_outside(v, doc.candela_raw[0], v_eff) * scale
  }
  if c_eff >= h[nh - 1] {
    return interp_1d_zero_outside(v, doc.candela_raw[nh - 1], v_eff) * scale
  }
  let mut lo = 0
  let mut hi = nh - 1
  while hi - lo > 1 {
    let mid = (lo + hi) / 2
    if h[mid] <= c_eff {
      lo = mid
    } else {
      hi = mid
    }
  }
  let span = h[hi] - h[lo]
  let t = if span <= 0.0 { 0.0 } else { (c_eff - h[lo]) / span }
  let i0 = interp_1d_zero_outside(v, doc.candela_raw[lo], v_eff)
  let i1 = interp_1d_zero_outside(v, doc.candela_raw[hi], v_eff)
  (i0 + t * (i1 - i0)) * scale
}

///|
/// Exact analytical integral of piecewise-linear `I(g)` against `sin(g)` on `[g0_rad, g1_rad]`:
/// `integral_{g0}^{g1} (i0 + (i1 - i0)/(g1 - g0) * (g - g0)) * sin(g) dg`.
fn exact_linear_sin_integral(
  g0_rad : Double,
  g1_rad : Double,
  i0 : Double,
  i1 : Double,
) -> Double {
  let dg = g1_rad - g0_rad
  if dg <= 1.0e-15 {
    return 0.0
  }
  let slope = (i1 - i0) / dg
  i0 * @math.cos(g0_rad) -
  i1 * @math.cos(g1_rad) +
  slope * (@math.sin(g1_rad) - @math.sin(g0_rad))
}

///|
/// Exact analytical integral of piecewise-linear `I(a)` against `cos(a)` on `[a0_rad, a1_rad]`
/// for Type B / Type A floodlight photometry (`dOmega = cos(a) da db`).
fn exact_linear_cos_integral(
  a0_rad : Double,
  a1_rad : Double,
  i0 : Double,
  i1 : Double,
) -> Double {
  let da = a1_rad - a0_rad
  if da <= 1.0e-15 {
    return 0.0
  }
  let slope = (i1 - i0) / da
  i1 * @math.sin(a1_rad) -
  i0 * @math.sin(a0_rad) +
  slope * (@math.cos(a1_rad) - @math.cos(a0_rad))
}

///|
/// Interpolate an entire vertical candela plane at arbitrary azimuth `c_target` within `h`.
fn interpolate_raw_plane(
  h : Array[Double],
  planes : Array[Array[Double]],
  c_target : Double,
) -> Array[Double] {
  let nh = h.length()
  let nv = planes[0].length()
  if c_target <= h[0] {
    return planes[0].copy()
  }
  if c_target >= h[nh - 1] {
    return planes[nh - 1].copy()
  }
  let mut lo = 0
  let mut hi = nh - 1
  while hi - lo > 1 {
    let mid = (lo + hi) / 2
    if h[mid] <= c_target {
      lo = mid
    } else {
      hi = mid
    }
  }
  let span = h[hi] - h[lo]
  let t = if span <= 0.0 { 0.0 } else { (c_target - h[lo]) / span }
  Array::makei(nv, fn(k) { planes[lo][k] + t * (planes[hi][k] - planes[lo][k]) })
}

///|
/// Expand any Type C `IesDocument` onto a canonical strictly increasing `[0°, 360°]` azimuth mesh
/// with effective (scaled) candela values.
fn expand_type_c_mesh(
  doc : IesDocument,
  tilt_deg : Double,
) -> (Array[Double], Array[Array[Double]]) {
  let scale = effective_candela_scale(doc, tilt_deg~)
  let h = doc.horizontal_angles
  let nh = h.length()
  let nv = doc.vertical_angles.length()
  let scaled : Array[Array[Double]] = Array::makei(nh, fn(j) {
    Array::makei(nv, fn(i) { doc.candela_raw[j][i] * scale })
  })
  let out_c : Array[Double] = []
  let out_p : Array[Array[Double]] = []
  match doc.symmetry {
    AxialSymmetric => {
      out_c.push(0.0)
      out_p.push(scaled[0])
      out_c.push(360.0)
      out_p.push(scaled[0])
    }
    QuadrantSymmetric => {
      for j in 0..<nh {
        out_c.push(h[j])
        out_p.push(scaled[j])
      }
      let mut j = nh - 2
      while j >= 0 {
        out_c.push(180.0 - h[j])
        out_p.push(scaled[j])
        j = j - 1
      }
      for k in 1..<nh {
        out_c.push(180.0 + h[k])
        out_p.push(scaled[k])
      }
      let mut m = nh - 2
      while m >= 0 {
        out_c.push(360.0 - h[m])
        out_p.push(scaled[m])
        m = m - 1
      }
    }
    Bilateral0To180 => {
      for j in 0..<nh {
        out_c.push(h[j])
        out_p.push(scaled[j])
      }
      let mut j = nh - 2
      while j >= 0 {
        out_c.push(360.0 - h[j])
        out_p.push(scaled[j])
        j = j - 1
      }
    }
    Bilateral90To270 => {
      let eps = 1.0e-7
      let p180 = interpolate_raw_plane(h, scaled, 180.0)
      out_c.push(0.0)
      out_p.push(p180)
      let mut j = nh - 1
      while j >= 0 {
        if h[j] > 90.0 + eps && h[j] < 180.0 - eps {
          out_c.push(180.0 - h[j])
          out_p.push(scaled[j])
        }
        j = j - 1
      }
      for k in 0..<nh {
        out_c.push(h[k])
        out_p.push(scaled[k])
      }
      let mut m = nh - 1
      while m >= 0 {
        if h[m] > 180.0 + eps && h[m] < 270.0 - eps {
          out_c.push(540.0 - h[m])
          out_p.push(scaled[m])
        }
        m = m - 1
      }
      out_c.push(360.0)
      out_p.push(p180)
    }
    FullAsymmetric => {
      for j in 0..<nh {
        out_c.push(h[j])
        out_p.push(scaled[j])
      }
      if h[nh - 1] < 360.0 - 1.0e-7 {
        out_c.push(360.0)
        out_p.push(scaled[0])
      } else {
        out_c[nh - 1] = 360.0
      }
    }
    _ =>
      for j in 0..<nh {
        out_c.push(h[j])
        out_p.push(scaled[j])
      }
  }
  (out_c, out_p)
}

///|
/// Build sorted unique breakpoints covering `[lo, hi]` intersected with `grid_points`.
fn sub_breakpoints(
  grid_points : Array[Double],
  lo : Double,
  hi : Double,
) -> Array[Double] {
  let eps = 1.0e-9
  let pts : Array[Double] = [lo]
  for g in grid_points {
    if g > lo + eps && g < hi - eps {
      pts.push(g)
    }
  }
  pts.push(hi)
  pts
}

///|
/// Evaluate a plane linearly along `v_angles` at `g`, returning `0.0` outside table bounds.
fn eval_plane_at_gamma(
  v_angles : Array[Double],
  plane : Array[Double],
  g : Double,
) -> Double {
  interp_1d_zero_outside(v_angles, plane, g)
}

///|
/// Exact bilinear solid-angle integral over `[gamma_low_deg, gamma_high_deg] x [c_low_deg, c_high_deg]`
/// using the expanded Type C mesh.
fn integrate_type_c_zone(
  v_angles : Array[Double],
  c_mesh : Array[Double],
  p_mesh : Array[Array[Double]],
  gamma_low_deg : Double,
  gamma_high_deg : Double,
  c_low_deg : Double,
  c_high_deg : Double,
) -> Double {
  if gamma_high_deg <= gamma_low_deg || c_high_deg <= c_low_deg {
    return 0.0
  }
  let v_min = v_angles[0]
  let v_max = v_angles[v_angles.length() - 1]
  let g_lo = if gamma_low_deg > v_min { gamma_low_deg } else { v_min }
  let g_hi = if gamma_high_deg < v_max { gamma_high_deg } else { v_max }
  if g_hi <= g_lo {
    return 0.0
  }
  let g_pts = sub_breakpoints(v_angles, g_lo, g_hi)
  let c_pts = sub_breakpoints(c_mesh, c_low_deg, c_high_deg)
  let mut total = 0.0
  for cj in 0..<(c_pts.length() - 1) {
    let c0 = c_pts[cj]
    let c1 = c_pts[cj + 1]
    let dc_rad = (c1 - c0) * DEG_TO_RAD
    if dc_rad <= 1.0e-15 {
      continue
    }
    let c_mid = 0.5 * (c0 + c1)
    let p_mid = interpolate_raw_plane(c_mesh, p_mesh, c_mid)
    for gi in 0..<(g_pts.length() - 1) {
      let g0 = g_pts[gi]
      let g1 = g_pts[gi + 1]
      let i0 = eval_plane_at_gamma(v_angles, p_mid, g0)
      let i1 = eval_plane_at_gamma(v_angles, p_mid, g1)
      total = total +
        dc_rad *
        exact_linear_sin_integral(g0 * DEG_TO_RAD, g1 * DEG_TO_RAD, i0, i1)
    }
  }
  total
}

///|
/// Exact luminous flux integration for Type B / Type A floodlight photometry (`dOmega = cos(a) da db`),
/// accounting for both lateral half-symmetry (`H in [0, 90]`) and vertical half-symmetry (`V in [0, 90]`).
fn integrate_type_ab_total(doc : IesDocument, tilt_deg : Double) -> Double {
  let scale = effective_candela_scale(doc, tilt_deg~)
  let h = doc.horizontal_angles
  let v = doc.vertical_angles
  let nh = h.length()
  let nv = v.length()
  if nh < 2 || nv < 2 {
    return 0.0
  }
  let h_sym_mult = match doc.symmetry {
    LateralHalfSymmetric => 2.0
    _ => 1.0
  }
  let v_sym_mult = if v[0] >= -1.0e-7 && v[nv - 1] > 0.0 { 2.0 } else { 1.0 }
  let mut total = 0.0
  for j in 0..<(nh - 1) {
    let dh_rad = (h[j + 1] - h[j]) * DEG_TO_RAD
    for i in 0..<(nv - 1) {
      let i0 = 0.5 * (doc.candela_raw[j][i] + doc.candela_raw[j + 1][i]) * scale
      let i1 = 0.5 *
        (doc.candela_raw[j][i + 1] + doc.candela_raw[j + 1][i + 1]) *
        scale
      total = total +
        dh_rad *
        exact_linear_cos_integral(
          v[i] * DEG_TO_RAD,
          v[i + 1] * DEG_TO_RAD,
          i0,
          i1,
        )
    }
  }
  total * h_sym_mult * v_sym_mult
}

///|
/// Compute included angular spread across `[-90°, 90°]` around `peak_coord` for Type B/A floodlight
/// beam (50% peak) or field (10% peak) classification along horizontal (`is_horizontal=true`) or vertical axis.
fn compute_ab_spread(
  doc : IesDocument,
  is_horizontal : Bool,
  fixed_angle : Double,
  peak_coord : Double,
  threshold : Double,
  tilt_deg : Double,
) -> Double {
  if threshold <= 0.0 {
    return 0.0
  }
  fn eval(coord : Double) -> Double {
    if is_horizontal {
      sample_candela(doc, fixed_angle, coord, tilt_deg~)
    } else {
      sample_candela(doc, coord, fixed_angle, tilt_deg~)
    }
  }

  let step = 0.25
  // Walk positive side from peak_coord toward +90°
  let mut pos_edge = 90.0
  let mut prev_a = peak_coord
  let mut prev_v = eval(peak_coord)
  if prev_v < threshold {
    return 0.0
  }
  let mut cur = peak_coord + step
  while cur <= 90.0 + 1.0e-9 {
    let a = if cur > 90.0 { 90.0 } else { cur }
    let v = eval(a)
    if prev_v >= threshold && v <= threshold {
      let dv = prev_v - v
      let frac = if dv <= 1.0e-15 { 0.0 } else { (prev_v - threshold) / dv }
      pos_edge = prev_a + frac * (a - prev_a)
      break
    }
    prev_a = a
    prev_v = v
    cur = cur + step
  }
  // Walk negative side from peak_coord toward -90°
  let mut neg_edge = -90.0
  prev_a = peak_coord
  prev_v = eval(peak_coord)
  cur = peak_coord - step
  while cur >= -90.0 - 1.0e-9 {
    let a = if cur < -90.0 { -90.0 } else { cur }
    let v = eval(a)
    if prev_v >= threshold && v <= threshold {
      let dv = prev_v - v
      let frac = if dv <= 1.0e-15 { 0.0 } else { (prev_v - threshold) / dv }
      neg_edge = prev_a + frac * (a - prev_a)
      break
    }
    prev_a = a
    prev_v = v
    cur = cur - step
  }
  pos_edge - neg_edge
}

///|
/// Compute exact zonal luminous flux (lumens) inside `[gamma_low_deg, gamma_high_deg]` and
/// `[c_low_deg, c_high_deg]` (Type C). For Type B/A, returns the total integrated flux when
/// covering the full hemisphere.
pub fn zonal_flux_ies(
  doc : IesDocument,
  gamma_low_deg : Double,
  gamma_high_deg : Double,
  c_low_deg~ : Double = 0.0,
  c_high_deg~ : Double = 360.0,
  tilt_deg~ : Double = 0.0,
) -> Double {
  match doc.photometric_type {
    TypeC => {
      let (c_mesh, p_mesh) = expand_type_c_mesh(doc, tilt_deg)
      integrate_type_c_zone(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        gamma_low_deg,
        gamma_high_deg,
        c_low_deg,
        c_high_deg,
      )
    }
    TypeB | TypeA => integrate_type_ab_total(doc, tilt_deg)
  }
}

///|
/// Find the half-beam angle in a single C-plane where intensity drops to `fraction * target_peak`.
fn find_plane_cutoff_angle(
  doc : IesDocument,
  c_deg : Double,
  threshold : Double,
  tilt_deg : Double,
) -> Double {
  if threshold <= 0.0 {
    return 0.0
  }
  let v = doc.vertical_angles
  let nv = v.length()
  if nv < 2 {
    return 0.0
  }
  // Start from peak vertical angle in this C-plane (or 0° for downlights)
  let vals : Array[Double] = Array::makei(nv, fn(i) {
    sample_candela(doc, v[i], c_deg, tilt_deg~)
  })
  let mut peak_idx = 0
  for i in 1..<nv {
    if vals[i] > vals[peak_idx] {
      peak_idx = i
    }
  }
  if vals[peak_idx] < threshold {
    return 0.0
  }
  // Walk outward toward increasing gamma until crossing below threshold
  let mut i = peak_idx
  while i + 1 < nv {
    if vals[i] >= threshold && vals[i + 1] <= threshold {
      let dv = vals[i] - vals[i + 1]
      let frac = if dv <= 1.0e-15 { 0.0 } else { (vals[i] - threshold) / dv }
      return v[i] + frac * (v[i + 1] - v[i])
    }
    i = i + 1
  }
  v[nv - 1]
}

///|
/// Compute full included angle across opposing half-planes `c_pos` and `c_neg = (c_pos + 180) % 360`.
fn compute_included_angle(
  doc : IesDocument,
  c_pos : Double,
  threshold : Double,
  tilt_deg : Double,
) -> Double {
  let a1 = find_plane_cutoff_angle(doc, c_pos, threshold, tilt_deg)
  let a2 = find_plane_cutoff_angle(doc, c_pos + 180.0, threshold, tilt_deg)
  a1 + a2
}

///|
/// Compute IESNA Spacing Criterion (`SC = 2 * tan(gamma_50)`) along C-plane `c_deg`
/// where `I(gamma) * cos^3(gamma) = 0.5 * I(0)`.
fn compute_spacing_criterion_plane(
  doc : IesDocument,
  c_deg : Double,
  tilt_deg : Double,
) -> Double {
  let i0 = sample_candela(doc, 0.0, c_deg, tilt_deg~)
  if i0 <= 1.0e-12 {
    return 0.0
  }
  let target = 0.5 * i0
  // Sample at 0.25-degree resolution across [0°, 85°] and refine linearly
  let steps = 340
  let step_deg = 0.25
  let mut prev_g = 0.0
  let mut prev_val = i0
  for s in 1..<=steps {
    let g = s.to_double() * step_deg
    let c = @math.cos(g * DEG_TO_RAD)
    let val = sample_candela(doc, g, c_deg, tilt_deg~) * c * c * c
    if prev_val >= target && val <= target {
      let dv = prev_val - val
      let frac = if dv <= 1.0e-15 { 0.0 } else { (prev_val - target) / dv }
      let g50 = prev_g + frac * (g - prev_g)
      return 2.0 * @math.tan(g50 * DEG_TO_RAD)
    }
    prev_g = g
    prev_val = val
  }
  0.0
}

///|
fn round_int(x : Double) -> Int32 {
  @math.round(x).to_int()
}

///|
fn compute_bug_rating(
  v_angles : Array[Double],
  c_mesh : Array[Double],
  p_mesh : Array[Array[Double]],
  sym : HorizontalSymmetry,
) -> BugRating {
  let fl = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 0.0, 30.0, 0.0, 180.0,
  )
  let fm = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 30.0, 60.0, 0.0, 180.0,
  )
  let fh = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 60.0, 80.0, 0.0, 180.0,
  )
  let fvh = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 80.0, 90.0, 0.0, 180.0,
  )

  let bl = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 0.0, 30.0, 180.0, 360.0,
  )
  let bm = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 30.0, 60.0, 180.0, 360.0,
  )
  let bh = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 60.0, 80.0, 180.0, 360.0,
  )
  let bvh = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 80.0, 90.0, 180.0, 360.0,
  )

  let ul = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 90.0, 100.0, 0.0, 360.0,
  )
  let uh = integrate_type_c_zone(
    v_angles, c_mesh, p_mesh, 100.0, 180.0, 0.0, 360.0,
  )

  let total_bug = fl + fm + fh + fvh + bl + bm + bh + bvh + ul + uh
  let eps = 1.0e-9

  // IES TM-15-11/20 Table A-1: Backlight (B)
  let b_rating = if bh <= 110.0 + eps && bm <= 220.0 + eps && bl <= 110.0 + eps {
    0
  } else if bh <= 500.0 + eps && bm <= 1000.0 + eps && bl <= 500.0 + eps {
    1
  } else if bh <= 1000.0 + eps && bm <= 2500.0 + eps && bl <= 1000.0 + eps {
    2
  } else if bh <= 2500.0 + eps && bm <= 5000.0 + eps && bl <= 2500.0 + eps {
    3
  } else if bh <= 5000.0 + eps && bm <= 8500.0 + eps && bl <= 5000.0 + eps {
    4
  } else {
    5
  }

  // IES TM-15-11/20 Table A-2: Uplight (U)
  let u_rating = if uh <= eps && ul <= eps {
    0
  } else if uh <= 10.0 + eps && ul <= 10.0 + eps {
    1
  } else if uh <= 50.0 + eps && ul <= 50.0 + eps {
    2
  } else if uh <= 500.0 + eps && ul <= 100.0 + eps {
    3
  } else if uh <= 1000.0 + eps && ul <= 250.0 + eps {
    4
  } else {
    5
  }

  // IES TM-15-11/20 Table A-3: Glare (G)
  // Quadrilateral symmetry holds for AxialSymmetric/QuadrantSymmetric OR when all 8 horizontal
  // downward octants fall within +/-10% of the mean octant flux per IES TM-15 Addendum A.
  let is_quad_sym = match sym {
    AxialSymmetric | QuadrantSymmetric => true
    _ => {
      let octs : Array[Double] = Array::makei(8, fn(k) {
        integrate_type_c_zone(
          v_angles,
          c_mesh,
          p_mesh,
          0.0,
          90.0,
          (k * 45).to_double(),
          ((k + 1) * 45).to_double(),
        )
      })
      let mut sum_oct = 0.0
      for o in octs {
        sum_oct = sum_oct + o
      }
      let mean_oct = sum_oct / 8.0
      if mean_oct <= 1.0e-9 {
        false
      } else {
        let mut all_within = true
        for o in octs {
          if abs_double(o - mean_oct) > 0.10 * mean_oct + 1.0e-9 {
            all_within = false
          }
        }
        all_within
      }
    }
  }
  let g_rating = if is_quad_sym {
    if fvh <= 10.0 + eps &&
      bvh <= 10.0 + eps &&
      fh <= 660.0 + eps &&
      bh <= 660.0 + eps {
      0
    } else if fvh <= 100.0 + eps &&
      bvh <= 100.0 + eps &&
      fh <= 1800.0 + eps &&
      bh <= 1800.0 + eps {
      1
    } else if fvh <= 225.0 + eps &&
      bvh <= 225.0 + eps &&
      fh <= 5000.0 + eps &&
      bh <= 5000.0 + eps {
      2
    } else if fvh <= 500.0 + eps &&
      bvh <= 500.0 + eps &&
      fh <= 7500.0 + eps &&
      bh <= 7500.0 + eps {
      3
    } else if fvh <= 750.0 + eps &&
      bvh <= 750.0 + eps &&
      fh <= 12000.0 + eps &&
      bh <= 12000.0 + eps {
      4
    } else {
      5
    }
  } else if fvh <= 10.0 + eps &&
    bvh <= 10.0 + eps &&
    fh <= 660.0 + eps &&
    bh <= 110.0 + eps {
    0
  } else if fvh <= 100.0 + eps &&
    bvh <= 100.0 + eps &&
    fh <= 1800.0 + eps &&
    bh <= 500.0 + eps {
    1
  } else if fvh <= 225.0 + eps &&
    bvh <= 225.0 + eps &&
    fh <= 5000.0 + eps &&
    bh <= 1000.0 + eps {
    2
  } else if fvh <= 500.0 + eps &&
    bvh <= 500.0 + eps &&
    fh <= 7500.0 + eps &&
    bh <= 2500.0 + eps {
    3
  } else if fvh <= 750.0 + eps &&
    bvh <= 750.0 + eps &&
    fh <= 12000.0 + eps &&
    bh <= 5000.0 + eps {
    4
  } else {
    5
  }

  let rating_string = "B" +
    b_rating.to_string() +
    "-U" +
    u_rating.to_string() +
    "-G" +
    g_rating.to_string()
  {
    fl_lumens: fl,
    fm_lumens: fm,
    fh_lumens: fh,
    fvh_lumens: fvh,
    bl_lumens: bl,
    bm_lumens: bm,
    bh_lumens: bh,
    bvh_lumens: bvh,
    ul_lumens: ul,
    uh_lumens: uh,
    total_bug_lumens: total_bug,
    b_rating,
    u_rating,
    g_rating,
    rating_string,
  }
}

///|
/// Run full spherical integration and photometric classification on an `IesDocument`.
pub fn analyze_ies(
  doc : IesDocument,
  tilt_deg~ : Double = 0.0,
) -> PhotometryMetrics {
  let scale = effective_candela_scale(doc, tilt_deg~)
  let mut peak_cd = 0.0
  let mut peak_v = if doc.vertical_angles.length() > 0 {
    doc.vertical_angles[0]
  } else {
    0.0
  }
  let mut peak_h = if doc.horizontal_angles.length() > 0 {
    doc.horizontal_angles[0]
  } else {
    0.0
  }
  for j in 0..<doc.horizontal_angles.length() {
    for i in 0..<doc.vertical_angles.length() {
      let cd = doc.candela_raw[j][i] * scale
      if cd > peak_cd {
        peak_cd = cd
        peak_v = doc.vertical_angles[i]
        peak_h = doc.horizontal_angles[j]
      }
    }
  }
  let nadir_cd = sample_candela(doc, 0.0, 0.0, tilt_deg~)
  let is_abs = doc.lumens_per_lamp < 0.0

  match doc.photometric_type {
    TypeC => {
      let (c_mesh, p_mesh) = expand_type_c_mesh(doc, tilt_deg)
      let downward = integrate_type_c_zone(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        0.0,
        90.0,
        0.0,
        360.0,
      )
      let upward = integrate_type_c_zone(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        90.0,
        180.0,
        0.0,
        360.0,
      )
      let total = downward + upward
      let nominal = if is_abs {
        total
      } else {
        doc.num_lamps.to_double() * doc.lumens_per_lamp
      }
      let dff_pct = if total > 0.0 { downward / total * 100.0 } else { 0.0 }
      let uff_pct = if total > 0.0 { upward / total * 100.0 } else { 0.0 }
      let lor_pct = if nominal > 0.0 { total / nominal * 100.0 } else { 0.0 }
      let dlor_pct = if nominal > 0.0 {
        downward / nominal * 100.0
      } else {
        0.0
      }
      let ulor_pct = if nominal > 0.0 { upward / nominal * 100.0 } else { 0.0 }
      let efficacy = if doc.input_watts > 0.0 {
        total / doc.input_watts
      } else {
        0.0
      }

      // CIE Flux Codes N1..N5 (exact cos(gamma) = 3/4, 1/2, 1/4, 0)
      let g_n1 = @math.acos(0.75) * RAD_TO_DEG
      let g_n2 = 60.0
      let g_n3 = @math.acos(0.25) * RAD_TO_DEG
      let f_n1 = integrate_type_c_zone(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        0.0,
        g_n1,
        0.0,
        360.0,
      )
      let f_n2 = integrate_type_c_zone(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        0.0,
        g_n2,
        0.0,
        360.0,
      )
      let f_n3 = integrate_type_c_zone(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        0.0,
        g_n3,
        0.0,
        360.0,
      )
      let n1 = if downward > 0.0 { f_n1 / downward * 100.0 } else { 0.0 }
      let n2 = if downward > 0.0 { f_n2 / downward * 100.0 } else { 0.0 }
      let n3 = if downward > 0.0 { f_n3 / downward * 100.0 } else { 0.0 }
      let n4 = dff_pct
      let n5 = lor_pct
      let code_string = round_int(n1).to_string() +
        " " +
        round_int(n2).to_string() +
        " " +
        round_int(n3).to_string() +
        " " +
        round_int(n4).to_string() +
        " " +
        round_int(n5).to_string()
      let cie_flux_code : CieFluxCode = { n1, n2, n3, n4, n5, code_string, }

      let bug_rating = compute_bug_rating(
        doc.vertical_angles,
        c_mesh,
        p_mesh,
        doc.symmetry,
      )

      // 18 standard 10-degree zonal lumen bands
      let zonal_10deg : Array[ZonalFlux] = []
      for k in 0..<18 {
        let g0 = (k * 10).to_double()
        let g1 = ((k + 1) * 10).to_double()
        let lm = integrate_type_c_zone(
          doc.vertical_angles,
          c_mesh,
          p_mesh,
          g0,
          g1,
          0.0,
          360.0,
        )
        let pct = if total > 0.0 { lm / total * 100.0 } else { 0.0 }
        zonal_10deg.push({
          gamma_low_deg: g0,
          gamma_high_deg: g1,
          lumens: lm,
          pct_of_total: pct,
        })
      }

      let beam_c0 = compute_included_angle(doc, 0.0, 0.5 * peak_cd, tilt_deg)
      let beam_c90 = compute_included_angle(doc, 90.0, 0.5 * peak_cd, tilt_deg)
      let field_c0 = compute_included_angle(doc, 0.0, 0.1 * peak_cd, tilt_deg)
      let field_c90 = compute_included_angle(doc, 90.0, 0.1 * peak_cd, tilt_deg)
      let sc_c0 = compute_spacing_criterion_plane(doc, 0.0, tilt_deg)
      let sc_c90 = compute_spacing_criterion_plane(doc, 90.0, tilt_deg)

      {
        total_lumens: total,
        downward_lumens: downward,
        upward_lumens: upward,
        nominal_lamp_lumens: nominal,
        is_absolute_photometry: is_abs,
        dff_pct,
        uff_pct,
        dlor_pct,
        ulor_pct,
        lor_pct,
        input_watts: doc.input_watts,
        efficacy_lm_per_w: efficacy,
        peak_candela: peak_cd,
        peak_vertical_deg: peak_v,
        peak_horizontal_deg: peak_h,
        nadir_candela: nadir_cd,
        beam_angle_c0_deg: beam_c0,
        beam_angle_c90_deg: beam_c90,
        field_angle_c0_deg: field_c0,
        field_angle_c90_deg: field_c90,
        spacing_criterion_c0: sc_c0,
        spacing_criterion_c90: sc_c90,
        cie_flux_code,
        bug_rating,
        zonal_10deg,
      }
    }
    TypeB | TypeA => {
      let total = integrate_type_ab_total(doc, tilt_deg)
      let nominal = if is_abs {
        total
      } else {
        doc.num_lamps.to_double() * doc.lumens_per_lamp
      }
      let lor_pct = if nominal > 0.0 { total / nominal * 100.0 } else { 0.0 }
      let efficacy = if doc.input_watts > 0.0 {
        total / doc.input_watts
      } else {
        0.0
      }
      let empty_bug : BugRating = {
        fl_lumens: 0.0,
        fm_lumens: 0.0,
        fh_lumens: 0.0,
        fvh_lumens: 0.0,
        bl_lumens: 0.0,
        bm_lumens: 0.0,
        bh_lumens: 0.0,
        bvh_lumens: 0.0,
        ul_lumens: 0.0,
        uh_lumens: 0.0,
        total_bug_lumens: 0.0,
        b_rating: 0,
        u_rating: 0,
        g_rating: 0,
        rating_string: "N/A",
      }
      let cie_flux_code : CieFluxCode = {
        n1: 0.0,
        n2: 0.0,
        n3: 0.0,
        n4: 100.0,
        n5: lor_pct,
        code_string: "0 0 0 100 " + round_int(lor_pct).to_string(),
      }
      let beam_h = compute_ab_spread(
        doc,
        true,
        peak_v,
        peak_h,
        0.5 * peak_cd,
        tilt_deg,
      )
      let beam_v = compute_ab_spread(
        doc,
        false,
        peak_h,
        peak_v,
        0.5 * peak_cd,
        tilt_deg,
      )
      let field_h = compute_ab_spread(
        doc,
        true,
        peak_v,
        peak_h,
        0.1 * peak_cd,
        tilt_deg,
      )
      let field_v = compute_ab_spread(
        doc,
        false,
        peak_h,
        peak_v,
        0.1 * peak_cd,
        tilt_deg,
      )
      {
        total_lumens: total,
        downward_lumens: total,
        upward_lumens: 0.0,
        nominal_lamp_lumens: nominal,
        is_absolute_photometry: is_abs,
        dff_pct: 100.0,
        uff_pct: 0.0,
        dlor_pct: lor_pct,
        ulor_pct: 0.0,
        lor_pct,
        input_watts: doc.input_watts,
        efficacy_lm_per_w: efficacy,
        peak_candela: peak_cd,
        peak_vertical_deg: peak_v,
        peak_horizontal_deg: peak_h,
        nadir_candela: nadir_cd,
        beam_angle_c0_deg: beam_h,
        beam_angle_c90_deg: beam_v,
        field_angle_c0_deg: field_h,
        field_angle_c90_deg: field_v,
        spacing_criterion_c0: 0.0,
        spacing_criterion_c90: 0.0,
        cie_flux_code,
        bug_rating: empty_bug,
        zonal_10deg: [],
      }
    }
  }
}

///|
/// Generate a regular 2D spherical photometric lookup table (LUT) suitable for direct upload as a
/// WebGL/WebGPU/3D PBR luminaire profile texture (`[height][width]`).
pub fn generate_spherical_lut(
  doc : IesDocument,
  width : Int32,
  height : Int32,
  normalized~ : Bool = true,
  tilt_deg~ : Double = 0.0,
) -> Result[SphericalLut, PhotometryError] {
  if width < 2 || height < 2 || width > 2048 || height > 1024 {
    return Err(
      InvalidGridSpec(
        "Spherical LUT dimensions must satisfy 2 <= width <= 2048 and 2 <= height <= 1024, got (" +
        width.to_string() +
        ", " +
        height.to_string() +
        ")",
      ),
    )
  }
  let metrics = analyze_ies(doc, tilt_deg~)
  let norm_div = if normalized && metrics.peak_candela > 0.0 {
    metrics.peak_candela
  } else {
    1.0
  }
  let (v_min, v_max, h_min, h_max, h_periodic) = match doc.photometric_type {
    TypeC => (0.0, 180.0, 0.0, 360.0, true)
    TypeB | TypeA => (-90.0, 90.0, -90.0, 90.0, false)
  }
  let values : Array[Array[Double]] = Array::makei(height, fn(iy) {
    let v_deg = v_min +
      (v_max - v_min) * iy.to_double() / (height - 1).to_double()
    Array::makei(width, fn(ix) {
      let h_deg = if h_periodic {
        h_min + (h_max - h_min) * ix.to_double() / width.to_double()
      } else {
        h_min + (h_max - h_min) * ix.to_double() / (width - 1).to_double()
      }
      let cd = sample_candela(doc, v_deg, h_deg, tilt_deg~)
      if normalized {
        cd / norm_div
      } else {
        cd
      }
    })
  })
  Ok({
    width,
    height,
    normalized,
    peak_candela: metrics.peak_candela,
    total_lumens: metrics.total_lumens,
    vertical_min_deg: v_min,
    vertical_max_deg: v_max,
    horizontal_min_deg: h_min,
    horizontal_max_deg: h_max,
    values,
  })
}
