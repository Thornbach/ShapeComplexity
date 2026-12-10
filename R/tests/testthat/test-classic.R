# [D270 (2), D277] Classic descriptors of L' (circularity, shape index, FD) and leaf area; as the Rust tests
# `classic_descriptors_match_reference` and `classic_descriptors_on_synthetic_shapes`.

test_that("classic descriptors equal the Python reference on the public leaves", {
  fx <- fixtures()
  v <- read_table(file.path(fx, "leaves", "classic.csv"))
  bad <- character(0)
  tied_off <- 0L
  rel <- function(a, b) abs(a - b) / abs(b)
  for (i in seq_len(nrow(v))) {
    r <- lamina_descriptors(read_fx_mask(file.path(fx, "leaves", v$key[i], "lp.png")))
    want <- num(c(v$circularity[i], v$shape_index[i], v$FD[i]))
    if (rel(r[[1L]], want[1L]) > 1e-9) bad <- c(bad, paste(v$key[i], "circularity"))
    if (rel(r[[3L]], want[3L]) > 1e-9) bad <- c(bad, paste(v$key[i], "FD"))
    # where two chords tie for the longest, the shape index depends on the order of the hull vertices
    tol <- if (v$chord_tie[i] == "1") 1e-2 else 1e-9
    if (rel(r[[2L]], want[2L]) > tol) bad <- c(bad, paste(v$key[i], "shape index"))
    if (rel(r[[2L]], want[2L]) > 1e-9) tied_off <- tied_off + 1L
  }
  message(sprintf("classic descriptors: %d leaves; shape index outside 1e-9 (tied longest chord): %d", nrow(v), tied_off))
  expect_identical(bad, character(0))
})

# Leaf with radius r(theta) = s (1 + a cos(k theta)) on an n x n grid (centre in the middle).
polar_leaf <- function(n, s, k = 0, a = 0) {
  g <- seq_len(n) - (n + 1) / 2
  y <- matrix(g, n, n)
  x <- t(y)
  sqrt(x^2 + y^2) <= s * (1 + a * cos(k * atan2(y, x)))
}

ellipse_leaf <- function(n, b, aspect) {
  g <- seq_len(n) - (n + 1) / 2
  y <- matrix(g, n, n)
  x <- t(y)
  (x / (b * aspect))^2 + (y / b)^2 <= 1
}

test_that("classic descriptors behave as expected on synthetic shapes", {
  disk <- measure(polar_leaf(700, 300))
  expect_gt(disk$circularity, 0.85) # the pixel outline is a little longer than the circle
  expect_lte(disk$circularity, 1)
  expect_equal(disk$shape_index, 1, tolerance = 0.02)
  expect_equal(disk$FD, 1, tolerance = 0.05)
  # ellipses: shape index = aspect ratio, circularity falls as they get longer
  last <- Inf
  for (a in c(1.5, 2, 3)) {
    m <- measure(ellipse_leaf(round(700 * a), 300, a))
    expect_equal(m$shape_index, a, tolerance = 0.02)
    expect_lt(m$circularity, last)
    last <- m$circularity
  }
  # teeth: circularity falls and FD rises with tooth depth
  t <- lapply(c(0, 0.01, 0.02, 0.04), function(d) measure(polar_leaf(700, 300, 40, d)))
  ci <- vapply(t, `[[`, 0, "circularity")
  fd <- vapply(t, `[[`, 0, "FD")
  expect_true(all(diff(ci) < 0))
  expect_true(all(diff(fd) > 0))
  # leaf area = pixels of the leaf in the input image = sqrtA_native^2
  m <- polar_leaf(700, 300)
  expect_identical(disk$leaf_area_px, as.numeric(sum(m)))
})

test_that("the results table has the columns of the ShapeComplexity program", {
  f <- tempfile(fileext = ".png")
  png::writePNG(ifelse(polar_leaf(700, 300, 5, 0.2), 0, 1), f)
  r <- measure_files(f)
  expect_identical(names(r), c("file", "EA", "MC", "elongation", "petiole_len", "sqrtA_native", "leaf_area_px",
                               "circularity", "shape_index", "FD", "EA_flag", "MC_flag", "mask_source", "version"))
})
