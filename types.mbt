///|
/// Exact international foot-to-meter conversion factor (`1 ft = 0.3048 m`).
pub const FT_TO_METERS : Double = 0.3048

///|
/// Degrees-to-radians conversion factor (`pi / 180`).
pub const DEG_TO_RAD : Double = 0.017453292519943295

///|
/// Radians-to-degrees conversion factor (`180 / pi`).
pub const RAD_TO_DEG : Double = 57.29577951308232

///|
/// Mathematical constant `pi`.
pub const PI : Double = @math.PI

///|
/// Normative ANSI/IESNA LM-63 file format revision header.
#derive(Debug, Eq, ToJson)
pub(all) enum IesVersion {
  /// `IESNA91` (LM-63-1991)
  Lm63_1991
  /// `IESNA:LM-63-1995`
  Lm63_1995
  /// `IESNA:LM-63-2002`
  Lm63_2002
  /// `ANSI/IES LM-63-2019`
  Lm63_2019
}

///|
/// Return the canonical LM-63 version header line string.
pub fn IesVersion::header_string(self : IesVersion) -> String {
  match self {
    Lm63_1991 => "IESNA91"
    Lm63_1995 => "IESNA:LM-63-1995"
    Lm63_2002 => "IESNA:LM-63-2002"
    Lm63_2019 => "ANSI/IES LM-63-2019"
  }
}

///|
/// Normative IESNA goniophotometric coordinate system type.
#derive(Debug, Eq, ToJson)
pub(all) enum PhotometricType {
  /// Type C (`1`): standard architectural, indoor, and roadway goniophotometry.
  TypeC
  /// Type B (`2`): floodlights with vertical polar axis along the aiming plane.
  TypeB
  /// Type A (`3`): automotive and aviation directional lamps.
  TypeA
}

///|
/// Return the numeric LM-63 code (`1`, `2`, or `3`) for a photometric type.
pub fn PhotometricType::code(self : PhotometricType) -> Int32 {
  match self {
    TypeC => 1
    TypeB => 2
    TypeA => 3
  }
}

///|
/// Luminous opening dimension units in ANSI/IESNA LM-63 (`1=feet`, `2=meters`).
#derive(Debug, Eq, ToJson)
pub(all) enum UnitsType {
  /// Feet (`1`), normalized to SI meters using `0.3048 m/ft`.
  Feet
  /// Meters (`2`), already in SI meters.
  Meters
}

///|
/// Return the numeric LM-63 units code (`1` for feet, `2` for meters).
pub fn UnitsType::code(self : UnitsType) -> Int32 {
  match self {
    Feet => 1
    Meters => 2
  }
}

///|
/// Return the exact scale factor to convert raw luminous opening dimensions to SI meters.
pub fn UnitsType::to_meters_factor(self : UnitsType) -> Double {
  match self {
    Feet => FT_TO_METERS
    Meters => 1.0
  }
}

///|
/// Horizontal symmetry classification inferred strictly from the LM-63 horizontal angle range.
#derive(Debug, Eq, ToJson)
pub(all) enum HorizontalSymmetry {
  /// Type C `0°` single plane: full 360° rotational (axial) symmetry.
  AxialSymmetric
  /// Type C `0°..90°`: symmetric across each 90° quadrant.
  QuadrantSymmetric
  /// Type C `0°..180°`: bilateral symmetry about the C0–C180 plane.
  Bilateral0To180
  /// Type C `90°..270°`: bilateral symmetry about the C90–C270 plane.
  Bilateral90To270
  /// Type C `0°..360°`: full asymmetric distribution around all C-planes.
  FullAsymmetric
  /// Type B/A `0°..90°`: lateral half-symmetry (`I(-h) = I(h)`).
  LateralHalfSymmetric
  /// Type B/A `-90°..90°`: full lateral angular table.
  LateralFull
}

///|
/// Keyword-value metadata record from the header section of an LM-63 `.ies` file.
#derive(Debug, Eq, ToJson)
pub(all) struct IesKeyword {
  keyword : String
  value : String
}

///|
/// Embedded `TILT=INCLUDE` lamp-tilt multiplier table per ANSI/IESNA LM-63.
#derive(Debug, Eq, ToJson)
pub(all) struct TiltInclude {
  /// Lamp-to-luminaire geometry (`1`=vertical, `2`=horizontal-0°, `3`=horizontal-90°).
  lamp_to_luminaire_geometry : Int32
  /// Tilt angles in degrees (strictly increasing in `[0.0, 180.0]`).
  angles : Array[Double]
  /// Corresponding non-negative candela multiplying factors.
  multiplying_factors : Array[Double]
}

///|
/// Normative LM-63 `TILT=` directive payload.
#derive(Debug, Eq, ToJson)
pub(all) enum TiltData {
  /// `TILT=NONE`: lamp output does not vary with luminaire tilt.
  None
  /// `TILT=INCLUDE`: inline lamp-tilt geometry, angles, and multiplying factors.
  Include(TiltInclude)
}

///|
/// Complete lossless representation of an ANSI/IESNA LM-63 (`.ies`) photometric file.
#derive(Debug, Eq, ToJson)
pub(all) struct IesDocument {
  version : IesVersion
  keywords : Array[IesKeyword]
  tilt : TiltData
  num_lamps : Int32
  /// Rated lumens per lamp (`> 0.0`), or `-1.0` for absolute photometry (LM-63-2002/2019).
  lumens_per_lamp : Double
  candela_multiplier : Double
  photometric_type : PhotometricType
  units_type : UnitsType
  /// Raw luminous opening width in file units (negative encodes circular/elliptical opening).
  width_raw : Double
  /// Raw luminous opening length in file units.
  length_raw : Double
  /// Raw luminous opening height in file units.
  height_raw : Double
  /// Luminous opening width normalized to SI meters.
  width_m : Double
  /// Luminous opening length normalized to SI meters.
  length_m : Double
  /// Luminous opening height normalized to SI meters.
  height_m : Double
  ballast_factor : Double
  /// Ballast-lamp photometric factor (LM-63-1995) or future-use factor (LM-63-2002/2019).
  ballast_lamp_factor : Double
  input_watts : Double
  symmetry : HorizontalSymmetry
  vertical_angles : Array[Double]
  horizontal_angles : Array[Double]
  /// Raw unscaled candela matrix indexed as `[h_idx][v_idx]`.
  candela_raw : Array[Array[Double]]
}

///|
/// EULUMDAT (`ISYM = 0..4`) symmetry indicator.
#derive(Debug, Eq, ToJson)
pub(all) enum LdtSymmetry {
  /// `ISYM = 0`: no symmetry (`Mc` C-planes stored).
  NoSymmetry
  /// `ISYM = 1`: symmetry about vertical axis (`1` C-plane stored).
  VerticalAxis
  /// `ISYM = 2`: symmetry to C0–C180 plane (`Mc/2 + 1` planes from `0°..180°`).
  PlaneC0C180
  /// `ISYM = 3`: symmetry to C90–C270 plane (`Mc/2 + 1` planes from `90°..270°`).
  PlaneC90C270
  /// `ISYM = 4`: symmetry to C0–C180 and C90–C270 planes (`Mc/4 + 1` planes from `0°..90°`).
  QuadrantC0C90
}

///|
/// Return the numeric EULUMDAT `ISYM` code (`0..4`).
pub fn LdtSymmetry::code(self : LdtSymmetry) -> Int32 {
  match self {
    NoSymmetry => 0
    VerticalAxis => 1
    PlaneC0C180 => 2
    PlaneC90C270 => 3
    QuadrantC0C90 => 4
  }
}

///|
/// Single standard lamp set block (`26a..26f`) inside an EULUMDAT (`.ldt`) file.
#derive(Debug, Eq, ToJson)
pub(all) struct LdtLampSet {
  /// Number of lamps (negative values denote absolute photometry per DIALux/EULUMDAT convention).
  num_lamps : Int32
  lamp_type : String
  /// Total luminous flux of this lamp set in lumens (`> 0.0`).
  total_luminous_flux : Double
  color_appearance : String
  color_rendering : String
  wattage_including_ballast : Double
}

///|
/// Complete lossless representation of a European EULUMDAT (`.ldt`) photometric file.
#derive(Debug, Eq, ToJson)
pub(all) struct LdtDocument {
  company_id : String
  /// Type indicator (`1`=point axial, `2`=linear, `3`=point other symmetry).
  ityp : Int32
  isym : LdtSymmetry
  /// Total number of C-planes over `0°..360°`.
  mc : Int32
  /// Angular spacing between C-planes in degrees (`0.0` if non-equidistant).
  dc : Double
  /// Number of gamma angles per C-plane.
  ng : Int32
  /// Angular spacing between gamma angles in degrees (`0.0` if non-equidistant).
  dg : Double
  measurement_report : String
  luminaire_name : String
  luminaire_number : String
  filename : String
  date_user : String
  length_mm : Double
  width_mm : Double
  height_mm : Double
  luminous_length_mm : Double
  luminous_width_mm : Double
  height_c0_mm : Double
  height_c90_mm : Double
  height_c180_mm : Double
  height_c270_mm : Double
  /// Declared Downward Flux Fraction in percent (`0..100`).
  dff : Double
  /// Declared Light Output Ratio Luminaire in percent (`> 0`).
  lorl : Double
  /// Conversion Factor for Luminous Intensities (`> 0`).
  cff : Double
  tilt_deg : Double
  lamp_sets : Array[LdtLampSet]
  /// 10 CIE direct ratios for room indices `k = 0.6..5.0`.
  direct_ratios : Array[Double]
  /// All `mc` C-plane angles in `[0°, 360°)`.
  c_angles : Array[Double]
  /// `ng` gamma angles in `[0°, 180°]`.
  gamma_angles : Array[Double]
  /// Stored luminous intensity planes (`cd / klm`) indexed as `[stored_plane_idx][gamma_idx]`.
  intensities_cd_per_klm : Array[Array[Double]]
}

///|
/// Structured fail-closed diagnostic errors with 1-based source line numbers.
#derive(Debug, Eq, ToJson)
pub(all) enum PhotometryError {
  /// Empty input text.
  EmptyInput
  /// Invalid UTF-8 or UTF-16 byte encoding / unpaired surrogate (`detail`).
  InvalidEncoding(String)
  /// Unrecognized or malformed format header at `(line, detail)`.
  InvalidHeader(Int32, String)
  /// Malformed keyword metadata line before `TILT=` at `(line, detail)`.
  InvalidKeywordLine(Int32, String)
  /// Missing mandatory `TILT=` directive at `(line)`.
  MissingTiltDirective(Int32)
  /// Unsupported external `TILT=<filename>` reference at `(line, filename)`.
  UnsupportedExternalTilt(Int32, String)
  /// Malformed `TILT=INCLUDE` block at `(line, detail)`.
  InvalidTilt(Int32, String)
  /// Numeric token failed strict parsing at `(line, field, token)`.
  InvalidNumber(Int32, String, String)
  /// Semantic parameter violated standard constraints at `(line, field, detail)`.
  InvalidParameter(Int32, String, String)
  /// Unrecognized photometric type code (must be `1`, `2`, or `3`) at `(line, code)`.
  InvalidPhotometricType(Int32, Int32)
  /// Unrecognized units type code (must be `1` or `2`) at `(line, code)`.
  InvalidUnitsType(Int32, Int32)
  /// Angle array was non-monotonic or outside normative bounds at `(line, axis, detail)`.
  InvalidAngles(Int32, String, String)
  /// Horizontal angle table did not match any normative LM-63 symmetry convention at `(line, detail)`.
  InvalidHorizontalSymmetry(Int32, String)
  /// Negative or non-finite candela entry at `(line, h_idx, v_idx, value)`.
  NegativeCandela(Int32, Int32, Int32, Double)
  /// Input ended before required tokens/lines were read at `(line, expected, actual)`.
  TruncatedData(Int32, Int32, Int32)
  /// Unexpected trailing non-whitespace tokens after photometric table at `(line, token)`.
  UnexpectedTrailingData(Int32, String)
  /// Requested format conversion is not normatively representable (e.g. Type B/A to EULUMDAT).
  UnsupportedConversion(String)
  /// Invalid API calculation argument (e.g. grid dimensions, empty luminaire array).
  InvalidGridSpec(String)
}

///|
/// Integrated luminous flux inside a vertical angular zone `[gamma_low_deg, gamma_high_deg]`.
#derive(Debug, Eq, ToJson)
pub(all) struct ZonalFlux {
  gamma_low_deg : Double
  gamma_high_deg : Double
  lumens : Double
  pct_of_total : Double
}

///|
/// CIE Publication 40 / EN 13032-2 cumulative flux code (`N1 N2 N3 N4 N5`).
#derive(Debug, Eq, ToJson)
pub(all) struct CieFluxCode {
  n1 : Double
  n2 : Double
  n3 : Double
  n4 : Double
  n5 : Double
  code_string : String
}

///|
/// IES TM-15-11 / TM-15-20 Luminaire Classification System (BUG — Backlight, Uplight, Glare).
#derive(Debug, Eq, ToJson)
pub(all) struct BugRating {
  /// Forward Light Low (`0°–30°`, `C ∈ [0°, 180°]`) in lumens.
  fl_lumens : Double
  /// Forward Light Mid (`30°–60°`, `C ∈ [0°, 180°]`) in lumens.
  fm_lumens : Double
  /// Forward Light High (`60°–80°`, `C ∈ [0°, 180°]`) in lumens.
  fh_lumens : Double
  /// Forward Light Very High (`80°–90°`, `C ∈ [0°, 180°]`) in lumens.
  fvh_lumens : Double
  /// Back Light Low (`0°–30°`, `C ∈ [180°, 360°]`) in lumens.
  bl_lumens : Double
  /// Back Light Mid (`30°–60°`, `C ∈ [180°, 360°]`) in lumens.
  bm_lumens : Double
  /// Back Light High (`60°–80°`, `C ∈ [180°, 360°]`) in lumens.
  bh_lumens : Double
  /// Back Light Very High (`80°–90°`, `C ∈ [180°, 360°]`) in lumens.
  bvh_lumens : Double
  /// Uplight Low (`90°–100°`, `C ∈ [0°, 360°]`) in lumens.
  ul_lumens : Double
  /// Uplight High (`100°–180°`, `C ∈ [0°, 360°]`) in lumens.
  uh_lumens : Double
  /// Sum of all 10 TM-15 sub-zones in lumens (must conserve total flux).
  total_bug_lumens : Double
  b_rating : Int32
  u_rating : Int32
  g_rating : Int32
  rating_string : String
}

///|
/// Comprehensive photometric analysis metrics derived from spherical integration.
#derive(Debug, Eq, ToJson)
pub(all) struct PhotometryMetrics {
  total_lumens : Double
  downward_lumens : Double
  upward_lumens : Double
  nominal_lamp_lumens : Double
  is_absolute_photometry : Bool
  /// Downward Flux Fraction (`%` of total luminaire lumens).
  dff_pct : Double
  /// Upward Flux Fraction (`%` of total luminaire lumens).
  uff_pct : Double
  /// Downward Light Output Ratio (`%` of nominal lamp lumens).
  dlor_pct : Double
  /// Upward Light Output Ratio (`%` of nominal lamp lumens).
  ulor_pct : Double
  /// Total Light Output Ratio (`%` of nominal lamp lumens).
  lor_pct : Double
  input_watts : Double
  efficacy_lm_per_w : Double
  peak_candela : Double
  peak_vertical_deg : Double
  peak_horizontal_deg : Double
  nadir_candela : Double
  /// Full included Beam Angle (50% peak intensity) in the C0–C180 plane (degrees).
  beam_angle_c0_deg : Double
  /// Full included Beam Angle (50% peak intensity) in the C90–C270 plane (degrees).
  beam_angle_c90_deg : Double
  /// Full included Field Angle (10% peak intensity) in the C0–C180 plane (degrees).
  field_angle_c0_deg : Double
  /// Full included Field Angle (10% peak intensity) in the C90–C270 plane (degrees).
  field_angle_c90_deg : Double
  /// IESNA Spacing Criterion (`S/H` for 50% nadir horizontal illuminance) along C0–C180.
  spacing_criterion_c0 : Double
  /// IESNA Spacing Criterion along C90–C270.
  spacing_criterion_c90 : Double
  cie_flux_code : CieFluxCode
  bug_rating : BugRating
  zonal_10deg : Array[ZonalFlux]
}

///|
/// Positioned and oriented luminaire instance for 2D working-plane illuminance modeling.
#derive(Debug, Eq, ToJson)
pub(all) struct LuminairePlacement {
  label : String
  doc : IesDocument
  x_m : Double
  y_m : Double
  z_m : Double
  /// Rotation around the vertical Z-axis in degrees (positive CCW from +X).
  yaw_deg : Double
  /// Light Loss / Maintenance Factor (`> 0.0`, typically `0.7..1.0`).
  maintenance_factor : Double
}

///|
/// Rectangular 2D horizontal working-plane calculation grid specification (SI meters).
#derive(Debug, Eq, ToJson)
pub(all) struct IlluminanceGridSpec {
  x_min_m : Double
  x_max_m : Double
  y_min_m : Double
  y_max_m : Double
  z_plane_m : Double
  nx : Int32
  ny : Int32
}

///|
/// Computed horizontal illuminance (`lux = lm/m²`) grid and uniformity metrics.
#derive(Debug, Eq, ToJson)
pub(all) struct IlluminanceGridResult {
  spec : IlluminanceGridSpec
  luminaire_count : Int32
  luminaire_positions : Array[(Double, Double, Double, String)]
  xs_m : Array[Double]
  ys_m : Array[Double]
  /// Illuminance matrix `[iy][ix]` in lux.
  lux_grid : Array[Array[Double]]
  min_lux : Double
  avg_lux : Double
  max_lux : Double
  /// Overall uniformity `U0 = E_min / E_avg`.
  uniformity_u0 : Double
  /// Diversity uniformity `Ud = E_min / E_max`.
  uniformity_ud : Double
}

///|
/// Individual pass/fail check record inside an `IesAuditCertificate`.
#derive(Debug, Eq, ToJson)
pub(all) struct AuditCheck {
  name : String
  passed : Bool
  measured : String
  threshold : String
  detail : String
}

///|
/// Configurable tolerance thresholds for photometric integrity auditing.
#derive(Debug, Eq, ToJson)
pub(all) struct AuditConfig {
  /// Minimum acceptable Light Output Ratio (`%`) for relative photometry (default `1.0`).
  min_lor_pct : Double
  /// Maximum acceptable Light Output Ratio (`%`) for relative photometry (default `105.0`).
  max_lor_pct : Double
  /// Minimum acceptable luminaire efficacy in `lm/W` (default `0.0`).
  min_efficacy_lm_per_w : Double
  /// Maximum relative closure discrepancy between `C=0°` and `C=360°` (default `0.01`).
  max_closure_rel_err : Double
  /// Maximum absolute discrepancy (`%` points) between EULUMDAT declared and integrated LORL/DFF (default `2.0`).
  max_ldt_header_drift_pct : Double
}

///|
/// Construct default industrial photometric audit tolerances.
pub fn AuditConfig::default() -> AuditConfig {
  {
    min_lor_pct: 1.0,
    max_lor_pct: 105.0,
    min_efficacy_lm_per_w: 0.0,
    max_closure_rel_err: 0.01,
    max_ldt_header_drift_pct: 2.0,
  }
}

///|
/// Cryptographically bound independent photometric integrity & flux conservation certificate.
#derive(Debug, Eq, ToJson)
pub(all) struct IesAuditCertificate {
  certified : Bool
  format : String
  luminaire_name : String
  canonical_sha256_hex : String
  passed_checks : Int32
  total_checks : Int32
  total_lumens : Double
  lor_pct : Double
  dff_pct : Double
  efficacy_lm_per_w : Double
  peak_candela : Double
  bug_rating : String
  checks : Array[AuditCheck]
}

///|
/// Snapshot regression diff report comparing two photometric distributions.
#derive(Debug, Eq, ToJson)
pub(all) struct PhotometryDiffReport {
  within_tolerance : Bool
  sample_points : Int32
  candela_max_abs_diff : Double
  candela_max_rel_diff : Double
  candela_rms_diff : Double
  flux_a_lumens : Double
  flux_b_lumens : Double
  flux_abs_diff : Double
  flux_rel_diff : Double
  downward_flux_diff : Double
  upward_flux_diff : Double
  beam_angle_c0_diff_deg : Double
  beam_angle_c90_diff_deg : Double
  bug_rating_a : String
  bug_rating_b : String
  bug_changed : Bool
  max_candela_rel_tol : Double
  max_flux_rel_tol : Double
}

///|
/// Regular 2D spherical photometric lookup table (LUT) for WebGL/WebGPU/3D PBR renderers.
#derive(Debug, Eq, ToJson)
pub(all) struct SphericalLut {
  width : Int32
  height : Int32
  normalized : Bool
  peak_candela : Double
  total_lumens : Double
  vertical_min_deg : Double
  vertical_max_deg : Double
  horizontal_min_deg : Double
  horizontal_max_deg : Double
  /// Sample matrix `[iy][ix]` in normalized `[0, 1]` (if `normalized`) or candelas (`cd`).
  values : Array[Array[Double]]
}
