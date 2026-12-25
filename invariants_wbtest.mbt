///|
test "FIPS 180-4 SHA-256 standard test vectors" {
  assert_eq(
    sha256_string_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_string_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_string_hex(
      "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
}

///|
test "exact_linear_sin_integral matches analytical antiderivatives" {
  // Constant I = 1 on [0, pi] -> integral_0^pi sin(g) dg = 2.0
  let c_int = exact_linear_sin_integral(0.0, PI, 1.0, 1.0)
  assert_true((c_int - 2.0).abs() < 1.0e-14)
  // Linear I(g) = g on [0, pi/2] -> integral_0^{pi/2} g sin(g) dg = [sin(g) - g cos(g)]_0^{pi/2} = 1.0
  let lin_int = exact_linear_sin_integral(0.0, 0.5 * PI, 0.0, 0.5 * PI)
  assert_true((lin_int - 1.0).abs() < 1.0e-14)
}

///|
test "exact_linear_cos_integral matches analytical antiderivatives" {
  // Constant I = 1 on [-pi/2, pi/2] -> integral cos(a) da = 2.0
  let c_int = exact_linear_cos_integral(-0.5 * PI, 0.5 * PI, 1.0, 1.0)
  assert_true((c_int - 2.0).abs() < 1.0e-14)
}

///|
test "horizontal angle folding boundary invariants across all symmetries" {
  // Quadrant: 0, 90, 120->60, 210->30, 330->30, -30->30
  assert_true(
    (fold_horizontal_angle(QuadrantSymmetric, 120.0) - 60.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(QuadrantSymmetric, 210.0) - 30.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(QuadrantSymmetric, 330.0) - 30.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(QuadrantSymmetric, -30.0) - 30.0).abs() < 1.0e-12,
  )

  // Bilateral0To180: 270 -> 90, 350 -> 10
  assert_true(
    (fold_horizontal_angle(Bilateral0To180, 270.0) - 90.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(Bilateral0To180, 350.0) - 10.0).abs() < 1.0e-12,
  )

  // Bilateral90To270: 0 -> 180, 30 -> 150, 90 -> 90, 270 -> 270, 300 -> 240, 360 -> 180
  assert_true(
    (fold_horizontal_angle(Bilateral90To270, 0.0) - 180.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(Bilateral90To270, 30.0) - 150.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(Bilateral90To270, 300.0) - 240.0).abs() < 1.0e-12,
  )
  assert_true(
    (fold_horizontal_angle(Bilateral90To270, 360.0) - 180.0).abs() < 1.0e-12,
  )
}

///|
test "format_fixed deterministic rounding across positive, negative, and zero" {
  assert_eq(format_fixed(0.0, 2), "0.00")
  assert_eq(format_fixed(1256.637, 2), "1256.64")
  assert_eq(format_fixed(-0.001, 2), "0.00")
  assert_eq(format_fixed(-12.345, 2), "-12.35")
  assert_eq(format_fixed(44.49, 0), "44")
}
