///|
test "a file and a destination are required" {
  assert_true(arguments([]) is None)
  assert_true(arguments(["missing.pzfx"]) is None)
  assert_true(arguments(["a.pzfx", "--out"]) is None)
  assert_true(arguments(["a.pzfx", "--out", "--format", "csv"]) is None)
  assert_true(arguments(["a.pzfx", "--out", "a", "--out", "b"]) is None)
  assert_true(arguments(["a.pzfx", "--out", "a", "--format", "xml"]) is None)
}

///|
test "allow output formats with spaces in paths" {
  guard arguments(["a b.pzfx", "--format", "csv", "--out", "a b"]) is Some(args) else {
    fail("invalid arguments")
  }
  assert_eq(args.format, "csv")
  assert_eq(args.out, "a b")
  guard arguments(["x.pzfx", "--out", "d"]) is Some(defaults) else {
    fail("invalid arguments")
  }
  assert_eq(defaults.format, "both")
  assert_false(defaults.xy_only)
  guard arguments(["x.pzfx", "--xy-only", "--out", "d"]) is Some(xy) else {
    fail("XY flag")
  }
  assert_true(xy.xy_only)
  assert_true(
    arguments(["x.pzfx", "--out", "d", "--xy-only", "--xy-only"]) is None,
  )
}
