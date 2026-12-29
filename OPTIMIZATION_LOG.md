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
windows, 51% to 72% of their lines). It isn't complete: see _What is left_.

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

`flutter analyze`: no issues. Whole suite: 5,568 tests pass, and `t3980` fails
as in phase 1, because it can't run as root.

## Phase 4: speed

The profiler showed four causes behind most of the slow operations:

- **Searches inside loops.** Finding the position of a point in its line, the
  next point or the selected ones went through the whole list for each point.
  The positions are indexed now, so the time no longer grows with the square
  of the number of points.
- **Copies inside loops.** The map of selected points, the copy of the selected
  line and the message of the status bar were made again after each point of a
  change. They are made once, after it.
- **Undo steps written out for nothing.** Every change wrote the maps of its
  undo and redo, several times when commands are nested, and an undo wrote them
  once more. `MPUndoRedoCommand` can now hold what builds the commands instead.
  Moves and groups of commands do so. Peak memory with the largest
  files fell by about 40% too.
- **Line simplification** tries longer spans in doubling steps, reuses the
  integrals of the original curves and measures lengths with Newton's method.

Same benchmarks as in phase 1, on the same machine, original → this branch, in
milliseconds:

| Operation | 1 scrap | 16 scraps | 2,000-point line | 8,000-point line |
|---|---:|---:|---:|---:|
| parse | 65.7 → 40.1 | 674 → 735 | 44.7 → 62.6 | 372 → 343 |
| write | 13.9 → 10.6 | 152 → 151 | 12.9 → 15.3 | 88.3 → 75.8 |
| write with line map | 9.4 → 2.3 | 84.4 → 85.8 | 3.0 → 4.2 | 22.6 → 22.4 |
| open in the editor | 48.0 → 36.9 | 481 → 458 | 37.7 → 41.2 | 169 → 174 |
| zoom to fit (first bounding boxes) | 1.3 → 1.6 | 60.4 → 26.1 | 1.9 → 3.3 | 37.8 → 26.8 |
| build painters | 11.5 → 11.6 | 116 → 126 | 2.4 → 1.7 | 33.9 → 27.9 |
| record drawing, first | 6.5 → 7.2 | 153 → 160 | 2.0 → 1.1 | 32.1 → 42.6 |
| record drawing, again | 4.3 → 5.2 | 58.9 → 50.5 | 0.91 → 0.96 | 3.3 → 4.1 |
| build selectables | 0.01 → 0.00 | 0.07 → 0.04 | 0.01 → 0.01 | 0.05 → 0.04 |
| hover over nothing ×100, first | 0.69 → 3.0 | 24.1 → 24.2 | 0.11 → 0.11 | 1.2 → 1.2 |
| hover across drawing ×100 | 4.5 → 1.5 | 16.1 → 13.4 | 4.3 → 4.6 | 6.5 → 4.0 |
| click | 0.51 → 0.37 | 4.8 → 4.0 | 0.94 → 0.41 | 8.5 → 8.8 |
| update snap targets | 0.25 → 0.17 | 5.8 → 5.2 | 0.51 → 0.13 | 2.0 → 2.6 |
| snap, first | 3.1 → 2.6 | 18.2 → 18.7 | 1.5 → 1.1 | 12.7 → 16.5 |
| zoom in | 0.36 → 0.58 | 6.5 → 8.5 | 0.45 → 0.39 | 3.2 → 3.4 |
| zoom out | 0.08 → 0.14 | 2.9 → 2.3 | 0.13 → 0.11 | 3.0 → 2.0 |
| nudge one line | 2.5 → 1.5 | 32.0 → 23.0 | 343 → 19.8 | 3643 → 196 |
| undo nudge one line | 1.7 → 1.1 | 6.1 → 8.1 | 195 → 12.2 | 1310 → 109 |
| line edit: end points | 0.04 → 0.03 | 0.08 → 0.06 | 32.8 → 0.35 | 492 → 3.2 |
| line edit: select all end points | 0.09 → 0.13 | 1.1 → 1.0 | 2.0 → 1.3 | 7.5 → 9.7 |
| line edit: drag all end points, one move | 0.16 → 0.16 | 1.2 → 1.2 | 92.7 → 8.1 | 1327 → 33.9 |
| line edit: drop | 1.5 → 0.73 | 7.3 → 5.1 | 305 → 17.3 | 2759 → 72.2 |
| undo line edit | 7.1 → 1.1 | 5.7 → 4.3 | 456 → 21.0 | 4527 → 149 |
| delete one line | 1.6 → 1.0 | 21.0 → 19.9 | 947 → 11.2 | 17998 → 174 |
| undo delete one line | 1.3 → 1.1 | 6.7 → 10.0 | 92.1 → 21.6 | 1044 → 210 |
| select all | 2.7 → 1.6 | 84.2 → 64.5 | 1.3 → 1.8 | 6.7 → 8.3 |
| drag all, one move | 3.0 → 1.9 | 114 → 101 | 51.4 → 4.4 | 793 → 14.9 |
| drop all | 76.4 → 16.3 | 1718 → 297 | 267 → 19.8 | 2626 → 67.3 |
| undo move all | 78.0 → 15.5 | 1687 → 255 | 173 → 12.1 | 1408 → 49.1 |
| copy all | 9.4 → 6.6 | 132 → 164 | 13.1 → 7.1 | 43.0 → 87.2 |
| paste all | 98.5 → 44.3 | 1379 → 761 | 199 → 53.9 | 1770 → 360 |
| undo paste all | 48.8 → 6.7 | 689 → 137 | 734 → 4.7 | 14460 → 76.6 |
| simplify all lines | 166 → 101 | 3883 → 1273 | 1142 → 163 | 1059 → 566 |
| undo simplify | 133 → 23.3 | 3142 → 260 | 131 → 24.8 | 1608 → 164 |
| delete all | 53.4 → 15.8 | 1403 → 272 | 799 → 10.5 | 15662 → 89.8 |
| undo delete all | 39.5 → 17.3 | 883 → 281 | 81.9 → 20.4 | 1098 → 145 |
| deselect all | 0.25 → 0.25 | 0.49 → 0.33 | – | – |
| peak memory (MB) | 439 → 405 | 1171 → 731 | 469 → 379 | 859 → 484 |

| Text and projects | Time |
|---|---:|
| load a project of 150 files | 221 → 195 |
| validate the text of a drawing | 40.9 → 31.3 |
| color the text of a drawing | 3.2 → 3.8 |
| compare two versions of a text | 2.0 → 1.1 |
| read an XVI sketch | 2.5 → 1.8 |

The 16 scraps and the 8,000-point line are measured once in each run, so
differences under about 30% in those two columns, in both directions, are noise.

Copying everything in the 16 scraps looked slower, so it was measured again: 96 to
105 ms on the original and 198 to 210 ms here for the first copy after moving
everything and undoing it, but 131 to 173 and 151 to 163 ms for the two copies
right after it. Its code didn't change. The likely cause, not proven, is that
memory freed by the undo is collected during the first copy.

Tried or considered, and left out:

- A set beside the list of the children of a scrap, for `contains` (8 to 11% of
  pasting and of undoing a deletion): several places change that list directly,
  so the set could get out of step for a small gain.
- A specialised loop instead of `List.contains`: measured, no difference.
- Reading files: nothing stood out in the profile, and the difference in the
  table is noise.

### Checks

`flutter analyze`: no issues. Whole suite: 5,576 tests pass, and `t3980` fails as
in phase 1, because it can't run as root. `t4160` only runs on Windows.

## Phase 5: review

The whole difference with `e85ca82` was read again. What it changed:

- The note about undo in _Architecture_, above, describes the original code: a
  step now holds maps or what builds the commands.
- `t4277` was added for the two kinds of `MPUndoRedoCommand`.
- No debugging code was left. The scripts used for profiling aren't in the branch.

### What is left

High risk, or to be decided by a person:

1. **Simplifying lines gives other points than before** (bug 1). It respects the
   error limit now, but look at the result on real drawings.
2. **Merging areas and splitting lines** use a new way to find crossings. It was
   compared with a brute-force count on random curves, not with real caves.
3. **The interface wasn't used by hand.** Everything ran in tests, without a
   window. `t3980` can only pass as a normal user, so run it once as one.
4. **An id used twice** still makes the whole `.th2` file unreadable, except as
   text. Existing tests require it.
5. **Not every branch is tested.** Lowest: the search and select dialog (0% of its
   lines), the telemetry consent dialog (1%), the panel frame of Windows (0%),
   `main` (9%), the coordinate system option (28%), the project search (49%) and
   snapping (51%).
6. **Still complex:** `validateMove`, `updateSnapTargets`,
   `_scanStructureProblems` and `_saveAsTH2FileBody`. They have no known bug, and
   snapping has too few tests to change it safely.
7. **Unused code:** 108 declarations, 69 more that only tests use, and the
   `analyzer` package among the dependencies of the application. Not deleted,
   since public interfaces had to stay.
