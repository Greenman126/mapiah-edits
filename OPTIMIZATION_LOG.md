<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (C) 2023- Mapiah Ltda -->
# Optimization and hardening log

Branch `opt/deep-audit`, from `e85ca82`. One section per phase.

Two commits on this branch, the line simplification fix (`6536b6e`) and the
faster editing of long lines (`a7b59d7`), were made before the five phases were
asked for. They belong to phases 3 and 4. The baseline below was measured on
the original code, without them.

## Phase 1: audit and baseline

### Architecture

238,000 lines of Dart outside the generated MobX code, most of the state in
MobX stores.

- **Reading**: the bytes of a `.th2` go through `TH2FileParser`, one PetitParser
  grammar run per line, to a `TH2File`: a map from a number (`mpID`) to
  immutable elements, plus indexes. `.th` and `thconfig` files have their own
  parsers, and `THProjectParser` follows `source`/`input` from one to the next.
- **Editing**: one `TH2FileEditController` per open drawing, with some twenty
  sub-controllers (selection, snap, move/scale/rotate, split/merge, options…)
  and a state machine for the mouse and the keyboard. Every change is an
  `MPCommand`. Its undo is stored as a JSON-like map and rebuilt on undo.
- **Drawing**: `CustomPainter`s with cached pictures per scrap and tile.
- **Writing**: `TH2FileWriter`, `THFileWriter` and `THConfigFileWriter` keep the
  original text of everything that wasn't changed.
- **Outside**: the `therion` program (compile, encodings), `fc-list`, GitHub's
  releases API, the telemetry endpoint. Packages that matter most: petitparser,
  mobx, xml, charset, window_manager. `analyzer` is listed as a dependency of
  the application but no Dart file of the repository imports it.

### Baseline of the original code

`flutter test benchmark/…` (debug virtual machine, 4 cores, Linux), median of
several runs, in milliseconds unless stated. One process per file. "1 scrap"
has 190 points, lines and areas, "16 scraps" has 3,040.

| Operation | 1 scrap | 16 scraps | 2,000-point line | 8,000-point line |
|---|---:|---:|---:|---:|
| parse | 65.7 | 674 | 44.7 | 372 |
| write | 13.9 | 152 | 12.9 | 88.3 |
| write with line map | 9.4 | 84.4 | 3.0 | 22.6 |
| open in the editor | 48.0 | 481 | 37.7 | 169 |
| zoom to fit (first bounding boxes) | 1.3 | 60.4 | 1.9 | 37.8 |
| build painters | 11.5 | 116 | 2.4 | 33.9 |
| record drawing, first | 6.5 | 153 | 2.0 | 32.1 |
| record drawing, again | 4.3 | 58.9 | 0.91 | 3.3 |
| build selectables | 0.01 | 0.07 | 0.01 | 0.05 |
| hover over nothing ×100, first | 0.69 | 24.1 | 0.11 | 1.2 |
| hover across drawing ×100 | 4.5 | 16.1 | 4.3 | 6.5 |
| click | 0.51 | 4.8 | 0.94 | 8.5 |
| update snap targets | 0.25 | 5.8 | 0.51 | 2.0 |
| snap, first | 3.1 | 18.2 | 1.5 | 12.7 |
| zoom in | 0.36 | 6.5 | 0.45 | 3.2 |
| zoom out | 0.08 | 2.9 | 0.13 | 3.0 |
| nudge one line | 2.5 | 32.0 | 343 | 3643 |
| undo nudge one line | 1.7 | 6.1 | 195 | 1310 |
| line edit: end points | 0.04 | 0.08 | 32.8 | 492 |
| line edit: select all end points | 0.09 | 1.1 | 2.0 | 7.5 |
| line edit: drag all end points, one move | 0.16 | 1.2 | 92.7 | 1327 |
| line edit: drop | 1.5 | 7.3 | 305 | 2759 |
| undo line edit | 7.1 | 5.7 | 456 | 4527 |
| delete one line | 1.6 | 21.0 | 947 | 17998 |
| undo delete one line | 1.3 | 6.7 | 92.1 | 1044 |
| select all | 2.7 | 84.2 | 1.3 | 6.7 |
| drag all, one move | 3.0 | 114 | 51.4 | 793 |
| drop all | 76.4 | 1718 | 267 | 2626 |
| undo move all | 78.0 | 1687 | 173 | 1408 |
| copy all | 9.4 | 132 | 13.1 | 43.0 |
| paste all | 98.5 | 1379 | 199 | 1770 |
| undo paste all | 48.8 | 689 | 734 | 14460 |
| simplify all lines | 166 | 3883 | 1142 | 1059 |
| undo simplify | 133 | 3142 | 131 | 1608 |
| delete all | 53.4 | 1403 | 799 | 15662 |
| undo delete all | 39.5 | 883 | 81.9 | 1098 |
| deselect all | 0.25 | 0.49 | – | – |
| peak memory (MB) | 439 | 1171 | 469 | 859 |

| Text and projects | Time |
|---|---:|
| load a project of 150 files | 221 |
| validate the text of a drawing | 40.9 |
| color the text of a drawing | 3.2 |
| compare two versions of a text | 2.0 |
| read an XVI sketch | 2.5 |

Slowest for what the person feels: anything on a line with many points (a
nudge took 0.34 s with 2,000 points and 3.6 s with 8,000: the time grew with
the square of the points), undo and delete of the same, and dropping, deleting
or pasting a whole big drawing.

### Findings by reading and by a script on the analyzer's syntax trees

- **Tests cover 84.3%** of 75,660 lines in 870 files.
- **Unused declarations**: 108, plus 69 that only tests use. None of them is
  imported dead weight at run time. Listed for review, not deleted, because
  public interfaces have to stay.
- **Unused imports**: none (`flutter analyze` is clean).
- **Overly complex functions**: 124 of 8,342 have a cyclomatic complexity over 15
  and 436 have over 60 lines, the repository's own limit. Many are flat
  `switch`es or tables, as `getTherionDefaultPointSet` (110). The ones with real
  tangled logic: `THFileParser.parseString` (40, 391 lines), `validateMove` (44),
  `updateSnapTargets` (37), `_scanStructureProblems` (34), `_saveAsTH2FileBody` (33).
- **Silent failures**: 29 `catch`es with no log. 25 are explained and harmless
  (a file already gone, no plugin in tests). Four hide something:
  a stored default option that can't be read is dropped without a trace,
  encodings that Therion couldn't list, Therion's availability after the
  settings are read, and `mp_option_type_being_edited_tracking_mixin`, which
  asks a `dynamic` widget for a property and catches the failure.

### Checks

`flutter analyze`: no issues. Whole suite: one failure, which the original code
has too when run as root, as here (`t3980`, "a failed restore of a broken file
gets the emptied message": it takes write permission away from a file, and
root can write anyway).
