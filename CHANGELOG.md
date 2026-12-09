# Changelog

All notable changes to this project will be documented in this file.

## [1.0.1] - 2026-12-09

### Changed
- Picks up sudoku-common 1.15.0: a Records screen (puzzles solved, best
  times, streaks), Daily Challenge solves counted, and the shared Display
  setting (larger digits, thicker lines, controls on the left in landscape).

## [1.0.0] - 2026-11-30

### Added
- First release: 9×9 sudoku with nine irregular regions instead of the
  3×3 boxes. 150 checked region layouts, turned or mirrored at random;
  four difficulty levels graded by sudoku-common's logic solver (no guess
  ever needed); Hint, notes, undo, check, show solution, auto-save.
- Needs sudoku-common 1.13.0 (`tryFillBoard`).
