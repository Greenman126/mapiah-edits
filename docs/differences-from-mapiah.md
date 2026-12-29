<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (C) 2023- Mapiah Ltda -->
# How this version differs from Mapiah

This is a running document. Every feature added to this version gets a row in the table below and a section under _The parts, one by one_, in the same change.

- **Compared with:** [rsevero/mapiah](https://github.com/rsevero/mapiah), `main`, at commit `e85ca82` (2.0.0, not yet released). Later changes there are not compared.
- **This version:** branch `claude/project-thread-rbjdbk` of `Greenman126/mapiah-edits`.
- **Last updated:** 2026-12-29.

## In short

Files stay normal Therion files. A user who changes no setting still gets the original window, plus the wall warnings and the banner about repeated IDs. What differs:

| Part | What the user notices | On by default | Can be taken alone |
|---|---|---|---|
| [Bug fixes](#bug-fixes) | 41 crashes, freezes and damaged files are gone | Yes | Yes |
| [Better line simplification](#better-line-simplification) | _Simplify lines_ removes more points and keeps to its error limit | Yes | Yes |
| [Faster editing](#faster-editing) | Long lines and big selections no longer lag | Yes | Yes, in two steps |
| [Clipping at the walls](#clipping-at-the-walls) | What crosses the walls is cut off, as on Therion's map | No: key W, or a switch | Yes, with one function added |
| [Wall warnings](#wall-warnings) | Orange rings mark walls that cross or leave a small gap | Yes: Shift+W, or a switch, turns them off | Yes |
| [Repeated IDs](#repeated-ids) | A drawing that uses an ID twice opens, with a dialog that fixes it | Yes | Yes |
| [Neighboring scraps](#neighboring-scraps) | The scraps around the one being drawn show in place, joined to it as on the map | No: Shift+N, or a switch | Yes |
| [Workbench and Sketchbook](#workbench-and-sketchbook) | Two new interfaces, for computers and for tablets and phones | No: chosen in the top bar | Yes, as a block |
| [Symbols while drawing](#symbols-while-drawing) | A line shows its real symbol while it is being drawn | Only in the new interfaces | Yes: a patch of 3 files |
| [First-run tutorial](#first-run-tutorial) | Six short steps, done on the real drawing, teach the new interfaces | Yes, once, in the new interfaces | No: it needs the new interfaces |
| [Tidy freehand lines](#tidy-freehand-lines) | A shaky line becomes a smooth curve or straight pieces when it is finished | No: chosen in a bar over the drawing | Yes |
| [Saved symbols](#saved-symbols) | A symbol is saved with its options, to draw more like it | Yes, as new buttons | Yes: a patch |
| [Scatter brush](#scatter-brush) | One stroke draws many blocks or pebbles | No: a button of the point tool | Yes: a patch |
| [Measuring](#measuring) | A tool reads distances and directions on the drawing | Always there: Shift+M | Yes |
| [Scrap totals](#scrap-totals) | A card with floor area, wall length, stations and elements follows the drawing | No: Shift+T, or a switch | Yes, on top of the wall warnings |
| [Suggested walls](#suggested-walls) | The passage distances of the survey become a first draft of the walls | Only when asked: Shift+G | Needs the neighboring scraps |
| [Dark theme](#dark-theme) | Windows and drawing in dark colors | No: a setting, or a switch | No: it was written on this version |
| [Picture export](#picture-export) | The drawing, or one scrap, is saved as a picture with its scale | Only when asked | No: it was written on this version |
| [Comparing versions](#comparing-versions) | The drawing beside an earlier version, with what changed marked | Only when asked | No: it needs the picture export and the dark theme |
| [Browser demo](#browser-demo) | Mapiah can be tried in a web page | Not part of the app | Goes with the new interfaces |

## Which parts to offer first

From the easiest to accept to the hardest:

1. **Bug fixes.** They change no feature, and each bug has a test.
2. **Repeated IDs.** It solves a real dead end: today such a drawing opens only as text.
3. **Symbols while drawing.** Small, and visible at once.
4. **Wall warnings.** They stand on their own. Mapiah's author may prefer them off by default.
5. **Clipping at the walls.** Off by default, so nobody is surprised. It shares its outline code with the wall warnings.
6. **Neighboring scraps.** Off by default and in its own folder, but it is a large amount of new code to look after.
7. **Better line simplification.** It changes results that existing tests expected, so it needs a look at real drawings.
8. **Faster editing.** No visible change except speed, but it touches how undo works.
9. **Workbench and Sketchbook.** The largest part, and a matter of taste. It is best discussed with Mapiah's author before offering it.

The other new features come after these. **Measuring** and **Tidy freehand lines** are the easiest of them: both stand on their own and change nothing until they are used. The dark theme, the picture export and the comparison were written on this version, so they would need adapting first.

## The parts, one by one

The commands start from the original Mapiah, with this repository added as a remote named `edits`:

```bash
git remote add edits https://github.com/Greenman126/mapiah-edits.git
git fetch edits
git switch -c my-part e85ca82
```

Each part was tried this way on `e85ca82`: the code analysis had no issues and the part's own tests passed. The whole test suite was run only on the combined version. On a newer Mapiah, conflicts are possible.

### Bug fixes

- **What:** 14 bugs in editing and undo, 13 in reading and writing files, and 14 in the option windows. Seven of the option window bugs gave files that Mapiah could not open again as drawings. The full list is in [OPTIMIZATION_LOG.md](../OPTIMIZATION_LOG.md).
- **Where:** commit `c4111c5`, 60 files in `lib/`.
- **Needs:** nothing else.
- **Take it alone:** `git cherry-pick c4111c5`. The only conflict is `OPTIMIZATION_LOG.md`, which is not in the original: remove it with `git rm OPTIMIZATION_LOG.md`, then run `git cherry-pick --continue`.
- **Only some of the bugs:** they are in one commit, so a single fix has to be picked out by hand. The tests `t4271`, `t4272` and `t4276` have one short case for each bug.
- **Tests:** `t4268` to `t4276`.
- **Risk:** merging areas and splitting lines find crossings in a new way. It was compared with a brute-force count on random curves, not on real caves. One existing test has a new expected value.

### Better line simplification

- **What:** a numeric table that measures curves was wrong, so most lines kept points they did not need. The result now stays within the error limit, keeps corners and makes no loops.
- **Where:** commits `6536b6e` and `4eb732c`, 3 files in `lib/`.
- **Needs:** nothing else. `c4111c5` later changes the same code for corners, loops and the error limit, so take the bug fixes too for the full result.
- **Take it alone:** `git cherry-pick 6536b6e 4eb732c`.
- **Tests:** `t4266`, `t1100`, `t1110` and `t2500`.
- **Risk:** the simplified lines have other points than before. 13 expected values in existing tests changed for this reason, over these commits and the bug fixes.

### Faster editing

- **What:** work that was repeated for each point is done once. In a line of 2,000 points, deleting it takes 11 ms instead of 947 ms. Moving everything in a drawing of 16 scraps takes 0.3 s instead of 1.7 s. All timings are in [OPTIMIZATION_LOG.md](../OPTIMIZATION_LOG.md).
- **Where:** commits `a7b59d7` (long lines and selections) and `abe5710` (undo steps are built only when needed).
- **Needs:** `a7b59d7` needs nothing else. `abe5710` needs `a7b59d7`.
- **Take it alone:** `git cherry-pick a7b59d7`. For the second step, `git cherry-pick abe5710` conflicts only in `OPTIMIZATION_LOG.md` and the changelog when `a7b59d7` is there. The second step was not tested without the bug fixes.
- **Tests:** `t4267_undo_and_line_indexes_test.dart` and `t4277`.
- **Risk:** it changes the core of undo and redo, though no feature.

### Clipping at the walls

- **What:** the drawing can be cut off at the border of its scrap by Therion's own rules.
- **Where:** commit `7352092`, 20 files in `lib/`. The outline is found in `lib/src/auxiliary/mp_scrap_outline_aux.dart`, and the drawing is cut in `lib/src/painters/mp_clipped_painter.dart`.
- **Needs:** one function from the bug fixes, `bezierDoubleAreaToOrigin`.
- **Take it alone:** `git cherry-pick 7352092`, then copy `bezierDoubleAreaToOrigin` from this version's `lib/src/auxiliary/mp_geometry_aux.dart` into the same file. With the bug fixes already in, nothing has to be copied.
- **With the new interfaces:** also take `d9dad77`, which adds the switch to them. Without it, they can only clip with the W key.
- **Tests:** `t4278`, and additions to `t3743`.
- **Risk:** low while it is off. Very large scraps may draw more slowly with it on.

### Wall warnings

- **What:** while you draw, orange rings mark where walls cross, where they leave a gap of up to 25 cm, and where the straight line with which Therion closes an opening goes through a wall. Thin dashed lines mark the other openings. A count goes from one warning to the next.
- **Where:** branch `claude/project-thread-ptjg9g`, commit `3d2503a`. The checks are in `lib/src/auxiliary/mp_wall_check_aux.dart`.
- **Needs:** nothing else. It has its own copy of the outline code of the clipping.
- **Take it alone:** `git cherry-pick 3d2503a`.
- **With the clipping:** five files conflict. Take `mp_scrap_outline_aux.dart` from the wall warnings and `mp_geometry_aux.dart` from the clipping. Keep both sides in the changelog and in the Portuguese page of shortcuts. In `t4189`, the W key becomes `[_none, _shift]`.
- **With the new interfaces:** also take `09e0b7a`, which shows the count over the drawing and says there what each warning is. Without it, the rings show but the count does not. That commit also changes the lines added by `d9dad77`, the clipping switch, so take that one first.
- **Tests:** `t4310` and `t4311`.
- **Risk:** it is on by default, so every user sees it.

### Repeated IDs

- **What:** a drawing that uses an ID twice was refused, except as text. Now it opens with a banner. _Fix repeated IDs…_ suggests new IDs and changes them in one undo step.
- **Where:** branch `claude/project-thread-ldy37g`, commits `a685a3b` and `540e77d`. The core is in `lib/src/elements/th2_file.dart`, which now keeps every element that has an ID.
- **Needs:** nothing else.
- **Take it alone:** `git cherry-pick a685a3b 540e77d`.
- **With the bug fixes:** one conflict, in `getNewTHID` of `th2_file.dart`: keep the side that uses `_mpIDsByTHID`.
- **Tests:** `t4330`.
- **Risk:** 22 existing tests used a repeated ID as an example of a broken file, and now use another kind of error. Refusing these files was on purpose in Mapiah, so its author has to agree. Its texts are not in French yet, so French users see them in English.

### Neighboring scraps

- **What:** the scraps around the active one are drawn faded around it, also those in other files of the project, joined as they will be on the map. The active scrap stays as it is drawn.
- **Where:** branch `claude/project-thread-nc4ief`, commits `447e0a8` and `7f39093`. The new code is all in `lib/src/neighboring_scraps/`, with small additions to 13 existing files.
- **Needs:** nothing else.
- **Take it alone:** `git cherry-pick 447e0a8 7f39093`.
- **With the other parts:** where two parts add a setting, a text or a help section at the same place, keep both and run `flutter gen-l10n`. With the new interfaces, `mp_line_painting_mixin.dart` needs both conditions for the line points.
- **With the new interfaces:** the switch was added in the merge `2f6b221` itself, so it can't be cherry-picked. Copy the parts named `neighboringScraps` from `mp_style_commands.dart` and `mp_style_options_panel.dart`.
- **Tests:** `t4950` and `t4951`, which compare with maps exported by Therion.
- **Risk:** low while it is off. Extra points that give the width of a passage aren't used, and neither is the magnetic declination by date. Clipping doesn't cut the neighboring scraps.

### Workbench and Sketchbook

- **What:** two more arrangements of the window. Workbench has panels beside the drawing, for computers. Sketchbook has big buttons at the edges, for tablets and phones. Both have symbols chosen by picture, a search for symbols and commands, zoom with two fingers, option windows that fit a finger, buttons of adjustable size and a left-handed mode. The original window is called Classic and stays the default. A third one, Radial, is in the code but is not offered.
- **Where:** branch `interface-styles`, commits `bdd91dd`, `123ba4a`, `736b193` and `0927d54`. The new code is in its own folder, `lib/src/interface_styles/`. It is connected to the original code in 28 other files of `lib/src/`, mostly with a check of `MPInterfaceStyles.isClassic` that leaves the original path as it was.
- **Needs:** nothing else from this version.
- **Take it alone:** `git merge edits/interface-styles`.
- **Without the browser demo:** see [Browser demo](#browser-demo).
- **Only one of the two:** Sketchbook uses some of Workbench's code, and both share the rest of the folder, so there is little to gain in removing one. To hide one, give it `isOffered: false` in `mp_interface_styles.dart`, as Radial has.
- **Tests:** `t4900` and `t4901`.
- **Risk:** it was tested on simulated screens and in a Linux window, not on a real phone, tablet, pen, Windows or Mac. No native speaker has checked its French and Portuguese texts. The help pages don't describe it yet.

These pieces of it can be taken with little else:

| Piece | Files | What it takes |
|---|---|---|
| Symbols while drawing | `mp_live_stroke_painter.dart` | A ready patch: see the next section |
| Two-finger zoom, and a pen that draws while fingers move the page | `mp_canvas_gestures.dart`, and its use in `mp_listener_widget.dart` | Replace its two settings from `mp_interface_styles.dart` (not tried) |
| Option windows for fingers | `mp_styled_option_window.dart`, and the option widgets | Replace the checks of `isClassic` with one for touch (not tried) |

### Symbols while drawing

- **What:** while a line is drawn, it already has its color, ticks or blocks, instead of a plain stroke. In this version it is only in the new interfaces.
- **Take it alone:** `git apply` the patch [live-symbols-only.patch](parts/live-symbols-only.patch), which turns it on in the original window. It adds one file and changes two.
- **Needs:** nothing else.
- **Tests:** the existing tests for drawing lines pass (`t3000` and `t3771` to `t3776`). It has no test of its own.
- **Risk:** low. It only changes how an unfinished line looks.

### First-run tutorial

- **What:** a card over the drawing teaches moving and zooming, drawing a line, placing a symbol, selecting, undoing and where the rest is. A step ends when the user does it. It starts the first time Workbench or Sketchbook opens, and again from the View panel.
- **Where:** branch `claude/feature-tutorial`, commits `c9fa409` and `c0e347b`, mostly in `lib/src/interface_styles/mp_guide.dart`.
- **Needs:** Workbench and Sketchbook. The original window doesn't show it.
- **Take it alone:** after the new interfaces, cherry-pick both commits. They were written on top of this version, so conflicts with the switches for clipping, wall warnings and neighboring scraps are possible (not tried).
- **Tests:** `t4902`.
- **Risk:** low. It interrupts nobody in the original window.

### Tidy freehand lines

- **What:** while the freehand tool is in use, a bar at the bottom of the drawing offers _As drawn_, _Smooth_ and _Straight_. _Smooth_ takes the tremor out and keeps the corners. _Straight_ leaves only straight pieces. The ends of the line stay where they were drawn. Another choice also changes the line just drawn, in the same undo step, until something else changes.
- **Where:** branch `claude/project-thread-zri7hw`, commits `daef2b0` (the bar) and `983e981`. The code is in `lib/src/quick_drawing/`.
- **Needs:** nothing else.
- **Take it alone:** `git cherry-pick daef2b0 983e981`, then `e494361`, which changes the line just drawn. Its one conflict is `mp_style_commands.dart`, which the original doesn't have: leave it out with `git rm`.
- **With the new interfaces:** also take the parts of `dca4319` named `lineFinish` or `MPLineFinishBar`.
- **Tests:** `t4960`.
- **Risk:** low. _As drawn_, the way Mapiah worked, is what users get until they choose another. How much it smooths depends on the zoom, not on the scale of the scrap.

### Saved symbols

- **What:** _Save symbol_ keeps the type and the options of the selected point, line or area. _Saved symbols_ lists them, up to 24, and draws more like them. In the new interfaces they are also in the strip of favorites and in the symbol browser.
- **Where:** branch `claude/project-thread-zri7hw`, commits `02a085e` and `8ceaa22`.
- **Needs:** nothing else.
- **Take it alone:** `git apply` the patch [saved-symbols-only.patch](parts/saved-symbols-only.patch). If the tidy lines were taken first, `git cherry-pick 02a085e 8ceaa22` does it.
- **With the new interfaces:** also take the parts of `dca4319` named `saved`.
- **Tests:** `t4961`.
- **Risk:** low. What belongs to one element, such as its ID, its scrap or the name of a station, isn't saved, and neither are the free `-attr` options.

### Scatter brush

- **What:** _Brush_, in the bar of the point tool, scatters the symbol along a stroke. The bar sets the width, how close the symbols are, and whether their sizes and directions vary. A stroke is one undo step.
- **Where:** branch `claude/project-thread-zri7hw`, commits `daef2b0` (the bar), `99d2e53`, `f311831` and `c243a1e`.
- **Needs:** nothing else.
- **Take it alone:** `git apply` the patch [scatter-brush-only.patch](parts/scatter-brush-only.patch). It leaves out the one test that uses saved symbols. If the other two were taken first, `git cherry-pick 99d2e53 f311831 c243a1e` does it.
- **With the new interfaces:** also take the parts of `dca4319` named `brush`. In `mp_canvas_gestures.dart`, they let a second finger zoom instead of scattering.
- **Tests:** `t4962`.
- **Risk:** each block is a point of its own in the file, so a big stroke makes the file longer (at most 600 per stroke). Symbols keep their size on the screen, so the same stroke puts more of them in a place when zoomed in.

### Measuring

- **What:** drag, or mark one place after another, to read distances and bearings in a plan, and slopes in an elevation. It never changes the drawing.
- **Where:** branch `claude/project-thread-znthyc`, commits `e93a950` and `e45dfd3`. The code is in `lib/src/measuring/`.
- **Needs:** nothing else.
- **Take it alone:** `git cherry-pick e93a950 e45dfd3`. Its test is called `t4960` there and `t4964` in this version.
- **With the new interfaces:** also take the measuring parts of `13b311f`.
- **Tests:** `t4964`.
- **Risk:** low. Without a scrap scale, the lengths have no real unit. Bearings take north as up when the scale doesn't turn the drawing.

### Scrap totals

- **What:** a card over the drawing shows the floor area inside the walls, the wall length, the stations and the number of elements of the active scrap.
- **Where:** branch `claude/project-thread-znthyc`, commit `c28fbd5`. The code is in `lib/src/scrap_totals/`.
- **Needs:** the outline of the wall warnings, `mp_scrap_outline_aux.dart`. It doesn't need the measuring tool.
- **Take it alone:** `git cherry-pick 3d2503a c28fbd5`. As the measuring commits come before it on its branch, small conflicts in the settings, texts and help are possible: keep both sides (not tried).
- **With the new interfaces:** also take the totals parts of `13b311f`.
- **Tests:** `t4965`, called `t4961` on its branch.
- **Risk:** low while it is off. Without a scrap scale, the totals have no real unit.

### Suggested walls

- **What:** the left, right, up and down distances and the splay shots of the survey give a dashed draft of the walls. Accepting it adds normal `wall` lines in one undo step.
- **Where:** branch `claude/project-thread-znthyc`, commit `f13ac71`.
- **Needs:** the neighboring scraps, whose reading of the survey it extends.
- **Take it alone:** take the neighboring scraps, then `git cherry-pick f13ac71`. It was written on top of this version, so conflicts are possible (not tried).
- **With the new interfaces:** also take `eb4e934`, which adds sample files to the browser demo as well.
- **Tests:** `t4970`.
- **Risk:** it is only a draft, to be corrected by hand. A distance given once for a shot counts for its first station. It adds its walls over existing ones, after a warning.

### Dark theme

- **What:** a setting for light, dark, or as the device. The drawing turns dark too, unless another setting keeps it white.
- **Where:** branch `claude/project-thread-wnviym`, commit `a102be2`, and `c4cdce9` of `claude/feature-demo` for the windows over the drawing. The code is in `lib/src/dark_theme/`.
- **Needs:** it was written on this version, so its changes to the new interfaces have to be left out when they aren't there.
- **Take it alone:** not tried. The core is the color filter `MPDarkTheme.drawing` and the `themeMode` of `mp_material_app_widget.dart`.
- **Tests:** `t4920`. One expectation changed in each of `t3952` and `t4251`: the drawing is now always painted on white, and the filter turns it dark.
- **Risk:** any new part of the drawing has to be painted in light colors and inside the filter.

### Picture export

- **What:** _Export as picture_ saves the whole drawing or one scrap, in three sizes, with a caption and the scale.
- **Where:** branch `claude/project-thread-wnviym`, commit `a349cc7`. The code is in `lib/src/picture_export/`.
- **Needs:** it was written on top of the dark theme and this version. It adds the package `web`, only for saving in a browser.
- **Take it alone:** not tried.
- **Tests:** `t4921`.
- **Risk:** low. Scraps are drawn as in the file, not joined as Therion does.

### Comparing versions

- **What:** _Compare with an earlier version_ shows the drawing and its last saved version, or another `.th2` file, side by side or one over the other. What was added, removed and changed is marked, and arrows go from one change to the next.
- **Where:** branch `claude/project-thread-wnviym`, commit `a9d564d`. The code is in `lib/src/drawing_comparison/`, with a menu entry in `mp_workspace_window_widget.dart`.
- **Needs:** `MPDrawingCopy` from the picture export, and `MPDarkTheme` from the dark theme.
- **Take it alone:** not tried. Take the three commits of that branch together.
- **Tests:** `t4922`.
- **Risk:** low, since it only reads. An element that changed a lot can show as one removed and one added. Changes to a scrap's own options, to images and to comments aren't shown.

### Browser demo

- **What:** a web page that opens Mapiah with a sample drawing. Changes are lost when it closes.
- **Where:** `web/`, `assets/demo/`, `lib/main_demo.dart`, `lib/main_demo_features.dart` (the card that leads through the new features) and `lib/src/multi_window/mp_multi_window_main_web.dart`, with the changes to `lib/main.dart`, `pubspec.yaml` and `pubspec.lock`.
- **Leave it out:** after merging `interface-styles`, delete those files and restore the three changed ones from the original. The new interfaces work without it.

  ```bash
  git rm -r --ignore-unmatch web assets/demo lib/main_demo.dart lib/main_demo_features.dart lib/src/multi_window/mp_multi_window_main_web.dart
  git checkout e85ca82 -- lib/main.dart pubspec.yaml pubspec.lock
  ```

- **Side effect:** it adds the Roboto font and the sample drawing to every build of the app.

## How the parts meet

- The three branches merged without conflicts, in `117f9ab`.
- One gap showed up: on a touch screen the new interfaces had no way to turn on clipping. `d9dad77` adds a switch and a search entry.
- The wall warnings and the repeated IDs were merged after that, with the conflicts described in their sections.
- Clipping (W) and the wall warnings (Shift+W) work at the same time and share one outline.
- The new interfaces got a button for the wall warnings, in `09e0b7a`. The banner about repeated IDs needed no change in them.
- Tidy lines, saved symbols and the brush were added to the new interfaces in `dca4319`, with `t4963`. Taken one after the other, in the order of their sections, they don't conflict.
- The scrap totals and the choices of the drawing tools share the bottom of the page. On a phone the card covered the choices, so in the new interfaces they now sit one above the other (`ee829e5`, with a test in `t4900`).
- The tutorial's card moves to the bottom while the measuring or the suggested walls have a card at the top, and to the side on a phone held sideways (`mp_guide.dart`).
- Measuring and the suggested walls use the same place for their cards, so starting one closes the other (`f59c445`).
- In Radial, which is not offered, the top bar can cover the banner about repeated IDs.
- The original branches stay as they are, so each part can still be taken from them.

## Checks of the combined version

2026-12-29, with Flutter 3.50.4 on Linux:

- At `2eb354c`, with every part in, the whole suite of 6,566 tests ran. Only `t3980` failed, because it ran as root: without root's file privileges it passes.
- An earlier run found that a subtype could move when a line repeats its first point. `2f87424` fixes it, with a test in `t4272`.
- The Linux release build of `250f3e0` was opened in a window. The later fixes were not tried there. These worked: changing the style, clipping, drawing and tidying a line, undo, the wall warnings, the dialog for repeated IDs, the neighboring scraps, measuring, the totals, the brush, the dark theme, comparing with the saved version, and the picture export up to its _Save_ button. _Suggest walls_ was seen only with a survey that has no passage distances, where it says so.
- It was not run on Windows, macOS or Android.
- Known and not fixed: with another random seed, `t4269` finds that a station name with a quote that is never closed loses a space when it is saved twice.

## Keeping this document up to date

For each new feature, add:

1. a row in the table of _In short_;
2. a section with **What**, **Where**, **Needs**, **Take it alone**, **Tests** and **Risk**;
3. anything it changes in another part, under _How the parts meet_.

Try _Take it alone_ on the original Mapiah before writing it down. When this version is brought up to date with the original, change the commit at the top and check the commands again.
