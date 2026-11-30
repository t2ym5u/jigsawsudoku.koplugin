# jigsawsudoku.koplugin

An irregular Sudoku plugin for [KOReader](https://github.com/koreader/koreader).

## Screenshot

![Screenshot](images/jigsawsudoku.png)

## Rules

Fill the 9×9 grid with the digits 1 to 9: every row, every column and each
of the nine regions outlined in bold contains every digit exactly once. The
regions are not 3×3 boxes: each has nine cells of its own shape, and the
shapes change from one game to the next.

## Features

- **150 region layouts**, each turned or mirrored at random (1200 boards),
  every one checked when the bank was built (`tools/build_layouts.lua`)
- **Four difficulty levels**, graded by the deductions they need; every
  puzzle has a single solution found by reasoning alone, never by guessing
- **Hint** — names the row, column or region that is about to give, then
  the technique, then fills the cell
- **Notes**, **Undo**, **Check**, **Show solution**
- **Auto-save** — the game is restored on next launch

## Installation

1. Download `jigsawsudoku.koplugin.zip` from the [latest release](../../releases/latest).
2. Extract it into KOReader's `plugins/` directory.
3. Restart KOReader.
4. Open the menu → **Tools** → **Games** → **Sudoku** → **Irregular Sudoku**.
