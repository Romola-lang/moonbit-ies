///|
/// Generate a regular `cols x rows` luminaire ceiling array inside `[x_min_m, x_max_m] x [y_min_m, y_max_m]`
/// using standard half-pitch wall setback (`spacing / 2` from room boundaries).
pub fn generate_rectangular_layout(
  doc : IesDocument,
  x_min_m : Double,
  x_max_m : Double,
  y_min_m : Double,
  y_max_m : Double,
  mount_z_m : Double,
  cols : Int32,
  rows : Int32,
  yaw_deg~ : Double = 0.0,
  maintenance_factor~ : Double = 0.85,
) -> Result[Array[LuminairePlacement], PhotometryError] {
  if cols < 1 || rows < 1 {
    return Err(
      InvalidGridSpec(
        "Layout cols and rows must be >= 1, got (" +
        cols.to_string() +
        ", " +
        rows.to_string() +
        ")",
      ),
    )
  }
  if !is_finite_double(x_min_m) ||
    !is_finite_double(x_max_m) ||
    !is_finite_double(y_min_m) ||
    !is_finite_double(y_max_m) ||
    !is_finite_double(mount_z_m) ||
    !is_finite_double(yaw_deg) ||
    !is_finite_double(maintenance_factor) {
    return Err(InvalidGridSpec("Layout parameters must be finite"))
  }
  if x_max_m < x_min_m || y_max_m < y_min_m {
    return Err(InvalidGridSpec("Layout max bounds must be >= min bounds"))
  }
  if maintenance_factor <= 0.0 {
    return Err(InvalidGridSpec("Layout maintenance_factor must be > 0"))
  }
  let dx = (x_max_m - x_min_m) / cols.to_double()
  let dy = (y_max_m - y_min_m) / rows.to_double()
  let placements : Array[LuminairePlacement] = []
  let mut idx = 1
  for r in 0..<rows {
    let y = y_min_m + (r.to_double() + 0.5) * dy
    for c in 0..<cols {
      let x = x_min_m + (c.to_double() + 0.5) * dx
      placements.push({
        label: "L" + idx.to_string(),
        doc,
        x_m: x,
        y_m: y,
        z_m: mount_z_m,
        yaw_deg,
        maintenance_factor,
      })
      idx = idx + 1
    }
  }
  Ok(placements)
}

///|
/// Compute horizontal illuminance (`lux = lm/m²`) at a single point `(x_m, y_m, z_plane_m)`
/// from a list of positioned/rotated luminaires using the exact inverse-square cosine law:
/// `E = sum_k (I_k(gamma, C) * MF_k * cos(gamma) / r^2)`.
pub fn compute_point_illuminance(
  placements : Array[LuminairePlacement],
  x_m : Double,
  y_m : Double,
  z_plane_m : Double,
) -> Double {
  let mut total_lux = 0.0
  for p in placements {
    let dx = x_m - p.x_m
    let dy = y_m - p.y_m
    let h = p.z_m - z_plane_m
    if h <= 1.0e-9 {
      continue
    }
    let horiz2 = dx * dx + dy * dy
    let r2 = horiz2 + h * h
    if r2 <= 1.0e-12 {
      continue
    }
    let r = r2.sqrt()
    let raw_cos = h / r
    let cos_g = if raw_cos > 1.0 {
      1.0
    } else if raw_cos < 0.0 {
      0.0
    } else {
      raw_cos
    }
    let gamma_deg = @math.acos(cos_g) * RAD_TO_DEG
    let c_deg = if horiz2 <= 1.0e-18 {
      0.0
    } else {
      wrap_deg_360(@math.atan2(dy, dx) * RAD_TO_DEG - p.yaw_deg)
    }
    let cd = sample_candela(p.doc, gamma_deg, c_deg) * p.maintenance_factor
    total_lux = total_lux + cd * cos_g / r2
  }
  total_lux
}

///|
/// Compute a 2D horizontal working-plane illuminance grid (in lux) and uniformity metrics
/// (`E_min`, `E_avg`, `E_max`, `U0 = E_min / E_avg`, `Ud = E_min / E_max`).
pub fn compute_illuminance_grid(
  placements : Array[LuminairePlacement],
  spec : IlluminanceGridSpec,
) -> Result[IlluminanceGridResult, PhotometryError] {
  if placements.length() == 0 {
    return Err(InvalidGridSpec("At least one luminaire placement is required"))
  }
  if spec.nx < 1 || spec.ny < 1 {
    return Err(
      InvalidGridSpec(
        "Grid dimensions nx and ny must be >= 1, got (" +
        spec.nx.to_string() +
        ", " +
        spec.ny.to_string() +
        ")",
      ),
    )
  }
  if !is_finite_double(spec.x_min_m) ||
    !is_finite_double(spec.x_max_m) ||
    !is_finite_double(spec.y_min_m) ||
    !is_finite_double(spec.y_max_m) ||
    !is_finite_double(spec.z_plane_m) {
    return Err(InvalidGridSpec("Grid coordinates must be finite"))
  }
  if spec.x_max_m < spec.x_min_m || spec.y_max_m < spec.y_min_m {
    return Err(
      InvalidGridSpec("Grid max coordinates must be >= min coordinates"),
    )
  }
  for idx in 0..<placements.length() {
    let p = placements[idx]
    if !is_finite_double(p.x_m) ||
      !is_finite_double(p.y_m) ||
      !is_finite_double(p.z_m) ||
      !is_finite_double(p.yaw_deg) ||
      !is_finite_double(p.maintenance_factor) {
      return Err(
        InvalidGridSpec(
          "Luminaire placement #" +
          idx.to_string() +
          " has non-finite coordinate or factor",
        ),
      )
    }
    if p.maintenance_factor <= 0.0 {
      return Err(
        InvalidGridSpec(
          "Luminaire placement #" +
          idx.to_string() +
          " maintenance_factor must be > 0",
        ),
      )
    }
    match p.doc.photometric_type {
      TypeC => ()
      TypeB | TypeA =>
        return Err(
          InvalidGridSpec(
            "Horizontal working-plane illuminance grid requires Type C photometry (placement #" +
            idx.to_string() +
            ")",
          ),
        )
    }
  }

  let xs_m : Array[Double] = Array::makei(spec.nx, fn(ix) {
    if spec.nx == 1 {
      0.5 * (spec.x_min_m + spec.x_max_m)
    } else {
      spec.x_min_m +
      (spec.x_max_m - spec.x_min_m) * ix.to_double() / (spec.nx - 1).to_double()
    }
  })
  let ys_m : Array[Double] = Array::makei(spec.ny, fn(iy) {
    if spec.ny == 1 {
      0.5 * (spec.y_min_m + spec.y_max_m)
    } else {
      spec.y_min_m +
      (spec.y_max_m - spec.y_min_m) * iy.to_double() / (spec.ny - 1).to_double()
    }
  })

  let lux_grid : Array[Array[Double]] = []
  let mut min_lux = 0.0
  let mut max_lux = 0.0
  let mut sum_lux = 0.0
  let mut first = true
  for iy in 0..<spec.ny {
    let row : Array[Double] = []
    let y = ys_m[iy]
    for ix in 0..<spec.nx {
      let lux = compute_point_illuminance(
        placements,
        xs_m[ix],
        y,
        spec.z_plane_m,
      )
      row.push(lux)
      if first {
        min_lux = lux
        max_lux = lux
        first = false
      } else {
        if lux < min_lux {
          min_lux = lux
        }
        if lux > max_lux {
          max_lux = lux
        }
      }
      sum_lux = sum_lux + lux
    }
    lux_grid.push(row)
  }

  let total_pts = (spec.nx * spec.ny).to_double()
  let avg_lux = if total_pts > 0.0 { sum_lux / total_pts } else { 0.0 }
  let u0 = if avg_lux > 0.0 { min_lux / avg_lux } else { 0.0 }
  let ud = if max_lux > 0.0 { min_lux / max_lux } else { 0.0 }
  let luminaire_positions : Array[(Double, Double, Double, String)] = Array::makei(
    placements.length(),
    fn(i) {
      let p = placements[i]
      (p.x_m, p.y_m, p.z_m, p.label)
    },
  )

  Ok({
    spec,
    luminaire_count: placements.length(),
    luminaire_positions,
    xs_m,
    ys_m,
    lux_grid,
    min_lux,
    avg_lux,
    max_lux,
    uniformity_u0: u0,
    uniformity_ud: ud,
  })
}
