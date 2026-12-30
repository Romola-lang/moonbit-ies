///|
/// Format a finite double to a fixed number of decimal places for deterministic reports and SVG labels.
fn format_fixed(value : Double, decimals : Int32) -> String {
  if !is_finite_double(value) {
    return "NaN"
  }
  let negative = value < 0.0
  let v = if negative { -value } else { value }
  if decimals <= 0 {
    let rounded = @math.round(v).to_int64()
    if negative && rounded > 0L {
      "-" + rounded.to_string()
    } else {
      rounded.to_string()
    }
  } else {
    let mut scale = 1.0
    for _i in 0..<decimals {
      scale = scale * 10.0
    }
    let scaled = @math.round(v * scale).to_int64()
    let factor = scale.to_int64()
    let whole = scaled / factor
    let frac = scaled % factor
    let frac_str = frac.to_string()
    let sb = StringBuilder(capacity=24)
    if negative && scaled > 0L {
      sb.write_char('-')
    }
    sb.write_string(whole.to_string())
    sb.write_char('.')
    let pad = decimals - frac_str.length()
    for _p in 0..<pad {
      sb.write_char('0')
    }
    sb.write_string(frac_str)
    sb.to_string()
  }
}

///|
/// Perform independent fail-closed integrity and flux conservation auditing on an `IesDocument`.
/// Never swallows sub-check failures; fails if zero integrated flux or any invariant is violated.
pub fn audit_ies(
  doc : IesDocument,
  config~ : AuditConfig = AuditConfig::default(),
  tilt_deg~ : Double = 0.0,
) -> IesAuditCertificate {
  let metrics = analyze_ies(doc, tilt_deg~)
  let canonical = serialize_ies(doc)
  let digest = sha256_string_hex(canonical)
  let checks : Array[AuditCheck] = []

  // 1. Valid non-empty monotonic angular grid
  let nv = doc.vertical_angles.length()
  let nh = doc.horizontal_angles.length()
  let mut grid_ok = nv >= 2 && nh >= 1 && doc.candela_raw.length() == nh
  for i in 0..<nv {
    if !is_finite_double(doc.vertical_angles[i]) ||
      (i > 0 && doc.vertical_angles[i] <= doc.vertical_angles[i - 1]) {
      grid_ok = false
    }
  }
  for j in 0..<nh {
    if !is_finite_double(doc.horizontal_angles[j]) ||
      (j > 0 && doc.horizontal_angles[j] <= doc.horizontal_angles[j - 1]) ||
      doc.candela_raw[j].length() != nv {
      grid_ok = false
    }
  }
  checks.push({
    name: "valid_angular_grid",
    passed: grid_ok,
    measured: nv.to_string() + "x" + nh.to_string(),
    threshold: ">=2 vertical, >=1 horizontal, strictly monotonic",
    detail: if grid_ok {
      "Vertical and horizontal angular tables are strictly monotonic and dimensionally consistent"
    } else {
      "Angular table monotonicity or candela matrix dimensions violated"
    },
  })

  // 2. Non-negative finite candela & positive peak
  let mut neg_or_nan = 0
  for plane in doc.candela_raw {
    for cd in plane {
      if !is_finite_double(cd) || cd < 0.0 {
        neg_or_nan = neg_or_nan + 1
      }
    }
  }
  let cd_ok = neg_or_nan == 0 && metrics.peak_candela > 0.0
  checks.push({
    name: "non_negative_candela",
    passed: cd_ok,
    measured: "invalid=" +
    neg_or_nan.to_string() +
    ", peak=" +
    format_fixed(metrics.peak_candela, 2) +
    " cd",
    threshold: "invalid=0, peak>0 cd",
    detail: if cd_ok {
      "All candela entries are finite non-negative with positive luminous peak"
    } else {
      "Found negative/non-finite candela entries or zero peak intensity"
    },
  })

  // 3. Non-zero integrated flux (eliminates zero-valid-sample audit illusion)
  let flux_nonzero = is_finite_double(metrics.total_lumens) &&
    metrics.total_lumens > 0.0
  checks.push({
    name: "nonzero_integrated_flux",
    passed: flux_nonzero,
    measured: format_fixed(metrics.total_lumens, 3) + " lm",
    threshold: "> 0 lm",
    detail: if flux_nonzero {
      "Spherical integration produced strictly positive luminous flux"
    } else {
      "Integrated luminous flux is zero or non-finite"
    },
  })

  // 4. Flux conservation across hemispheres, 10-degree bands, and TM-15 BUG sub-zones
  let hemi_err = abs_double(
    metrics.downward_lumens + metrics.upward_lumens - metrics.total_lumens,
  )
  let mut zonal_sum = 0.0
  for z in metrics.zonal_10deg {
    zonal_sum = zonal_sum + z.lumens
  }
  let zonal_err = match doc.photometric_type {
    TypeC => abs_double(zonal_sum - metrics.total_lumens)
    TypeB | TypeA => 0.0
  }
  let bug_err = match doc.photometric_type {
    TypeC =>
      abs_double(metrics.bug_rating.total_bug_lumens - metrics.total_lumens)
    TypeB | TypeA => 0.0
  }
  let max_cons_err = {
    let m1 = if hemi_err > zonal_err { hemi_err } else { zonal_err }
    if bug_err > m1 {
      bug_err
    } else {
      m1
    }
  }
  let cons_tol = 1.0e-9 *
    (if metrics.total_lumens > 1.0 { metrics.total_lumens } else { 1.0 })
  let cons_ok = flux_nonzero && max_cons_err <= cons_tol
  checks.push({
    name: "flux_conservation",
    passed: cons_ok,
    measured: "max_residual=" + format_fixed(max_cons_err, 9) + " lm",
    threshold: "<= " + format_fixed(cons_tol, 9) + " lm",
    detail: if cons_ok {
      "Downward+Upward, 10-deg zonal bands, and 10 TM-15 BUG sub-zones conserve total flux"
    } else {
      "Spherical zonal decomposition failed flux conservation check"
    },
  })

  // 5. Azimuthal symmetry closure consistency (C=0° vs C=360° for FullAsymmetric)
  let mut closure_rel = 0.0
  match doc.symmetry {
    FullAsymmetric =>
      if nh >= 2 && abs_double(doc.horizontal_angles[nh - 1] - 360.0) <= 1.0e-6 {
        let scale = effective_candela_scale(doc)
        let denom = if metrics.peak_candela > 1.0 {
          metrics.peak_candela
        } else {
          1.0
        }
        for i in 0..<nv {
          let d = abs_double(doc.candela_raw[0][i] - doc.candela_raw[nh - 1][i]) *
            scale /
            denom
          if d > closure_rel {
            closure_rel = d
          }
        }
      }
    AxialSymmetric
    | QuadrantSymmetric
    | Bilateral0To180
    | Bilateral90To270
    | LateralHalfSymmetric
    | LateralFull => ()
  }
  let closure_ok = closure_rel <= config.max_closure_rel_err
  checks.push({
    name: "symmetry_closure",
    passed: closure_ok,
    measured: "rel_err=" + format_fixed(closure_rel, 6),
    threshold: "<= " + format_fixed(config.max_closure_rel_err, 6),
    detail: if closure_ok {
      "Horizontal plane periodicity and symmetry boundaries are self-consistent"
    } else {
      "C=0° and C=360° planes diverge beyond closure tolerance"
    },
  })

  // 6. LOR physical conservation bounds
  let lor_ok = if metrics.is_absolute_photometry {
    abs_double(metrics.lor_pct - 100.0) <= 1.0e-6 && flux_nonzero
  } else {
    metrics.lor_pct >= config.min_lor_pct &&
    metrics.lor_pct <= config.max_lor_pct
  }
  checks.push({
    name: "lor_physical_bounds",
    passed: lor_ok,
    measured: format_fixed(metrics.lor_pct, 2) + "%",
    threshold: if metrics.is_absolute_photometry {
      "100.00% (absolute photometry)"
    } else {
      "[" +
      format_fixed(config.min_lor_pct, 1) +
      "%, " +
      format_fixed(config.max_lor_pct, 1) +
      "%]"
    },
    detail: if lor_ok {
      "Integrated luminous flux is physically consistent with nominal lamp lumen rating"
    } else {
      "Integrated LOR falls outside physically permissible bounds (check lumens/lamp or multiplier)"
    },
  })

  // 7. TILT=INCLUDE & SI dimensional unit consistency
  let mut tilt_ok = true
  match doc.tilt {
    TiltData::None => ()
    TiltData::Include(t) =>
      if t.lamp_to_luminaire_geometry < 1 ||
        t.lamp_to_luminaire_geometry > 3 ||
        t.angles.length() < 1 ||
        t.angles.length() != t.multiplying_factors.length() {
        tilt_ok = false
      } else {
        let mut pos_factor = false
        for k in 0..<t.angles.length() {
          if !is_finite_double(t.angles[k]) ||
            t.angles[k] < 0.0 ||
            t.angles[k] > 180.0 ||
            (k > 0 && t.angles[k] <= t.angles[k - 1]) {
            tilt_ok = false
          }
          if !is_finite_double(t.multiplying_factors[k]) ||
            t.multiplying_factors[k] < 0.0 {
            tilt_ok = false
          }
          if t.multiplying_factors[k] > 0.0 {
            pos_factor = true
          }
        }
        if !pos_factor {
          tilt_ok = false
        }
      }
  }
  let mults_ok = doc.num_lamps >= 1 &&
    is_finite_double(doc.candela_multiplier) &&
    doc.candela_multiplier > 0.0 &&
    is_finite_double(doc.ballast_factor) &&
    doc.ballast_factor > 0.0 &&
    is_finite_double(doc.ballast_lamp_factor) &&
    doc.ballast_lamp_factor > 0.0
  let expected_scale = doc.units_type.to_meters_factor()
  let dim_drift = abs_double(doc.width_m - doc.width_raw * expected_scale) +
    abs_double(doc.length_m - doc.length_raw * expected_scale) +
    abs_double(doc.height_m - doc.height_raw * expected_scale)
  let dims_ok = is_finite_double(doc.width_m) &&
    is_finite_double(doc.length_m) &&
    is_finite_double(doc.height_m) &&
    dim_drift <= 1.0e-12
  let tilt_dim_ok = tilt_ok && dims_ok && mults_ok
  checks.push({
    name: "tilt_and_unit_consistency",
    passed: tilt_dim_ok,
    measured: "dim_drift=" + format_fixed(dim_drift, 12) + " m",
    threshold: "valid TILT, positive multipliers & unit scale drift <= 1e-12 m",
    detail: if tilt_dim_ok {
      "TILT table, positive photometric multipliers, and feet/meters SI dimensional normalization verified"
    } else {
      "TILT=INCLUDE validation, positive multiplier check, or SI meter dimensional consistency failed"
    },
  })

  // 8. Luminous efficacy threshold gate
  let eff_ok = if config.min_efficacy_lm_per_w <= 0.0 {
    doc.input_watts >= 0.0 && is_finite_double(metrics.efficacy_lm_per_w)
  } else {
    doc.input_watts > 0.0 &&
    metrics.efficacy_lm_per_w >= config.min_efficacy_lm_per_w
  }
  checks.push({
    name: "efficacy_threshold",
    passed: eff_ok,
    measured: format_fixed(metrics.efficacy_lm_per_w, 2) + " lm/W",
    threshold: ">= " + format_fixed(config.min_efficacy_lm_per_w, 2) + " lm/W",
    detail: if eff_ok {
      "Luminaire luminous efficacy meets configured threshold"
    } else {
      "Luminaire efficacy fell below configured minimum lm/W threshold"
    },
  })

  let mut passed = 0
  for c in checks {
    if c.passed {
      passed = passed + 1
    }
  }
  let total_checks = checks.length()
  {
    certified: passed == total_checks,
    format: doc.version.header_string(),
    luminaire_name: doc.display_name(),
    canonical_sha256_hex: digest,
    passed_checks: passed,
    total_checks,
    total_lumens: metrics.total_lumens,
    lor_pct: metrics.lor_pct,
    dff_pct: metrics.dff_pct,
    efficacy_lm_per_w: metrics.efficacy_lm_per_w,
    peak_candela: metrics.peak_candela,
    bug_rating: metrics.bug_rating.rating_string,
    checks,
  }
}

///|
/// Perform independent integrity, flux conservation, and header-consistency auditing on an `LdtDocument`.
pub fn audit_ldt(
  ldt : LdtDocument,
  config~ : AuditConfig = AuditConfig::default(),
) -> Result[IesAuditCertificate, PhotometryError] {
  match ldt_to_ies(ldt) {
    Err(e) => Err(e)
    Ok(ies) => {
      let base = audit_ies(ies, config~)
      let digest = sha256_string_hex(serialize_ldt(ldt))
      let lor_drift = abs_double(base.lor_pct - ldt.lorl)
      let dff_drift = abs_double(base.dff_pct - ldt.dff)
      let max_drift = if lor_drift > dff_drift { lor_drift } else { dff_drift }
      let hdr_ok = max_drift <= config.max_ldt_header_drift_pct
      let checks = base.checks.copy()
      checks.push({
        name: "ldt_header_flux_consistency",
        passed: hdr_ok,
        measured: "LOR_drift=" +
        format_fixed(lor_drift, 3) +
        "%, DFF_drift=" +
        format_fixed(dff_drift, 3) +
        "%",
        threshold: "<= " +
        format_fixed(config.max_ldt_header_drift_pct, 2) +
        "%",
        detail: if hdr_ok {
          "EULUMDAT declared LORL and DFF agree with spherical candela integration"
        } else {
          "EULUMDAT header LORL/DFF disagrees with integrated candela distribution"
        },
      })
      let mut passed = 0
      for c in checks {
        if c.passed {
          passed = passed + 1
        }
      }
      let total = checks.length()
      Ok({
        certified: passed == total,
        format: "EULUMDAT",
        luminaire_name: if ldt.luminaire_name.length() > 0 {
          ldt.luminaire_name
        } else {
          "Unnamed EULUMDAT Luminaire"
        },
        canonical_sha256_hex: digest,
        passed_checks: passed,
        total_checks: total,
        total_lumens: base.total_lumens,
        lor_pct: base.lor_pct,
        dff_pct: base.dff_pct,
        efficacy_lm_per_w: base.efficacy_lm_per_w,
        peak_candela: base.peak_candela,
        bug_rating: base.bug_rating,
        checks,
      })
    }
  }
}

///|
/// Compare two photometric `IesDocument`s across a common spherical sampling grid,
/// reporting candela max/RMS diffs, luminous flux drift, beam angle diffs, and BUG rating changes.
pub fn diff_photometry(
  a : IesDocument,
  b : IesDocument,
  max_candela_rel_tol~ : Double = 0.01,
  max_flux_rel_tol~ : Double = 0.01,
) -> PhotometryDiffReport {
  let ma = analyze_ies(a)
  let mb = analyze_ies(b)
  let peak_ref = {
    let m = if ma.peak_candela > mb.peak_candela {
      ma.peak_candela
    } else {
      mb.peak_candela
    }
    if m > 1.0 {
      m
    } else {
      1.0
    }
  }

  // Dense uniform comparison grid (5-degree vertical x 15-degree horizontal)
  let mut max_abs = 0.0
  let mut max_rel = 0.0
  let mut sum_sq = 0.0
  let mut count = 0
  for vi in 0..<=36 {
    let v_deg = (vi * 5).to_double()
    for hi in 0..<24 {
      let h_deg = (hi * 15).to_double()
      let ia = sample_candela(a, v_deg, h_deg)
      let ib = sample_candela(b, v_deg, h_deg)
      let d = abs_double(ia - ib)
      if d > max_abs {
        max_abs = d
      }
      let r = d / peak_ref
      if r > max_rel {
        max_rel = r
      }
      sum_sq = sum_sq + d * d
      count = count + 1
    }
  }
  let rms = if count > 0 { (sum_sq / count.to_double()).sqrt() } else { 0.0 }
  let flux_abs = abs_double(ma.total_lumens - mb.total_lumens)
  let flux_denom = {
    let m = if ma.total_lumens > mb.total_lumens {
      ma.total_lumens
    } else {
      mb.total_lumens
    }
    if m > 1.0 {
      m
    } else {
      1.0
    }
  }
  let flux_rel = flux_abs / flux_denom
  let down_diff = mb.downward_lumens - ma.downward_lumens
  let up_diff = mb.upward_lumens - ma.upward_lumens
  let beam_c0_diff = mb.beam_angle_c0_deg - ma.beam_angle_c0_deg
  let beam_c90_diff = mb.beam_angle_c90_deg - ma.beam_angle_c90_deg
  let bug_changed = ma.bug_rating.rating_string != mb.bug_rating.rating_string
  let within = max_rel <= max_candela_rel_tol && flux_rel <= max_flux_rel_tol
  {
    within_tolerance: within,
    sample_points: count,
    candela_max_abs_diff: max_abs,
    candela_max_rel_diff: max_rel,
    candela_rms_diff: rms,
    flux_a_lumens: ma.total_lumens,
    flux_b_lumens: mb.total_lumens,
    flux_abs_diff: flux_abs,
    flux_rel_diff: flux_rel,
    downward_flux_diff: down_diff,
    upward_flux_diff: up_diff,
    beam_angle_c0_diff_deg: beam_c0_diff,
    beam_angle_c90_diff_deg: beam_c90_diff,
    bug_rating_a: ma.bug_rating.rating_string,
    bug_rating_b: mb.bug_rating.rating_string,
    bug_changed,
    max_candela_rel_tol,
    max_flux_rel_tol,
  }
}
