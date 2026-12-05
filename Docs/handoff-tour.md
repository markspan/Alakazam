# Handoff: the guided tour

For a Claude Code session on a computer with MATLAB. The tour was written in a
cloud session without MATLAB; a second session (2026-12-04, MATLAB R2026a on
Windows, a 1920 x 1080 screen) ran the tests and walked both tours in the
application, from a script that presses each dialog's button from a timer and
photographs the screen at every step. What that session found and fixed is
under *Done*. **What is left needs a person at the screen**: the steps a
script cannot press (an in-window confirmation, a native Save dialog) and the
Tour button's own questions.

## What it is

**Tour** (Alakazam tab, Help group) or `startAlakazamTour` at the repository
root opens a small window beside the main one that reads a chapter of Luck's
*Applied ERP Data Analysis* alongside the application. Each step says what the
chapter does, how Alakazam does it and where they differ, and outlines its
ribbon button. **Next** goes to the next step and does it in the main window
(a dialog opens with the chapter's settings, for the user to OK); a step
already done by hand is shown, not done again. **Back** does nothing but go
back. Two tours: `chapter2` (one participant, 13 steps) and `chapter3` (ten
participants, 9 steps). Each runs in a fresh scratch workspace under
`tempdir/alakazam-tour/<id>`, on copies of `Data/Luck/ch2` or `ch3`, which are
downloaded (after asking) when missing.

| File | Role |
|---|---|
| `src/Demo/demoTours.m` | The tours as data: text, highlighted button, what Next does (`does`). |
| `src/Demo/AlakazamTour.m` | The window; `doStep`, `isDone`, `perform`, `findNode`, `howToRedo`, `followMainWindow`. |
| `src/Demo/AlakazamTour.html` | The window's page, in the manual's look, with the guide; tested by `src/webtree/test_tour.mjs`. |
| `src/Demo/prepareDemoWorkspace.m` | Data check, download question, scratch workspace. |
| `src/@Alakazam/onTour.m`, `startTour.m`, `startAlakazamTour.m` | Entry points. |
| `src/AlakazamRibbon.m` (`highlight`), `src/AlakazamRibbon.html` (`alzHighlight`) | The outline. |
| `src/@Alakazam/onRibbonWidthMeasured.m` | Widens the main window, then moves the tour along. |
| `src/@WorkSpace/load.m` | `load(file)` opens a workspace without the picker. |
| `src/Support/readTemplateFile.m` | Template reader shared with Apply Template. |

DEVELOPER.md, *The guided tour*, has the design; the manual's Getting started,
*Or let Alakazam show you*, the user's view.

## Done (2026-12-04)

- The tests pass: `DemoToursTest`, `AlakazamTourTest`,
  `PrepareDemoWorkspaceTest`, `RibbonHighlightTest`,
  `AlakazamSettingsDefaultsTest` (38), and `npm test` in `src/webtree`
  (`test_node`, `test_ribbon`, `test_tour`).
- **Chapter 2, all 13 steps, in the application.** Each step's text shows
  before its dialog opens and fits the window; the outline is on the step's
  button, on the right tab; the dialogs hold the chapter's settings (Filter
  0.1 Hz high-pass; DefineBins the BDF bins, -200 to 800 ms; Baseline -200 to
  0; ArtefactDetect +/-100 uV; ERP Measure two windows at CPz); every node
  lands where the next step looks for it; the N400 step shows CPz; ERP
  Measure gives -7.052 uV on bin 5. The tour's buttons are off while a dialog
  is open and back after it.
- **Chapter 3, steps 1 to 3**: the template makes the whole branch on
  recording 1, and the average opens.
- **Cancel and done by hand, in the application**: cancelling the Filter
  dialog, then following what the window says, does the step; DefineBins
  done by hand before Next is shown with the "done already" note, and no
  second node is made.
- **Fixed: the window sat over the middle of the main window.**
  `startAlakazamTour` opens the tour before the ribbon widens the main window
  to fit (1280 to about 1745 px here), so the tour was placed against the old
  right edge. It covered the right of the Filter and ERP Measure dialogs (the
  Measure dialog's Channels column and half its OK button), 300 to 600 ms of
  the N400 plot, and the scalp map. `onRibbonWidthMeasured` now calls
  `AlakazamTour.followMainWindow`, which moves it to the new edge unless the
  user has moved it.
- **Fixed: the advice after a cancelled step was wrong.** "Go Back to that
  step and press Next" did the step after it, since Next does the next step.
  The window now names the step to go Back to (`howToRedo`), and a step
  whose dialog was closed without OK says at once: Back, then Next. The
  grand-average step's message had the same fault and the same fix.
- **Fixed in the texts**: the Grand Average dialog's button is Compute, not
  OK; Apply to All always asks (press Apply); ERP & Report asks first where
  to save the CSV; the scalp step names the bin as the Bin menu lists it
  (N400, bin 5).
- **The window is now a page in the manual's look** (`AlakazamTour.html`,
  420 x 580 px): the step numbered as a section, the texts marked up as the
  manual is (buttons bold, files as code, the book in italic), notes as
  callouts. A small guide, an electrode in a wizard's hat, reacts to the
  tour; **Show the guide** (Settings, Graphics) or its own button hides it.
  Chapter 2 walked again in the application with it: all 13 steps, -7.052
  uV. Next and Back pressed while a dialog is open do nothing.

## Still to do, on screen

The scripted walks ran under `matlab -batch`, which refuses blocking dialogs.
Start MATLAB normally (or `matlab -nodesktop -r "startAlakazamTour('chapter3')"`)
and click:

1. `startAlakazamTour('chapter3')`, steps 4 to 9. Apply to All asks to apply
   "Filter" to the 9 other recordings: Apply. Define Grand Average: check the
   candidate list holds the ten Average nodes (not Measure or Scalp nodes),
   then Compute. ERP & Report: the Save dialog, then the report; it renders
   only with Quarto and R (R 4.5.1 is installed here; `quarto` was not on the
   PATH). Check the "-5.90 uV" in step 3's text against the Measure node of
   recording 1. Steps 8 and 9 only outline.
2. From a normal session, the **Tour** button: the choice dialog, the
   workspace switch, and the download question with `Data/Luck` absent (move
   it aside; do not delete it).
3. Read each chapter 3 step's text once the window is at the right edge, as
   for chapter 2, and watch the guide through steps 4 to 7: waiting while
   Apply to All and the Save dialog run, puzzled if one is cancelled.

## Watch for

- `sendEventToHTMLSource` (the outline) needs R2023a or later; older MATLAB
  silently shows no outline.
- A button in a group's overflow: the group title is outlined, not the button
  in the opened list.
- `doStep` stores the template's settings with `TransformSettings.set` before
  pressing the button; all five dialogs the tours open read them there.
- At the right edge, on step 10 (the N400 at CPz) the tour window covers the
  bin tick boxes and the Difference button that the step mentions. The user
  can move it, and it then stays where they put it. On a screen narrower than
  about 1700 px the wide dialogs (Filter, ERP Measure) will meet it again.
- `alwaysontop` keeps the window above every application, the reader's copy
  of the book included.
- List events (chapter 2, step 3) is a small legacy `msgbox` that opens
  mid-screen, partly under the tour window.
- Once, a dialog opened a few seconds after the same dialog was cancelled
  printed a MATLAB-internal "Invalid or deleted object" from a uitable
  callback; the step worked. It did not happen again.

## Still open

- A picture of the tour window for the manual: a `manualShots` entry and a
  figure in Getting started, once it looks right.
- Book section numbers in the step texts: the cloud session could not reach
  the LibreTexts site.

House rules: no em dashes and no " -- " in anything a user reads
(`DemoToursTest` checks the tours); icons are SVG; documented code; tests
seen to fail before they are trusted (DEVELOPER.md, *Testing*).
