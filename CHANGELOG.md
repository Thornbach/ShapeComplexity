# Changelog

## 2.1.0 (2026-12-10)

Adds four classic shape descriptors to every results row (Rust tool and R package). EA, MC and all other values are
unchanged from 2.0.0.

### Added
- Four classic shape descriptors in every results row, after `sqrtA_native` [D270 (2), D277]: `leaf_area_px`
  (pixels of the leaf in the input image), and, on the petiole-free normalised blade L' that EA and MC see,
  `circularity` (4πA / P²), `shape_index` (longest chord / width across it) and `FD` (box-counting fractal
  dimension). `src/v2/classic.rs`; `Measurement` gains `leaf_area_px`, `circularity`, `shape_index`, `fd`.
  Definitions copy the paper's reference script (`analysis/paperA/aggregates.py`): the outline is the 0.5 contour of
  the *unsmoothed* blade padded by 2 px; FD uses box sizes 2, 4, 7, 16, 32, 64, 127 and 256 px (the reference's
  `geomspace(2, 256, 8)` rounded down; 7 and 127, not 8 and 128), boxes anchored at the frame's corner.
- GUI: leaf area (px), circularity, shape index and FD in the results panel.
- R package: the same four values, in `measure()`, `measure_normalised()` and `measure_files()` (same columns as the
  Rust table); `R/R/classic.R`, a port of `classic.rs` (same hull and summation order, so R equals Rust). Test
  `test-classic.R` (fixtures, synthetic shapes, column order).
- Tests: `classic_descriptors_on_synthetic_shapes` (disk, ellipses, teeth, two image sizes);
  `classic_descriptors_match_reference` against `tests/fixtures/public/leaves/classic.csv` (221 masks, made by
  `analysis/v2/export_classic_fixture.py`; all within 1e-9).

### Changed
- Results table: four new columns; `area_mm2` (with `--px-per-mm`) now follows `leaf_area_px`. EA, MC and all
  other values are unchanged (fixture tests bit-identical).

### Notes
- Shape index: where two chords tie for the longest (symmetric shapes, float-level ties), the chord taken depends
  on the order of the hull vertices. On the paper's 2,646 masks, 2 differ from the reference (0.013 % and 0.096 %).
- Circularity uses the pixel outline, so it depends a little on image size (3.3 % between √A = 600 and 1,200 px
  on a synthetic lobed, toothed leaf; shape index and FD < 0.1 %).

## 2.0.0 (2026-10-27)

v2.0.0 replaces the v1 method. The numbers of v1.0.0 cannot be reproduced with this version; use v1.0.0
(Zenodo 10.5281/zenodo.22113805) for that.

### Added
- `src/v2/`: the v2 method, edge amount (EA) and macro-shape complexity (MC), plus blade elongation and petiole length.
  A port of the Python reference implementation used for the paper. Each step copies the exact library algorithm
  of the reference (Pillow 11.0.0 bilinear resize and polygon fill, SciPy 1.13.1 Gaussian filter and exact
  distance transform, scikit-image 0.24.0 marching squares, NumPy 1.26.4 interpolation and summation order).
  - `mask.rs`: connected components (raster-order labels), largest component, hole filling.
  - `resize.rs`: Pillow bilinear resize (antialiased support, 22-bit fixed-point weights, 8-bit intermediate).
  - `morph.rs`: exact Euclidean distance transform, opening by a disk, petiole detection (D29).
  - `contour.rs`: Gaussian smoothing, 0.5 contour, arc-length resampling.
  - `fill.rs`: Pillow polygon fill (single-precision scan lines).
  - `metrics.rs`: margin profile h(s), EA, whitening and elongation, elliptic Fourier error curve e(k), MC.
  - `mod.rs`: `measure`, `measure_traced`, `measure_normalised_traced`, resolution flags, input rules.
  - The trace of `measure_traced` also holds h(s) and e(k), for display. Computing them once for both the value
    and the trace does not change any value (all fixture tests still bit-identical).
- Input rule `MaskSource`: `alpha` (alpha > 127; images without alpha are refused) or `dark` (grey value < 128,
  transparent pixels never leaf; for binary masks with a dark leaf on a light background), or `auto` (D117, the
  default in CLI and GUI): per image, `alpha` if the image has a pixel with alpha ≤ 127, else `dark`. The rule
  applied is written to the column `mask_source`.
- `src/batch.rs`, shared by the CLI and the GUI: image listing (png, jpg, jpeg, tif, tiff, bmp), `measure_file`,
  the results table, the port check.
- CLI subcommands:
  - `measure <files or folders> [--mask-source auto|alpha|dark] [-o out.csv] [-r] [-j N]`: one row per image with
    columns file, EA, MC, elongation, petiole_len, sqrtA_native, EA_flag, MC_flag, mask_source, version (missing
    values `NA`).
  - `port-check <manifest> <out> <mask_dir>`: the check against the Python reference (replaces the temporary
    `port_check` binary).
- GUI on the same pipeline (`gui_api::analyze` → `v2::measure_traced`): normalised mask with removed petiole,
  outline and blade line; values and flags; plots of h(s) (click to show the point on the leaf) and ln(e(k)/τ);
  export of one CSV with the CLI columns.
- GUI panels after Fig. 1 of the paper and a mask check (D114 A, B; no value changes; fixture tests still bit
  identical):
  - Library: the trace also holds the whitened blade line (`white`) and a `Placement` (crop box, scaled size,
    scale factor, leaf pixels kept and dropped) from `v2::normalise_placed`; `Placement::to_input` maps the
    normalised mask onto the input image. `v2::metrics::efd_reconstruct(w, k)`: the k-harmonic elliptic Fourier
    fit with the coefficients and summation order of `error_curve`. `v2::mask_from_image`, `alpha_mask`,
    `dark_mask` work on a decoded image, so a file is read once.
  - Mask check (`batch::MaskCheck`, D115): warns when > 1 % of the leaf pixels lie outside the largest region, and,
    for `dark` input, when > 50 % of the non-white pixels (grey value ≤ 223) are grey (32–223).
    `batch::measure_file` returns it with the values; the CLI prints the warnings on standard error.
  - GUI: input image with the normalised mask placed over it; margin band inside/outside the blade line; h(s) filled
    by sign, with the stretch on screen shaded; whitened blade line with a k slider and the live Fourier fit;
    ln(e(k)/τ) with the MC area shaded and k marked; dropped area, grey share and warnings in the results; ⚠ in the
    image strip for leaves with a flag other than `ok` or a warning. Mask colours as in Fig. 1 (drawn on white).
  - `leaf_complex_gui/examples/screenshot.rs`: renders the GUI on one leaf and saves a screenshot (development check).
- Several leaves per image and leaf area (D114 E, D116): `--all-leaves` measures every 4-connected region with
  √A ≥ 250 px as a leaf (raster order; the largest region if none reaches 250 px), each exactly as the default run
  measures the largest region; columns `leaf`, `leaf_x`, `leaf_y` after `file`. `--px-per-mm` adds `area_mm2`
  (pixels of the measured region / scale²) after `sqrtA_native`. Without the options the columns are unchanged.
  Library: `v2::leaf_regions`, `batch::measure_file_leaves`, `batch::Leaf`, `batch::Columns`,
  `gui_api::analyze_leaves`. GUI: *All leaves* checkbox, *px/mm* field, leaf buttons, leaf numbers in the input view,
  leaf area in the results; the export uses the same columns.
- GUI morphospace (D114 C): EA–MC scatter of all analysed leaves in a *Morphospace* tab. Colour by subfolder (up to
  three, fixed by name order; with more, one highlighted subfolder, the rest grey); hollow points for leaves with a
  flag other than `ok` or a mask warning; the leaf on screen ringed; hover shows the file, a click opens the leaf.
- Export of pictures and curves (D114 D, D118, D119; drawing only, no value changes; fixture tests still bit
  identical). `src/figure.rs`, shared by the CLI and the GUI, writes hand-written SVG (no new dependency):
  - `figure::leaf_svg`: one leaf in the layout of Fig. 1 of the paper, 190 × 72 mm: (a) mask, removed petiole,
    filled holes, blade line and zoom window; (b) margin band in the zoom window (side 10 × the 95th percentile of
    |h|, 100–400 px, on the stretch where h(s) has the most extra length); (c) h(s) → EA; (d) whitened blade line
    and its fits with 1, 3 and 8 harmonics; (e) e(k) against τ, shaded area = MC; values, flags and version in the
    header. Colours of the paper figures.
  - `figure::margin_profile_csv` (`s,h`) and `figure::error_curve_csv` (`k,e`), all in units of √A.
  - `figure::morphospace_svg`: EA–MC scatter, colour by subfolder as in the GUI tab (light-surface colours);
    `figure::group_of`, `group_slot` (the colour rule, also used by the GUI tab), `arc_length`.
  - CLI `measure`: `--figures <dir>` (`<file>[_leaf<n>].svg`), `--curves <dir>` (`<file>[_leaf<n>]_hs.csv`,
    `_ek.csv`), keeping the input's subfolders; `--morphospace <file.svg>` and `--highlight <subfolder>` (colours
    one subfolder when there are more than three). Two inputs that would write files of the same name (e.g.
    `a.png` and `a.jpg`) stop the run before measuring.
  - GUI: *File → Export Figure of This Leaf*, *Export Figures*, *Export Curves* (selected or all analysed images,
    in the background), *Export Morphospace* (with the subfolder highlighted in the tab). The GUI now keeps the
    outline and blade line in the frame of the trace (f64) and rebuilds the trace for the export, so its files are
    byte for byte those of the command line (`leaf_complex_gui/tests/export.rs`).
  - Library: `batch::LeafExport`, `leaf_stem`, `leaf_title`, `name_clash`, `flagged`, `write_file`.
- GUI usability (Tobias's click-test, s38): plots in the right panel no longer take the mouse wheel (the panel
  scrolls); margin band on by default; *Analyze* is a large accent button, and an empty view shows a large
  *Analyze this image* button. Fix (s39): the *Done* and *Error* message windows froze the app when *OK* was
  clicked (the state lock taken in the `if let` line was still held when the button took it again).
- `tests/synthetic.rs`: synthetic shapes (circle EA ≈ 0, MC = 0, elongation 1, no petiole; ellipses MC = 0 and
  elongation = aspect ratio within 2 %; teeth raise EA; lobes raise MC; flags at √A = 200, 300, 600 px), the `alpha`
  and `dark` inputs give identical values, the results row; `efd_reconstruct` gives e(1) of the error curve (relative
  difference < 10⁻⁹); the placement maps the outline back onto the input (every point < 1 px from a leaf edge) and
  counts dropped pixels exactly; the mask-check thresholds; several leaves (two leaves kept and a small one
  dropped, the largest gives the default values bit for bit, centroid and crop in the image frame; fallback to the
  largest small region) and the optional columns; the curve tables hold the trace values exactly, the leaf figure
  for a resolved and an unresolved leaf, export file names, the morphospace count and colours.
- `tests/v2_steps.rs` and `tests/fixtures/`: every step against fixtures of the reference (bit for bit), and the
  whole pipeline on 221 masks (201 synthetic shapes, 20 own oak leaves). The fixtures are excluded from the
  published crate; the tests skip without them.
- `R/`: R package `shapecomplexity` 2.0.0, a pure-R port of the same Python reference (D111, D112), with one file
  per step as in `src/v2/` (`utils`, `mask`, `resize`, `morph`, `contour`, `fill`, `metrics`, `measure`).
  Functions `read_mask` (mask sources `auto`, `alpha`, `dark`, the same rules as the program), `normalise`,
  `measure`, `measure_normalised` (with `trace = TRUE` the intermediate stages), `measure_files` (the program's
  columns), and the port-check entry `shapecomplexity:::port_check`. Dependencies: `png`, `nabor`.
  - Connected components from row runs with union-find (labels in raster order, as SciPy).
  - The opening uses only the two distance thresholds (≥ 30 px, ≤ 31.5 px). They are computed exactly from
    squared integer distances: an exact column pass, then the row pass within ±31 columns, only for pixels with a
    target pixel in the ±31 px box. No other pixel can be closer than 32 px, so both decisions equal SciPy's.
  - C `hypot` through `Mod()` of a complex number (libm `cabs`), so arc lengths equal NumPy's bit for bit;
    `sqrt(x^2 + y^2)` differs in the last bit for about one value in six. Sequential and NumPy-pairwise sums
    where the reference uses them (R's `sum` and `cumsum` accumulate in long double). Pillow's single-precision
    polygon fill through rounding to `float` after each step.
  - Tests (`R/tests/testthat`): every step against the fixtures, bit for bit (resize, Gaussian, contour, polygon,
    the 20 leaf stage chains); labels against a flood fill; windowed distances against brute force; the whole
    pipeline on the public masks (every 10th by default, all with `SHAPECOMPLEXITY_FULL_TESTS=true`); the mask
    sources and a disk. `R CMD check`: OK.

### Removed (D112)
- The v1 algorithm: edge complexity EC (approximate entropy of the pink-path signal), MC from spectral entropy of
  the thornfiddle path, harmonic enhancement, the pink (edge mask), golden (lobe scaffold) and diego (geodesic)
  paths, adaptive opening, reference points (COM/EP), `point_analysis`, `feature_extraction`, shape indices,
  circularity, outline counts and the EC/MC overlay images.
- Modules `config`, `errors`, `feature_extraction`, `image_io`, `image_utils`, `morphology`, `output`,
  `path_algorithms`, `pipeline`, `point_analysis`, `shape_analysis`, `thornfiddle`; binary `port_check`.
- `config.toml` and every v1 configuration key (`resize_dimensions`, `opening_kernel_size`, `thornfiddle_*`,
  `harmonic_*`, `approximate_entropy_*`, `spectral_entropy_*`, `ec_scaling_factor`, petiole and pink filters, …).
  v2 has no tunable parameters; its constants are fixed in `src/v2/mod.rs`. The CLI takes its few options as flags.
- GUI: configuration editor, EC/MC overlays and path display, per-image EC/MC curve CSVs.
- Old CLI flags `--input`, `--output` (folder), `--config`, `--reference-point`, `--debug`.
- Dependencies `imageproc`, `nalgebra`, `bresenham`, `rustfft`, `serde`, `serde_json`, `toml`, `csv`, `thiserror`,
  `anyhow`; GUI: `tokio`, `env_logger`, `log`. The `image` crate is used only to decode image files.
- Library crate type `cdylib` (no bindings use it; the R package is pure R).

### Changed
- Version 2.0.0 (library, CLI and GUI).
- README, CITATION.cff, .zenodo.json: describe EA and MC of v2; the paper is cited by its new title (in preparation).

## 1.0.0 (26 Aug 2026)
- First citable release (Zenodo 10.5281/zenodo.22113805).
