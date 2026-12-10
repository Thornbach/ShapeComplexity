# classic.R - classic shape descriptors of the lamina: circularity, shape index, fractal dimension (FD)
#
# [D270 (2), D277] Port of `classic.rs` of the Rust program, which ports `analysis/paperA/aggregates.py` (paper A,
# D268), version '_nopet': all three are measured on L', the petiole-free lamina in the normalised frame (holes
# filled), the same region EA and MC see. They are reported next to EA and MC for comparison with earlier studies;
# they are not part of EA or MC. The hull and the sums follow the Rust code, so R and Rust agree bit for bit.
# Acceptance: |difference| <= 1e-9 (relative) against the Python values on every check mask.

# Box sizes (px) of the box-counting FD: the reference's `np.unique(np.geomspace(2, 256, 8).astype(int))`.
# Float rounding in `geomspace` gives 7 and 127 instead of 8 and 128; kept so the values equal the reference.
FD_BOXES <- c(2L, 4L, 7L, 16L, 32L, 64L, 127L, 256L)

# Sum in plain left-to-right order (as Rust's `Iterator::sum`); R's `sum()` accumulates in long double.
seq_sum <- function(x) {
  s <- 0
  for (v in x) s <- s + v
  s
}

# Outline of L' for the classic descriptors: first longest 0.5 contour of the *unsmoothed* mask padded by 2 px
# (scikit-image `find_contours`; closed contours keep their repeated end point). Coordinates in the padded frame.
raw_outline <- function(lp) {
  contours <- find_contours(pad_mask(lp, 2L) + 0, 0.5)
  if (length(contours) == 0L) return(matrix(numeric(0), 0L, 2L))
  contours[[which.max(vapply(contours, nrow, 0L))]] # first of equal ones
}

# Length of the closed polygon `c` (NumPy order: segment lengths with `hypot`, pairwise sum).
perimeter <- function(c) {
  n <- nrow(c)
  if (n == 0L) return(0)
  nxt <- c(seq_len(n)[-1L], 1L)
  np_sum(hypot(c[nxt, 1L] - c[, 1L], c[nxt, 2L] - c[, 2L]))
}

# Circularity 4 pi A / P^2: A = pixels of L', P = length of its outline `c`. 1 for a disk, lower for any other shape.
circularity <- function(lp, c) {
  p <- perimeter(c)
  4 * pi * sum(lp) / (p * p)
}

# Vertices of the convex hull (monotone chain, collinear points dropped), counter-clockwise; as `hull` in Rust.
convex_hull <- function(c) {
  p <- unique(c[order(c[, 1L], c[, 2L]), , drop = FALSE])
  n <- nrow(p)
  if (n < 3L) return(p)
  half <- function(idx) {
    h <- integer(length(idx))
    k <- 0L
    for (q in idx) {
      while (k >= 2L) {
        o <- p[h[k - 1L], ]
        a <- p[h[k], ]
        b <- p[q, ]
        if ((a[1L] - o[1L]) * (b[2L] - o[2L]) - (a[2L] - o[2L]) * (b[1L] - o[1L]) > 0) break
        k <- k - 1L
      }
      k <- k + 1L
      h[k] <- q
    }
    h[seq_len(k - 1L)] # last point starts the other half
  }
  p[c(half(seq_len(n)), half(rev(seq_len(n)))), , drop = FALSE]
}

# Shape index: longest chord between outline points divided by the extent of the outline orthogonal to that chord
# (1 for a disk, larger for elongated leaves). Where two chords tie for the longest, the first in hull order is used.
shape_index <- function(c) {
  h <- convex_hull(c)
  if (nrow(h) < 2L) return(NaN)
  dr <- outer(h[, 1L], h[, 1L], "-")
  dc <- outer(h[, 2L], h[, 2L], "-")
  d <- sqrt(dr * dr + dc * dc)
  k <- which.max(t(d)) - 1L # first maximum in row order (i outer, j inner), as the Rust loop
  i <- k %/% nrow(h) + 1L
  j <- k %% nrow(h) + 1L
  best <- d[i, j]
  u <- c((h[j, 1L] - h[i, 1L]) / best, (h[j, 2L] - h[i, 2L]) / best)
  w <- h[, 1L] * -u[2L] + h[, 2L] * u[1L]
  best / (max(w) - min(w))
}

# Box-counting fractal dimension of the outline pixels of L' (L' minus its erosion by the 3 x 3 cross, outside the
# frame = background): number of occupied boxes for each size in FD_BOXES, boxes anchored at the frame's (0, 0);
# FD = minus the least-squares slope of ln(count) on ln(size). Near 1 for a smooth outline, higher for a rough one.
fractal_dimension <- function(lp) {
  nr <- nrow(lp)
  nc <- ncol(lp)
  q <- pad_mask(lp, 1L)
  ri <- 2:(nr + 1L)
  ci <- 2:(nc + 1L)
  eroded <- q[ri - 1L, ci] & q[ri + 1L, ci] & q[ri, ci - 1L] & q[ri, ci + 1L]
  e <- which(lp & !eroded, arr.ind = TRUE) - 1L
  xs <- log(FD_BOXES)
  ys <- vapply(FD_BOXES, function(s) {
    log(length(unique(e[, 1L] %/% s * (nc %/% s + 1L) + e[, 2L] %/% s)))
  }, 0)
  mx <- seq_sum(xs) / length(xs)
  my <- seq_sum(ys) / length(ys)
  -seq_sum((xs - mx) * (ys - my)) / seq_sum((xs - mx) * (xs - mx))
}

# Circularity, shape index and FD of L' (the petiole-free lamina, normalised frame).
lamina_descriptors <- function(lp) {
  c <- raw_outline(lp)
  c(circularity = circularity(lp, c), shape_index = shape_index(c), FD = fractal_dimension(lp))
}
