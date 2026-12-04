# Handoff: the guided tour

For a Claude Code session on a computer with MATLAB. The tour was written in a
cloud session without MATLAB: Octave checked that every file parses and ran the
tour definitions, the node lookup and the workspace setup, and jsdom ran the
ribbon outline. **Nothing of it has run in MATLAB yet.** That is the job.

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
| `src/Demo/AlakazamTour.m` | The window; `doStep`, `isDone`, `perform`, `findNode`. |
| `src/Demo/prepareDemoWorkspace.m` | Data check, download question, scratch workspace. |
| `src/@Alakazam/onTour.m`, `startTour.m`, `startAlakazamTour.m` | Entry points. |
| `src/AlakazamRibbon.m` (`highlight`), `src/AlakazamRibbon.html` (`alzHighlight`) | The outline. |
| `src/@WorkSpace/load.m` | `load(file)` opens a workspace without the picker. |
| `src/Support/readTemplateFile.m` | Template reader shared with Apply Template. |

DEVELOPER.md, *The guided tour*, has the design; the manual's Getting started,
*Or let Alakazam show you*, the user's view.

## Do, in this order

1. `git pull origin Development`, MATLAB in the repository root.
2. The tests, then fix what fails:
   ```matlab
   runtests(["tests/DemoToursTest.m", "tests/AlakazamTourTest.m", ...
             "tests/PrepareDemoWorkspaceTest.m", "tests/RibbonHighlightTest.m"])
   ```
   and `npm test` in `src/webtree` (Node; it runs `test_ribbon.mjs` too).
3. `startAlakazamTour` and walk all 13 steps with Next. At each, check:
   - the text is shown, whole, before the step's dialog opens, and fits the
     window without scrolling (`AlakazamTour.build`, 400 x 520 px);
   - the outlined ribbon button is the step's (and on the right tab);
   - the dialog shows the chapter's settings (Filter 0.1 Hz high-pass,
     DefineBins the BDF bins and -200 to 800 ms, Baseline -200 to 0,
     ArtefactDetect +/-100 uV, ERP Measure two windows at CPz);
   - after OK the node appears where the next step expects it;
   - the N400 step shows CPz; ERP Measure gives -7.05 uV on bin 5;
   - the tour window does not hide the dialog it is waiting on
     (`WindowStyle 'alwaysontop'`), and its buttons come back after a dialog.
4. Cancel a dialog once, press Next: the window should say which node is
   missing and to go Back and press Next. Do a step by hand before Next: the
   tour should show it, with its "done already" note, not make a second one.
5. `startAlakazamTour('chapter3')`: template, check one (-5.90 uV), Apply to
   All (confirm if asked), Define Grand Average, ERP & Report (needs Quarto and
   R), the last two steps only outline.
6. From a normal session, the **Tour** button: the choice dialog, the download
   question when `Data/Luck` is absent, and the workspace switch.

## Watch for

- `sendEventToHTMLSource` (the outline) needs R2023a or later; older MATLAB
  silently shows no outline.
- A button in a group's overflow: the group title is outlined, not the button
  in the opened list.
- `doStep` stores the template's settings with `TransformSettings.set` before
  pressing the button; a dialog that seeds from elsewhere would ignore them.
- `onApplyToAllRawFiles` and `onExportMeasurements` may ask their own
  questions; the texts say "confirm it if asked".

## Still open

- A picture of the tour window for the manual: a `manualShots` entry and a
  figure in Getting started, once it looks right.
- Book section numbers in the step texts: the cloud session could not reach
  the LibreTexts site.

House rules: no em dashes and no " -- " in anything a user reads
(`DemoToursTest` checks the tours); icons are SVG; documented code; tests
seen to fail before they are trusted (DEVELOPER.md, *Testing*).
