// src/v2/classic.rs - classic shape descriptors of the lamina: circularity, shape index, fractal dimension (FD)
//
// [D270 (2), D277] Port of `analysis/paperA/aggregates.py` (paper A, D268), version '_nopet': all three are measured
// on L', the petiole-free lamina in the normalised frame (holes filled), the same region EA and MC see. They are
// reported next to EA and MC for comparison with earlier studies; they are not part of EA or MC.
// Acceptance: |difference| <= 1e-9 (relative) against the Python values on every check mask.

use super::contour::{find_contours, Point};
use super::{np_sum, Grid, Mask};

/// Box sizes (px) of the box-counting FD: the reference's `np.unique(np.geomspace(2, 256, 8).astype(int))`.
/// Float rounding in `geomspace` gives 7 and 127 instead of 8 and 128; kept so the values equal the reference.
pub const FD_BOXES: [usize; 8] = [2, 4, 7, 16, 32, 64, 127, 256];

/// Outline of L' for the classic descriptors: first longest 0.5 contour of the *unsmoothed* mask padded by 2 px
/// (scikit-image `find_contours`; closed contours keep their repeated end point). Coordinates in the padded frame.
pub fn raw_outline(lp: &Mask) -> Vec<Point> {
    let p = 2;
    let mut a = Grid::new(lp.rows + 2 * p, lp.cols + 2 * p);
    for r in 0..lp.rows {
        for c in 0..lp.cols {
            if lp.get(r, c) {
                a.set(r + p, c + p, 1.0);
            }
        }
    }
    let mut best: Vec<Point> = Vec::new();
    for c in find_contours(&a, 0.5) {
        if c.len() > best.len() {
            best = c;
        }
    }
    best
}

/// Length of the closed polygon `c` (NumPy order: segment lengths with `hypot`, pairwise sum).
fn perimeter(c: &[Point]) -> f64 {
    let n = c.len();
    let seg: Vec<f64> = (0..n).map(|i| {
        let (a, b) = (c[i], c[(i + 1) % n]);
        (b[0] - a[0]).hypot(b[1] - a[1])
    }).collect();
    np_sum(&seg)
}

/// Circularity 4 pi A / P^2: A = pixels of L', P = length of its outline `c`. 1 for a disk, lower for any other shape.
pub fn circularity(lp: &Mask, c: &[Point]) -> f64 {
    let a = lp.data.iter().filter(|v| **v).count() as f64;
    let p = perimeter(c);
    4.0 * std::f64::consts::PI * a / (p * p)
}

fn cross(o: Point, a: Point, b: Point) -> f64 {
    (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
}

/// Vertices of the convex hull (monotone chain, collinear points dropped), counter-clockwise.
fn hull(c: &[Point]) -> Vec<Point> {
    let mut p: Vec<Point> = c.to_vec();
    p.sort_by(|a, b| a[0].total_cmp(&b[0]).then(a[1].total_cmp(&b[1])));
    p.dedup();
    if p.len() < 3 {
        return p;
    }
    let mut h: Vec<Point> = Vec::with_capacity(2 * p.len());
    for pass in 0..2 {
        let start = h.len();
        let it: Box<dyn Iterator<Item = &Point>> = if pass == 0 { Box::new(p.iter()) } else { Box::new(p.iter().rev()) };
        for &q in it {
            while h.len() >= start + 2 && cross(h[h.len() - 2], h[h.len() - 1], q) <= 0.0 {
                h.pop();
            }
            h.push(q);
        }
        h.pop();
    }
    h
}

/// Shape index: longest chord between outline points divided by the extent of the outline orthogonal to that chord
/// (1 for a disk, larger for elongated leaves).
pub fn shape_index(c: &[Point]) -> f64 {
    let h = hull(c);
    if h.len() < 2 {
        return f64::NAN;
    }
    let (mut best, mut bi, mut bj) = (-1.0, 0, 0);
    for i in 0..h.len() {
        for j in 0..h.len() {
            let (dr, dc) = (h[i][0] - h[j][0], h[i][1] - h[j][1]);
            let d = (dr * dr + dc * dc).sqrt();
            if d > best {
                (best, bi, bj) = (d, i, j);
            }
        }
    }
    let u = [(h[bj][0] - h[bi][0]) / best, (h[bj][1] - h[bi][1]) / best];
    let (mut lo, mut hi) = (f64::INFINITY, f64::NEG_INFINITY);
    for q in &h {
        let w = q[0] * -u[1] + q[1] * u[0];
        lo = lo.min(w);
        hi = hi.max(w);
    }
    best / (hi - lo)
}

/// Box-counting fractal dimension of the outline pixels of L' (L' minus its erosion by the 3 x 3 cross, outside the
/// frame = background): number of occupied boxes for each size in [`FD_BOXES`], boxes anchored at the frame's (0, 0);
/// FD = minus the least-squares slope of ln(count) on ln(size). Near 1 for a smooth outline, higher for a rough one.
pub fn fractal_dimension(lp: &Mask) -> f64 {
    let (rows, cols) = (lp.rows, lp.cols);
    let inside = |r: isize, c: isize| r >= 0 && c >= 0 && (r as usize) < rows && (c as usize) < cols && lp.get(r as usize, c as usize);
    let mut edge = vec![false; rows * cols];
    for r in 0..rows {
        for c in 0..cols {
            if lp.get(r, c) {
                let (ri, ci) = (r as isize, c as isize);
                let eroded = inside(ri - 1, ci) && inside(ri + 1, ci) && inside(ri, ci - 1) && inside(ri, ci + 1);
                edge[r * cols + c] = !eroded;
            }
        }
    }
    let (mut xs, mut ys) = (Vec::new(), Vec::new());
    for &s in &FD_BOXES {
        let (br, bc) = (rows.div_ceil(s), cols.div_ceil(s));
        let mut occ = vec![false; br * bc];
        for r in 0..rows {
            for c in 0..cols {
                if edge[r * cols + c] {
                    occ[(r / s) * bc + c / s] = true;
                }
            }
        }
        xs.push((s as f64).ln());
        ys.push((occ.iter().filter(|v| **v).count() as f64).ln());
    }
    let n = xs.len() as f64;
    let (mx, my) = (xs.iter().sum::<f64>() / n, ys.iter().sum::<f64>() / n);
    let sxy: f64 = xs.iter().zip(&ys).map(|(x, y)| (x - mx) * (y - my)).sum();
    let sxx: f64 = xs.iter().map(|x| (x - mx) * (x - mx)).sum();
    -sxy / sxx
}

/// Circularity, shape index and FD of L' (the petiole-free lamina, normalised frame).
pub fn lamina_descriptors(lp: &Mask) -> (f64, f64, f64) {
    let c = raw_outline(lp);
    (circularity(lp, &c), shape_index(&c), fractal_dimension(lp))
}
