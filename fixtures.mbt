///|
/// Round a synthetic fixture value to 6 decimal places for cross-backend bit-identical serialization.
fn round6(x : Double) -> Double {
  @math.round(x * 1000000.0) / 1000000.0
}

///|
/// List all built-in original photometric fixture names supported by `generate_fixture_ies`.
pub fn available_fixtures() -> Array[String] {
  [
    "isotropic_reference", "lambertian_downlight", "roadway_asymmetric", "pendant_tilt_include",
    "downlight_feet", "downlight_meters", "floodlight_type_b",
  ]
}

///|
/// Build an analytical isotropic point source (`I(gamma, C) = 100.0 cd`, exact flux `4*pi*100 lm`).
pub fn fixture_isotropic_reference() -> IesDocument {
  let v_angles : Array[Double] = Array::makei(19, fn(i) { (i * 10).to_double() })
  let plane : Array[Double] = Array::make(19, 100.0)
  let exact_lumens = 4.0 * PI * 100.0
  {
    version: Lm63_2002,
    keywords: [
      { keyword: "TEST", value: "MOONIES-REF-ISO-001", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-25", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "REF-ISO-100CD", },
      {
        keyword: "LUMINAIRE",
        value: "Analytical Isotropic Reference Point Source (100 cd)",
      },
      { keyword: "LAMP", value: "Ideal 4*pi*100 lm Reference Emitter", },
    ],
    tilt: TiltData::None,
    num_lamps: 1,
    lumens_per_lamp: exact_lumens,
    candela_multiplier: 1.0,
    photometric_type: TypeC,
    units_type: Meters,
    width_raw: 0.0,
    length_raw: 0.0,
    height_raw: 0.0,
    width_m: 0.0,
    length_m: 0.0,
    height_m: 0.0,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: 10.0,
    symmetry: AxialSymmetric,
    vertical_angles: v_angles,
    horizontal_angles: [0.0],
    candela_raw: [plane],
  }
}

///|
/// Build an analytical Lambertian cosine downlight (`I(gamma) = 1000 * cos(gamma) cd` on `[0°, 90°]`,
/// exact analytical flux `pi * 1000 lm`, textbook CIE Flux Code `44 75 94 100 100`, SC ~ `1.287`).
pub fn fixture_lambertian_downlight() -> IesDocument {
  let v_angles : Array[Double] = Array::makei(91, fn(i) { i.to_double() })
  let plane : Array[Double] = Array::makei(91, fn(i) {
    if i == 90 {
      0.0
    } else {
      round6(1000.0 * @math.cos(i.to_double() * DEG_TO_RAD))
    }
  })
  {
    version: Lm63_2019,
    keywords: [
      { keyword: "TEST", value: "MOONIES-REF-LAMB-002", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-25", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "REF-LAMB-1000CD", },
      {
        keyword: "LUMINAIRE",
        value: "Analytical Lambertian Cosine Downlight (1000 cd nadir)",
      },
      { keyword: "LAMP", value: "Ideal pi*1000 lm Lambertian Emitter", },
    ],
    tilt: TiltData::None,
    num_lamps: 1,
    lumens_per_lamp: PI * 1000.0,
    candela_multiplier: 1.0,
    photometric_type: TypeC,
    units_type: Meters,
    width_raw: -0.2,
    length_raw: -0.2,
    height_raw: 0.0,
    width_m: -0.2,
    length_m: -0.2,
    height_m: 0.0,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: 25.0,
    symmetry: AxialSymmetric,
    vertical_angles: v_angles,
    horizontal_angles: [0.0],
    candela_raw: [plane],
  }
}

///|
/// Build an asymmetric Type III street-side LED roadway luminaire (0–360° full horizontal table,
/// absolute photometry `lumens_per_lamp = -1`, realistic TM-15 BUG distribution).
pub fn fixture_roadway_asymmetric() -> IesDocument {
  let v_angles : Array[Double] = Array::makei(25, fn(i) {
    if i <= 18 {
      (i * 5).to_double()
    } else {
      (90 + (i - 18) * 15).to_double()
    }
  })
  let h_angles : Array[Double] = Array::makei(25, fn(j) { (j * 15).to_double() })
  let candela_raw : Array[Array[Double]] = Array::makei(25, fn(j) {
    let c_deg = if j == 24 { 0.0 } else { h_angles[j] }
    let c_rad = c_deg * DEG_TO_RAD
    // Strong street-side forward throw centered around C=90° (sin(C) > 0), restrained house-side
    let sin_c = @math.sin(c_rad)
    let cos_2c = @math.cos(2.0 * c_rad)
    let street_bias = if sin_c >= 0.0 {
      1.0 + 1.15 * sin_c + 0.30 * (1.0 - cos_2c)
    } else {
      0.42 + 0.20 * (1.0 + sin_c)
    }
    Array::makei(25, fn(i) {
      let g = v_angles[i]
      if g > 90.0 {
        // Minimal controlled uplight (0 cd above 90° for full-cutoff U0 compliance)
        0.0
      } else if g == 90.0 {
        0.0
      } else {
        // Peak lobe near 60° on street-side, smooth cosine cutoff toward 90°
        let g_rad = g * DEG_TO_RAD
        let base_down = 1600.0 * @math.cos(g_rad)
        let wing_delta = (g - 58.0) / 22.0
        let wing = 2400.0 * @math.exp(-wing_delta * wing_delta) * street_bias
        let cutoff = if g > 75.0 {
          let t = (90.0 - g) / 15.0
          t * t
        } else {
          1.0
        }
        round6((base_down * (0.65 + 0.35 * street_bias) + wing) * cutoff)
      }
    })
  })
  {
    version: Lm63_2019,
    keywords: [
      { keyword: "TEST", value: "MOONIES-ROAD-003", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-25", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "ROAD-T3-LED-95W", },
      {
        keyword: "LUMINAIRE",
        value: "Full-Cutoff Asymmetric LED Roadway Cobrahead 95W",
      },
      { keyword: "LAMP", value: "LED Array 4000K CRI70 (Absolute Photometry)", },
    ],
    tilt: TiltData::None,
    num_lamps: 1,
    lumens_per_lamp: -1.0,
    candela_multiplier: 1.0,
    photometric_type: TypeC,
    units_type: Meters,
    width_raw: 0.28,
    length_raw: 0.62,
    height_raw: 0.08,
    width_m: 0.28,
    length_m: 0.62,
    height_m: 0.08,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: 95.0,
    symmetry: FullAsymmetric,
    vertical_angles: v_angles,
    horizontal_angles: h_angles,
    candela_raw,
  }
}

///|
/// Build an architectural direct/indirect linear pendant luminaire with `TILT=INCLUDE`
/// (LM-63-1995, bilateral 0–180° symmetry, combined downward + upward flux).
pub fn fixture_pendant_tilt_include() -> IesDocument {
  let v_angles : Array[Double] = Array::makei(37, fn(i) { (i * 5).to_double() })
  let h_angles : Array[Double] = Array::makei(13, fn(j) { (j * 15).to_double() })
  let candela_raw : Array[Array[Double]] = Array::makei(13, fn(j) {
    let c_rad = h_angles[j] * DEG_TO_RAD
    let cross_factor = 1.0 + 0.18 * @math.sin(c_rad) * @math.sin(c_rad)
    Array::makei(37, fn(i) {
      let g = v_angles[i]
      let g_rad = g * DEG_TO_RAD
      if g < 90.0 {
        let cg = @math.cos(g_rad)
        round6(620.0 * cg * (0.85 + 0.15 * cg) * cross_factor)
      } else if g == 90.0 {
        12.0
      } else {
        // Batwing indirect ceiling wash peaking near 140°
        let up_cos = -@math.cos(g_rad)
        let wing = (g - 140.0) / 28.0
        round6(
          (260.0 * up_cos + 180.0 * @math.exp(-wing * wing)) * cross_factor,
        )
      }
    })
  })
  {
    version: Lm63_1995,
    keywords: [
      { keyword: "TEST", value: "MOONIES-PEND-004", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-25", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "PEND-DI-1200-TILT", },
      {
        keyword: "LUMINAIRE",
        value: "Architectural Direct/Indirect Linear Pendant (TILT=INCLUDE)",
      },
      { keyword: "LAMP", value: "Dual Linear High-Output 3500K", },
    ],
    tilt: TiltData::Include({
      lamp_to_luminaire_geometry: 1,
      angles: [0.0, 15.0, 30.0, 45.0, 90.0],
      multiplying_factors: [1.0, 0.985, 0.96, 0.92, 0.85],
    }),
    num_lamps: 2,
    lumens_per_lamp: 2400.0,
    candela_multiplier: 1.0,
    photometric_type: TypeC,
    units_type: Meters,
    width_raw: 0.12,
    length_raw: 1.2,
    height_raw: 0.06,
    width_m: 0.12,
    length_m: 1.2,
    height_m: 0.06,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: 42.0,
    symmetry: Bilateral0To180,
    vertical_angles: v_angles,
    horizontal_angles: h_angles,
    candela_raw,
  }
}

///|
/// Build a quadrant-symmetric 2x4 ft recessed troffer expressed in `UnitsType::Feet` (`1`),
/// paired with `fixture_downlight_meters` to verify `< 1e-12` physical unit invariance.
pub fn fixture_downlight_feet() -> IesDocument {
  let v_angles : Array[Double] = Array::makei(19, fn(i) { (i * 5).to_double() })
  let h_angles : Array[Double] = [0.0, 22.5, 45.0, 67.5, 90.0]
  let candela_raw : Array[Array[Double]] = Array::makei(5, fn(j) {
    let c_rad = h_angles[j] * DEG_TO_RAD
    let width_mod = 1.0 + 0.12 * @math.sin(c_rad) * @math.sin(c_rad)
    Array::makei(19, fn(i) {
      let g = v_angles[i]
      if g >= 90.0 {
        0.0
      } else {
        let cg = @math.cos(g * DEG_TO_RAD)
        round6(1450.0 * cg * (0.75 + 0.25 * cg * cg) * width_mod)
      }
    })
  })
  {
    version: Lm63_2002,
    keywords: [
      { keyword: "TEST", value: "MOONIES-UNIT-FT-005", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-25", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "TROF-2X4-QUAD", },
      {
        keyword: "LUMINAIRE",
        value: "Recessed 2x4 Architectural Troffer (Imperial Feet)",
      },
      { keyword: "LAMP", value: "LED Panel 4000K 4800 lm", },
    ],
    tilt: TiltData::None,
    num_lamps: 1,
    lumens_per_lamp: 4800.0,
    candela_multiplier: 1.0,
    photometric_type: TypeC,
    units_type: Feet,
    width_raw: 2.0,
    length_raw: 4.0,
    height_raw: 0.25,
    width_m: 2.0 * FT_TO_METERS,
    length_m: 4.0 * FT_TO_METERS,
    height_m: 0.25 * FT_TO_METERS,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: 36.0,
    symmetry: QuadrantSymmetric,
    vertical_angles: v_angles,
    horizontal_angles: h_angles,
    candela_raw,
  }
}

///|
/// Physically identical twin of `fixture_downlight_feet` expressed directly in `UnitsType::Meters` (`2`).
pub fn fixture_downlight_meters() -> IesDocument {
  let ft = fixture_downlight_feet()
  {
    ..ft,
    keywords: [
      { keyword: "TEST", value: "MOONIES-UNIT-M-006", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-25", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "TROF-2X4-QUAD", },
      {
        keyword: "LUMINAIRE",
        value: "Recessed 2x4 Architectural Troffer (SI Meters)",
      },
      { keyword: "LAMP", value: "LED Panel 4000K 4800 lm", },
    ],
    units_type: Meters,
    width_raw: 0.6096,
    length_raw: 1.2192,
    height_raw: 0.0762,
    width_m: 0.6096,
    length_m: 1.2192,
    height_m: 0.0762,
  }
}

///|
/// Build a clean-room native European EULUMDAT (`.ldt`) 600x600mm recessed LED office panel
/// (`ISYM=4`, `Mc=24`, `Dc=15`, `Ng=19`, `Dg=5`, consistent `LORL` & `DFF`).
pub fn fixture_office_panel_ldt() -> LdtDocument {
  let c_angles : Array[Double] = Array::makei(24, fn(j) { (j * 15).to_double() })
  let gamma_angles : Array[Double] = Array::makei(19, fn(i) {
    (i * 5).to_double()
  })
  // Build raw cd/klm quadrant table (7 planes: 0°, 15°, 30°, 45°, 60°, 75°, 90°)
  // Calibrated to exact 88.0% LORL and 100.0% DFF
  let base_planes : Array[Array[Double]] = Array::makei(7, fn(j) {
    let c_rad = c_angles[j] * DEG_TO_RAD
    let mod_c = 1.0 + 0.06 * @math.cos(2.0 * c_rad)
    Array::makei(19, fn(i) {
      let g = gamma_angles[i]
      if g >= 90.0 {
        0.0
      } else {
        let cg = @math.cos(g * DEG_TO_RAD)
        // Micro-prismatic UGR<19 cutoff profile
        let prism = if g > 65.0 {
          let t = (90.0 - g) / 25.0
          t * t
        } else {
          1.0
        }
        round6(320.0 * cg * (0.85 + 0.15 * cg) * prism * mod_c)
      }
    })
  })
  // Compute exact integrated LOR so declared LORL matches integrated candela table cleanly
  let raw_doc : LdtDocument = {
    company_id: "MoonBit Photometry Lab GmbH",
    ityp: 3,
    isym: QuadrantC0C90,
    mc: 24,
    dc: 15.0,
    ng: 19,
    dg: 5.0,
    measurement_report: "EUL-2026-PANEL600",
    luminaire_name: "UGR19 Recessed Office LED Panel 600x600",
    luminaire_number: "MP-PNL-600-36W",
    filename: "office_panel.ldt",
    date_user: "2026-12-25 / MoonBit QA",
    length_mm: 595.0,
    width_mm: 595.0,
    height_mm: 32.0,
    luminous_length_mm: 560.0,
    luminous_width_mm: 560.0,
    height_c0_mm: 0.0,
    height_c90_mm: 0.0,
    height_c180_mm: 0.0,
    height_c270_mm: 0.0,
    dff: 100.0,
    lorl: 88.0,
    cff: 1.0,
    tilt_deg: 0.0,
    lamp_sets: [
      {
        num_lamps: 1,
        lamp_type: "LED 4000K CRI80 Module",
        total_luminous_flux: 4200.0,
        color_appearance: "4000K",
        color_rendering: "80",
        wattage_including_ballast: 34.0,
      },
    ],
    direct_ratios: [0.42, 0.54, 0.63, 0.72, 0.78, 0.85, 0.89, 0.92, 0.96, 0.98],
    c_angles,
    gamma_angles,
    intensities_cd_per_klm: base_planes,
  }
  match analyze_ldt(raw_doc) {
    Ok(m) => { ..raw_doc, dff: round6(m.dff_pct), lorl: round6(m.lor_pct), }
    Err(_) => raw_doc
  }
}

///|
/// Build an architectural outdoor Type B floodlight luminaire (`PhotometricType::TypeB`,
/// lateral half-symmetry `H in [0°, 90°]`, full vertical `V in [-90°, 90°]`, absolute photometry `-1`).
pub fn fixture_floodlight_type_b() -> IesDocument {
  let v_angles : Array[Double] = Array::makei(19, fn(i) {
    (-90 + i * 10).to_double()
  })
  let h_angles : Array[Double] = Array::makei(10, fn(j) { (j * 10).to_double() })
  let candela_raw : Array[Array[Double]] = Array::makei(10, fn(j) {
    let h = h_angles[j]
    let h_term = h / 32.0
    let h_lobe = @math.exp(-h_term * h_term)
    Array::makei(19, fn(i) {
      let v = v_angles[i]
      if v <= -89.9 || v >= 89.9 || h >= 89.9 {
        0.0
      } else {
        let v_term = (v - 5.0) / 22.0
        let v_lobe = @math.exp(-v_term * v_term)
        let cos_v = @math.cos(v * DEG_TO_RAD)
        let cos_h = @math.cos(h * DEG_TO_RAD)
        round6(14500.0 * v_lobe * h_lobe * cos_v * cos_h)
      }
    })
  })
  {
    version: Lm63_2019,
    keywords: [
      { keyword: "TEST", value: "MOONIES-FLOOD-B-007", },
      { keyword: "TESTLAB", value: "MoonBit Photometry Reference Lab", },
      { keyword: "ISSUEDATE", value: "2026-12-28", },
      { keyword: "MANUFAC", value: "Romola-lang/ies", },
      { keyword: "LUMCAT", value: "FLD-TYPEB-100W-N6X5", },
      {
        keyword: "LUMINAIRE",
        value: "Outdoor Architectural LED Floodlight 100W (Type B)",
      },
      { keyword: "MORE", value: "Symmetric Lateral NEMA Flood Distribution", },
      { keyword: "LAMP", value: "LED Array 5000K CRI70 (Absolute Photometry)", },
    ],
    tilt: TiltData::None,
    num_lamps: 1,
    lumens_per_lamp: -1.0,
    candela_multiplier: 1.0,
    photometric_type: TypeB,
    units_type: Meters,
    width_raw: 0.34,
    length_raw: 0.28,
    height_raw: 0.09,
    width_m: 0.34,
    length_m: 0.28,
    height_m: 0.09,
    ballast_factor: 1.0,
    ballast_lamp_factor: 1.0,
    input_watts: 100.0,
    symmetry: LateralHalfSymmetric,
    vertical_angles: v_angles,
    horizontal_angles: h_angles,
    candela_raw,
  }
}

///|
/// Construct a built-in original `IesDocument` fixture by name.
pub fn generate_fixture_ies(
  name : String,
) -> Result[IesDocument, PhotometryError] {
  if name == "isotropic_reference" {
    Ok(fixture_isotropic_reference())
  } else if name == "lambertian_downlight" {
    Ok(fixture_lambertian_downlight())
  } else if name == "roadway_asymmetric" {
    Ok(fixture_roadway_asymmetric())
  } else if name == "pendant_tilt_include" {
    Ok(fixture_pendant_tilt_include())
  } else if name == "downlight_feet" {
    Ok(fixture_downlight_feet())
  } else if name == "downlight_meters" {
    Ok(fixture_downlight_meters())
  } else if name == "floodlight_type_b" {
    Ok(fixture_floodlight_type_b())
  } else {
    Err(
      InvalidParameter(
        0,
        "fixture",
        "Unknown built-in fixture '" +
        name +
        "' (available: isotropic_reference, lambertian_downlight, roadway_asymmetric, pendant_tilt_include, downlight_feet, downlight_meters, floodlight_type_b)",
      ),
    )
  }
}
