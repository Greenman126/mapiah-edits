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

## Phase 2: tests that try to break it

New tests, all repeatable (the random ones take `FUZZ_SEED` and `FUZZ_ROUNDS`):

| Test | What it does |
|---|---|
| `t4266`, `t4267` | the simplification of lines keeps its promises: error limit, ends, corners, no loops |
| `t4268` | Bézier splitting, crossings and areas against a brute-force count, on random curves |
| `t4269` | damages every `.th2`, `.th`, configuration and XVI file of the test folder at random; what is read as right must be written and read again the same |
| `t4270` | random sequences of up to 12 editing operations, with undo and redo of all of them, saving and reading after each step |
| `t4271`, `t4272` | one shortest case for each bug found in editing and in files |
| `t4273` | every kind of element and option equals its copy and what is read back from its JSON |
| `t4274` | random input for highlighting, folding, suggestions, comments, line differences, search, line edits, numbers and zoom |
| `t4275` | fills in every option window at random; what it accepts must be written, read again and undone |
| `t4276` | the values that the option windows accepted wrongly |

Concurrency: the parts that run at the same time are file loads, and the
existing tests of late, repeated and discarded loads (`t3944`, `t3964`) already
cover them. No new fault was found there.

Coverage went from 84.3% to 86.6% (1,804 more lines, mostly the option
windows, 48% to 82% of their lines). It isn't complete: see _What is left_.

### Bugs found, all in the original code

Editing:

1. Simplifying a line could exceed the error limit, move corners and make loops.
2. Deleting an area together with its border lines threw an exception.
3. Deleting all the borders of an area left the area without any.
4. Deleting all the points of a line removed the line without undo, and threw.
5. Undoing a list of commands threw when one needs an element that an earlier one adds.
6. The options of duplicated, split, joined and merged elements belonged to the
   original element, so undo changed the original or threw.
7. Splitting a line at its first point made a line of one point, whose infinite
   size turned into `NaN` coordinates, and into a file that couldn't be read.
8. Splitting or merging lines that lie on top of each other froze Mapiah.
9. Split lines could get an id that was already taken.
10. So could pasted ones.
11. Merging areas that lie on top of each other threw.
12. Undoing the deletion of a point with a `-dist` threw.
13. Giving a border line a new id made its area lose the line, and the saved
    file could no longer be opened as a drawing.
14. So did removing the id. Now it is refused, with the reason.

Files:

15. Writing a `.th` file added `endsurvey`s and dropped lines that it didn't understand.
16. An empty line after a backslash was lost in configuration files.
17. `-explored 10m` and `-dist [10 m]` were written as `[ 10 m ]`, which Mapiah couldn't read.
18. A `##MAPIAH##` command of a newer version was replaced by an error text.
19. An image line that is cut off threw an exception.
20. A long comment grew with each save.
21. A comment that ends in a backslash swallowed the next line.
22. A number too large for a double was written as `Infinity`.
23. Very large numbers changed a little with each save.
24. Quotes in the name of an author doubled with each save.
25. A label such as `#1`, or one with a tab, lost its quotes, which changes it for Therion.
26. In files of Windows, a line added after a last line without a line ending
    left that one with an ending of Unix.
27. An element with an unknown command never equaled its copy, and the JSON of
    a whole drawing couldn't be made.

Option windows:

28. `NaN`, `Infinity` and `1e999` were accepted as numbers (altitude,
    dimensions, distance, height, scale, orientation).
29. Negative dimensions, which Therion refuses, were accepted.
30. Dates such as `2020.13.45` threw an exception.
31. The `walls` option of a scrap couldn't be set: it threw.
32. The height of a passage couldn't be unset: it threw.
33. A context was written as `archeoExcavation:` instead of `archeo-excavation`.
34. A context couldn't be unset.
35. A section could get an empty scrap, and any wrong character cleared the field.
36. A scrap could get an empty list of stations, or names with spaces.
37. Marks and subtypes accepted any character.
38. Station names that start with `-` were written without quotes, and read as options.
39. Whole lines were offered an altitude, which only their points can have.
40. A dimension, distance or number couldn't be unset after typing a wrong value.
41. Stations of nested surveys (`1@side.main`) were refused.

28, 29, 33 and 35 to 39 gave files that Mapiah couldn't open again as drawings.

### Existing tests whose expected values changed

The rule was not to loosen any test. These 14 had the old result of a bug as
the expected one, and have the new exact result now:

- 10 in `t1100`, 1 in `t1110`, 1 in `t2500` and the file of `t3160`: the points
  that the simplification of a line gives (bug 1).
- 1 in `t2610`: it expected the options of a joined line to name the removed
  line (bug 6). It now checks that they name the joined one.

## Phase 3: fixes and simpler code

- The 41 bugs are fixed where they start, not where they show.
- `THFileParser.parseString` (391 lines) is now several short functions, with
  one reader for all kinds of blocks.
- The bounded Bézier crossing replaces the recursive one, and the copies of the
  Bézier evaluation are one function.
- `MPNumericAux.tryParseNumber` is the only way that option fields read a number.
- `THCommandOption.byType` no longer falls through from types it doesn't know
  to the next one.
- Three of the four silent failures are logged now, and the fourth, a `catch` around a
  `dynamic` call, is gone.

Tried and withdrawn: opening a drawing that uses an id twice, with a problem on
its line. 17 existing tests state that such a file is refused as a whole, so
that is on purpose.

### Checks

`flutter analyze`: no issues. Whole suite: 6,120 tests pass, and `t3980` fails
as in phase 1, because it can't run as root.
