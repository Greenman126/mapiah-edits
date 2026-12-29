<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (C) 2023- Mapiah Ltda -->
# How this version differs from Mapiah

This is a running document. Every feature added to this version gets a row in the table below and a section under _The parts, one by one_, in the same change.

- **Compared with:** [rsevero/mapiah](https://github.com/rsevero/mapiah), `main`, at commit `e85ca82` (2.0.0, not yet released). Later changes there are not compared.
- **This version:** branch `claude/project-thread-rbjdbk` of `Greenman126/mapiah-edits`.
- **Last updated:** 2026-12-29.

## In short

Files stay normal Therion files, and a user who changes no setting still gets the original window. What differs:

| Part | What the user notices | On by default | Can be taken alone |
|---|---|---|---|
| [Bug fixes](#bug-fixes) | 41 crashes, freezes and damaged files are gone | Yes | Yes |
| [Better line simplification](#better-line-simplification) | _Simplify lines_ removes more points and keeps to its error limit | Yes | Yes |
| [Faster editing](#faster-editing) | Long lines and big selections no longer lag | Yes | Yes, in two steps |
| [Clipping at the walls](#clipping-at-the-walls) | What crosses the walls is cut off, as on Therion's map | No: key W, or a switch | Yes, with one function added |
| [Workbench and Sketchbook](#workbench-and-sketchbook) | Two new interfaces, for computers and for tablets and phones | No: chosen in the top bar | Yes, as a block |
| [Symbols while drawing](#symbols-while-drawing) | A line shows its real symbol while it is being drawn | Only in the new interfaces | Yes: a patch of 3 files |
| [Browser demo](#browser-demo) | Mapiah can be tried in a web page | Not part of the app | Goes with the new interfaces |

Planned, each on a branch of its own, and not in this version yet: showing neighboring scraps, warnings about unclosed or self-crossing walls, and opening files that use an ID twice.

## Which parts to offer first

From the easiest to accept to the hardest:

1. **Bug fixes.** They change no feature, and each bug has a test.
2. **Symbols while drawing.** Small, and visible at once.
3. **Clipping at the walls.** Off by default, so nobody is surprised.
4. **Better line simplification.** It changes results that existing tests expected, so it needs a look at real drawings.
5. **Faster editing.** No visible change except speed, but it touches how undo works.
6. **Workbench and Sketchbook.** The largest part, and a matter of taste. It is best discussed with Mapiah's author before offering it.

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

### Browser demo

- **What:** a web page that opens Mapiah with a sample drawing. Changes are lost when it closes.
- **Where:** `web/`, `assets/demo/`, `lib/main_demo.dart` and `lib/src/multi_window/mp_multi_window_main_web.dart`, with the changes to `lib/main.dart`, `pubspec.yaml` and `pubspec.lock`.
- **Leave it out:** after merging `interface-styles`, delete those files and restore the three changed ones from the original. The new interfaces work without it.

  ```bash
  git rm -r web assets/demo lib/main_demo.dart lib/src/multi_window/mp_multi_window_main_web.dart
  git checkout e85ca82 -- lib/main.dart pubspec.yaml pubspec.lock
  ```

- **Side effect:** it adds the Roboto font and the sample drawing to every build of the app.

## How the parts meet

- The three branches merged without conflicts, in `117f9ab`.
- One gap showed up: on a touch screen the new interfaces had no way to turn on clipping. `d9dad77` adds a switch and a search entry.
- The original branches `opt/deep-audit`, `feature/clip-at-walls` and `interface-styles` stay as they are, so each part can still be taken from them.

## Checks of the combined version

2026-12-29, at `d9dad77`, with Flutter 3.50.4 on Linux:

- `flutter analyze` found no issues.
- All 6,268 tests pass. `t3980` fails when run as root, so it was run again without root's file privileges and passed.
- The Linux release build was opened in a window. Changing the style, clipping, drawing a line and undoing it worked.
- It was not run on Windows, macOS or Android.

## Keeping this document up to date

For each new feature, add:

1. a row in the table of _In short_;
2. a section with **What**, **Where**, **Needs**, **Take it alone**, **Tests** and **Risk**;
3. anything it changes in another part, under _How the parts meet_.

Try _Take it alone_ on the original Mapiah before writing it down. When this version is brought up to date with the original, change the commit at the top and check the commands again.
