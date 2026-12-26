# Changelog

What changed in each release, newest first. Releases are tagged on the
Development branch; the version running is shown in the main window's title
bar. Dates are those of the tag.

## Unreleased

### Licence

- **Alakazam is now licensed under the GNU GPL, version 2 only**
  (`LICENSE`), no longer version 3. Three files are the exception and stay
  under GPL-3.0-or-later, as ports of FieldTrip's GPL-3.0-or-later
  `private/tfcestat.m`: the compiled TFCE kernel `src/mex/alakazam_tfce.c`
  and `TransTools.TfceEdges` / `TransTools.TfceScore`. Each says so in its
  header, and the GPL v3 text they need is in
  `LICENSES/GPL-3.0-or-later.txt`. The bundled brain mesh and the 10-5
  electrode template keep their own licence (GPLv3). The readme's Licence
  section lists every exception.

### Added

- **The guided tours let you choose the filter.** Both tours ask, before the
  high-pass, whether to filter with Alakazam's own **Filter** or with
  **Butterworth**, ERPLAB's filter, the one the book uses. Butterworth is a
  plugin: the tour opens **Install plugins** on it, with **Install** ready
  and pointed at, and then filters with the preset Zhang, Garrett and Luck
  (2024) recommend for the N400 as the tours measure it (0.2 to 10 Hz, 12 dB
  per octave). The steps after it follow the choice, and so do the numbers
  they quote; **Back** to the choice tries the other. Two new library
  templates, the chapter 2 and 3 pipelines with that filter, are what the
  tours apply. **Install plugins** can now open on one plugin.
- **Spectral Measure has a Boxcar taper: no taper at all.** Hann counts the
  middle of each epoch most and its ends hardly at all, which over a long
  epoch changes what is measured: on GradCPT the RIFT difference between on-
  and off-task in the 5 s before each probe was half as large with Hann (p =
  .136 against .010 with the boxcar). For a tag with a whole number of cycles
  in the epoch the boxcar needs no taper. Those two p values were measured
  with one lag read from all the trials, as the GradCPT scripts do it; see the
  next entry. The report names the taper. A boxcar row whose frequency does
  not fit the epoch a whole number of times is warned about, as it leaks.
- **Spectral Measure reports the in-phase amplitude to the reference.**
  Coherence, ITC and evoked power rise as the trials fall, so a bin of 18
  trials cannot be compared with one of 1269 on them. The in-phase amplitude
  turns each trial by the reference's phase in that trial and projects it on
  the channel's own lag behind the reference: activity that does not follow
  the reference averages to zero, whatever the number of trials, and a value
  is in µV. Each channel's lag comes from every trial, or from the bins named
  in **In-phase lag from bins**; a pool averages its members, each by its own
  lag. It is in the CSV as `in_phase_amplitude`, in the report with a
  paragraph on where the lag came from, and on the plot. It is the measure
  of the GradCPT scripts' `MEASURE = 'ipa'` with one difference: each trial is
  projected on the lag the *other* trials show, without the epochs that
  overlap it. A lag that a trial's own noise helped to set turns that noise
  into a response, and read a weak response high, by more the fewer the
  trials. The values are therefore close to the scripts' but not equal to
  them, and a node made before this change has to be recalculated: the report
  names the recordings that still hold the old values.
- **The photodiode keeps its own axis in the continuous view.** A channel
  called Photodiode, in any case, is no longer magnified with the EEG: its
  row spans **Photodiode y-axis range**, a new Graphics setting, in its own
  units, or at 0, the default, fits its own range over the recording. The
  view-on-screen baseline leaves it alone too, so its axis stays the same as
  you scroll, and an overlaid recording's photodiode is drawn on the same
  axis.
- **AutoICA removes more than eye components, and can decompose the EOG
  channels.** Each ICLabel class (muscle, heart, line noise, channel noise,
  other) has a threshold of its own beside the eye's; 1, the default, removes
  none. **Include EOG channels** decomposes LO1, IO1,
  VEOG and the like with the scalp channels, positioned from EEGLAB's
  cap385 template, and cleans them too: on one participant this took the
  blink component from an eye probability of 0.82 to 0.97 and 1.00. The
  number of components follows the data's rank, so average-referenced data
  get one fewer. Settings saved before run as they did.
- **Dialogs with a text to edit can be resized.** The MATLAB Code function,
  Derive Channels' statements and any other text area grow with the window.
- **DefineBins cuts a stretch into epochs: `every`.**
  `bin 1 "Rest" 150 every 2000 ms within [1000, 59000] ms` covers the minute
  after each `150` with epochs of the script's epoch length, a new one every
  2 s, so a resting block marked only at its start becomes many epochs, in
  the same dataset as the task's. Each piece is an ordinary trial of the bin
  and carries `segment` and `segmentOf`. See the bin language's §15.
- **MATLAB Code: a step that runs a function of your own.** It holds one
  MATLAB function, `function EEG = name(EEG)`, which gets the dataset and
  returns it changed, for what no other step does, such as copying a
  behavioural log onto the events for DefineBins to select on.
  `EEG.etc.alz.rawFile` is the recording each dataset came from, so a log
  named after its recording is found for every subject the step is applied
  to. It replays like any other step, Export as Code writes the function
  into the script, and an error is reported at its line. A function that
  arrives in a template, a workspace or a dragged node runs only after you
  have seen and approved it.
- **Spectral Measure measures bands, and finds each person's own alpha.** A
  row whose frequency is written `8 .. 12` is a band and reports its
  **induced power**: each trial's power spectral density, averaged over the
  trials and the band, so alpha and other rhythms not locked to the event are
  counted in full instead of averaged away. A fundamental can be read from
  the data: `let iaf = peak(7, 13, O1 O2 Oz)` is the dataset's alpha peak,
  the spectrum modelled as specparam (FOOOF) models it: Welch spectra within
  the epochs, a 1/f background fitted over 2 to 40 Hz, and the peaks above it
  as Gaussians (`cog()` gives the centre of gravity instead). A row
  `iaf-2 .. iaf+2` then follows it. A peak must stand at least 1.5 times above
  the background (`peak(7, 13, Oz, above 2)` to change that) and clear of the
  residual noise; without one, the middle of the range is used, with a
  warning, so a bump in the noise is not taken for alpha.
  `peak(7, 13, O1 O2 Oz, bins Rest)` reads it from the Rest bin's epochs only
  and places the band in every bin, so the frequency found at rest is used in
  the task, where alpha is weaker and its peak harder to find.
  **Apply to All** and templates find every subject's own frequency; it is
  printed, kept with the result, and is the band's centre in the CSV's
  `frequency_hz`. The report opens with a table of every recording's
  frequency, its peak's height above the background, and whether the middle
  of the range was used, and names the recordings that fell back.
- **A guide to installing Java, where MATLAB has none.** A clean
  installation of R2026a can come without Java, which parts of Alakazam and
  of EEGLAB need; MATLAB then stopped at the first of them with a message
  naming an add-on. `startAlakazam` now checks first and opens a short
  guide: **Install MATLAB Support for OpenJDK** fetches MathWorks' installer
  and opens it in MATLAB, the guide says what to press there, and that
  MATLAB needs a restart after. Without a network it opens the add-on's
  page in the browser instead. **Start without Java** opens Alakazam anyway.
- **The tour shows where to click.** An arrow glides to the step's button on
  the ribbon and clicks it before the tour presses it; in the step's dialog
  it taps **OK** (or **Compute**) while the dialog waits; on the scalp map
  it points at the **Bin** menu the step asks you to use. **Next** pulses
  when a step has been read for a while. In the **Data & Analyses** tree it
  taps the node a step works on and, for **List events**, **Apply
  Template...** and **Apply to All Raw Files...**, opens the node's menu and
  taps the item, before the tour does it. A message a step leaves open (the
  list of events, DefineBins' bins, Apply to All's "complete") gets the
  arrow on its **OK**.

### Changed

- **Export as Code writes per-channel settings as what the channels share,
  then the exceptions.** A per-channel Filter on 64 channels was 64 rows of
  ten settings each, in which the one channel filtered differently was hard
  to find. The script now sets what the channels share once, lists the
  channel labels, and then sets each channel that differs, under a comment
  with its label. Any list of rows in a step's options is written this way
  when that is clearly shorter, and evaluates to exactly the same options.
  The global high-pass, low-pass and notch, which Filter does not use when it
  filters per channel, are marked `% not used with these settings`.
- **List events, DefineBins' summary and Apply to All's messages open in a
  window of the application's own kind** (`infoDialog`), no longer the
  older message boxes: a long list of events scrolls, and **OK**, Return or
  Escape closes it.
- **The tours link to the book.** Each tour's first step links to its
  chapter of *Applied ERP Data Analysis* on LibreTexts, opened in your
  browser.
- **Results that come out differently after this release.** Recalculate these
  steps in an existing workspace; the entries under *Fixed* say why.
  Interpolate and SelectData after Average (these results were wrong),
  tapered Fourier spectra (amplitude, voltage and power; not PSD), Average
  where a combination bin has bins that share trials, in-phase amplitudes,
  the SNR of a low frequency in Spectral Measure where the epochs were not
  baselined, DefineBins on a recording with breaks, and cluster tests with
  ten subjects or fewer. Look again at ICA components that you removed because
  of their Dipole RV, and at source maps that were drawn from a stored source
  estimate.
- **Every message opens in one kind of window.** Some 50 places still showed
  MATLAB's older message, warning and question boxes beside the newer ones.
  They all use Alakazam's own window now: placed over the main window, with
  text that can be selected, **Enter** for the default button and **Escape**
  to cancel. A question can have more than three answers.
- **Cluster statistics decide for themselves whether to run in parallel.**
  **Parallel workers** starts at 0, automatic: every core for a run
  of more than two minutes, one for a shorter run. The dialog and the reports
  give the smallest p the test can reach with these subjects, and warn when no
  effect, however large, could be significant.
- **The ICA step's window shows the map and the tick.** The scalp map was some
  40 pixels wide, and the **Remove** column lay outside the window until you
  scrolled to it. The map is more than four times as wide now, the tick stands
  beside the label, and every column is in view.
- **SelectData offers no trials to select where there are none to choose
  from.** The **Trials** row is off for an average, and for a dataset with
  one trial.
- **A spectral report alone explains the spectral measures.** The notes on
  how coherence, in-phase amplitude, RESS and individual frequencies were
  computed also appeared in the ERP report of a dataset that held both.
- **The ribbon's second group is called Artefact Rejection / Reduction**, as
  its steps and the manual spell it. A plugin made for the old spelling goes
  in the same group.
- **For developers.** `generateQuartoReport` went from one long function to a
  short one and named parts (`reportContents`, `ReportSections.preamble`,
  `readersGuide`, `summarySection`), with the same report to the byte for 60
  test cases. `SpectralMeasure`, `InverseSolution`, `DefineBins`,
  `ComputeCoherenceTopography`, `deriveBinsFromEpochs`, the data-quality
  provenance rows, the view choice and the Measure dialog's checks were split
  the same way. Helpers that existed in several copies are in `TransTools`:
  `ChannelLabels`, `WindowOrEpoch`, `SubjectName`, `IsBoundary`. The tests no
  longer depend on what is on your saved MATLAB path: many classes did not add
  every folder they need, and `runAlakazamTests` now takes the folders of `src`
  off the path for the run, so that this shows. It also names the tests that
  were skipped, and no longer counts a test that stopped with an error as
  skipped as well as failed. Comments no longer retell old bugs, whose history
  is in this file, nor name functions that are gone. Each value of
  `DataFormat` and `DataType` has one spelling, the one that is stored.

### Fixed

- **Installing on macOS or Linux no longer needs Java.** AutoGEDAI's GEDAI
  install, EEGLAB's and the toolkits' installs found your home folder by
  asking Java whenever `USERPROFILE` (Windows' name for it) was not set, so
  on macOS and Linux, started with **Start without Java**, they stopped
  with an error. They now read `HOME` first, as the plugins and a
  workspace's home-relative folders already did, and all of them ask one
  function, `userHomeFolder`.
- **The data-quality report measures noise on the scalp channels.** The
  per-trial noise was the mean over every channel, and the noise map put
  every channel on one colour scale. A photodiode, whose units run to some
  10^5, or the eye channels then set both on their own, and every scalp
  channel came out the same colour. The noise map now shows the scalp EEG
  channels only and names the channels it left out. The per-trial noise,
  baseline outliers, the overview's median noise and SME, and the SME
  figures use the scalp channels too. Eye electrodes named by their position
  (LO1, IO2) count as eye channels. The quality CSV has a new
  `channel_group` column (EEG, EOG or OTHER).
- **Spectral Measure warns of unequal trial counts only where they matter.**
  A node of bands alone, such as alpha at each person's own frequency,
  printed that coherence and phase locking rise with fewer trials, though it
  measures neither: induced power averages each trial's own power, which the
  number of trials does not bias. The note now comes only with a single
  frequency, and with a reference channel it names the in-phase amplitude
  as the remedy beside Equalise trials.
- **Windows open with their title bar on the screen on scaled displays.**
  With a display scale set, as on most laptops (150% is common), Windows
  measured the screen in physical pixels and MATLAB placed windows in scaled
  ones, so a window fitted to 1920 x 1128 opened on a screen MATLAB knew as
  1280 x 800, with its title bar out of reach. Each monitor's usable area is
  now taken in MATLAB's pixels, per monitor, and every window Alakazam opens
  is placed through the same check (a test fails for one that is not).
- **Selecting a node while a template was being applied could stop with
  "Value must be a handle".** A tab replaced while its plot was being drawn
  is now left alone instead of being written to.
- **Interpolate, ReRef, SelectData and the channel positions work on an
  average.** Of an average with two or more bins, Interpolate kept only the
  first, and SelectData, given a time range, ran the bins together, both
  without a warning. ReRef asked an EEGLAB question whose default answer
  stopped the step. Every bin is now handled. Check any analysis that used
  Interpolate or SelectData after Average. The standard error of a channel
  that is rebuilt or re-referenced is left blank, since it cannot be worked
  out from an average; the noise covariance follows exactly. ICA steps refuse
  an average with an explanation.
- **The Dipole RV column of the ICA step is filled, and right.** In many
  set-ups the fit found neither FieldTrip nor its head model, and every
  component read "no fit". On MATLAB R2026a without the Optimization Toolbox
  many fits were lost at the last step. Where a value did appear, the
  electrodes had been turned by 90 degrees on the head: on EEGLAB's sample
  recording the values now differ by up to 11 percentage points. The dialog and
  the manual called "no fit" a strong sign that a component is not a brain
  source, and it never was one: if you removed a component for that reason,
  look at it again. FieldTrip now fits the dipoles itself, on the template head
  of the source estimates. A map that one dipole made leaves 0% over, and all
  32 components of the sample recording get a value. When nothing can be
  fitted, the column is blank and the dialog says why. This concerns every
  release since V0.4.3.4, which brought the column.
- **The ICA step shows the time course of components in short epochs.** With
  epochs shorter than ten seconds the plot stayed empty, with an index error as
  its title.
- **A stored source estimate is drawn at its own moment.** The 3D view and the
  report use the estimate that Source Estimate stored on a node when its
  settings fit. One stored for a time window, or at a lower rate than the data
  (200 Hz unless you change it), was read with the data's own sample numbers,
  and so showed another moment than the one it named. With Source Estimate's
  default settings this happened in the 3D view with **Signed** ticked, on data
  recorded at 400 Hz or more. Both now use a stored estimate only when it holds
  the whole epoch at the data's own rate, and compute it otherwise. The maps
  were wrong since V0.4.3.4. On a dataset with several stored estimates, Source
  Regions could also take another one than it had just made; it takes the right
  one now.
- **The manual says how the scalp maps are interpolated.** It named spherical
  splines, for the scalp map and for the scalp values on the 3D brain. The map
  is a biharmonic spline on the flat head, as in EEGLAB's `topoplot`, and the
  brain's surface weights the electrodes by distance. It also said that sLORETA
  and eLORETA work from the data's covariance, where their filters follow from
  the leadfield and the regularisation alone. The maps themselves have not
  changed, but a methods section may have copied the text.
- **An export says what it had to leave out.** When the source estimates, the
  grand averages' waveforms, the scores of single trials, the spectra or the
  coherence over time failed, their part of the report was missing without a
  word, and so was a recording that the data-quality report could not
  describe. The message that closes the export now names each, with the reason,
  and the data-quality report does too.
- **Results stay in a workspace that was copied or moved.** After switching to
  another dataset by its tab, a step saved its result beside the place the
  dataset had before the move, so it was missing when the workspace was opened
  again, or could not be saved at all. A dataset whose file is gone is now
  reported when you switch to it; the one before it used to stay active without
  a word.
- **Epochs that cross a break in the recording are left empty.** At a
  boundary event the samples on either side were not recorded next to each
  other, and the step between them was averaged as brain signal. DefineBins
  now leaves such an epoch empty, as a rejected trial is, by the rule
  EEGLAB's `pop_epoch` uses, and says how many there were. The data-quality
  report and the FieldTrip script count them apart from rejected trials.
- **Cluster tests with few subjects gave p values that were too low.** With
  ten subjects or fewer within subjects, or small groups, every relabelling is
  tried, and the observed one was not counted among them. The largest effect
  got p = 0, and five subjects, whose smallest possible p is .0625, could be
  called significant. It is counted now, as it already was for random draws.
- **Fourier's taper correction no longer depends on the data.** The factor was
  worked out from each segment's own samples, over all channels together, so
  a channel's amplitudes changed with the channels beside it. It is now
  1 / rms(window), one factor for the window, as BrainVision Analyzer's manual
  describes. This is a correction for power: a sine of 100 µV under a full
  Hanning window reads 81.6 µV. PSD was right and is unchanged. The
  comparison with Analyzer itself is still to be done (M36 in
  `issues.manual.md`).
- **Spectral Measure takes out each epoch's own mean before the taper**, as
  FieldTrip does. The offset of an epoch that was not baselined is power at
  0 Hz, and a taper passes some of it on to the frequencies beside it. Where
  the neighbouring bins of a row's SNR reach that far down, the SNR came out
  too low: in simulated epochs with offsets of 30 µV, 4.7 instead of 327 at
  6 Hz with Hann. The amplitude and phase locking of such a row changed only
  with Multitaper, and a 60 Hz row did not change. Epochs that were
  baselined over their whole length, or high-pass filtered, give what they
  gave.
- **The error of a combination bin whose bins share trials.** The squared
  errors of its bins were added up, which holds only for bins with different
  trials. Where a trial counts in more than one of them, the error is now
  computed from what each trial contributes.
- **ICA gives the same components every time.** It started from random
  weights, so two runs of one analysis removed slightly different components.
  It now starts from a fixed seed, which is stored with the result.
  Decompositions already made are reused as they are.
- **A grand average of data with a single bin keeps its shape** for time-
  frequency and coherence maps.
- **An exported analysis script with several MATLAB Code steps runs** when two
  of their functions, or helpers inside them, have the same name.
- **The data-quality report says what its figures are based on.** It names
  recordings whose EOG was itself corrected, where the blink counts are too
  low (new `corrected` column in the blinks CSV), those without a pre-stimulus
  period, and the epochs lost to a break.

## V0.4.8.1 (2026-12-05)

### Changed

- **The tour's guide is livelier.** It jumps up into the tour window when a
  tour opens and back down out of it at **End tour** or **Finish**, hops at
  each new step, and now holds a wand: it points with it at the ribbon and
  makes a few sparkles with it. When nothing else is going on it fidgets
  now and then (looks around, tips its hat, twirls). With Windows' reduced
  motion setting it keeps still, and **Show the guide** still puts it away.

## V0.4.8 (2026-12-05)

### Added

- **A guided tour, as a companion to Luck's book.** **Tour**, in the Help
  group of the Alakazam tab (or `startAlakazamTour` from the command line),
  goes through a chapter of *Applied ERP Data Analysis* in the application, a
  step at a time, in a small window beside the main one. Each step says what
  the chapter does, how Alakazam does it and where the two differ, and
  outlines its button on the ribbon; **Next** does the step in the main
  window, with the chapter's settings in its dialog, for you to check and
  confirm, and shows a step you did by hand rather than doing it again; when
  a dialog is cancelled, the window says which step to go Back to. The
  window reads as a page of the manual, and a small guide in its corner, an
  electrode in a wizard's hat, points at the ribbon, waits while a dialog is
  open, and can be put away (**Show the guide** in the settings). Two
  tours: chapter 2, one participant from the continuous EEG to
  the N400 (then its measurement and scalp map), and chapter 3, ten
  participants through a template, Apply to All and a grand average (then
  the report, data quality and Export as Code). A tour runs in a workspace
  of its own, on copies of the chapters' recordings, which it downloads into
  `Data/Luck` the first time, after asking.

### Changed

- **The mouse wheel zooms the y axis of the averages and spectrum views**
  (the ERP plot, the spectrum view and the Spectral Measure view), 1.25 a
  notch: away from you in, towards you out, with no practical limit. The
  y zoom slider stops at a hundredth of the automatic range and never zooms
  out past it; the wheel does both, and the slider follows as far as it
  reaches. On the ERP plot the amplitude is scaled about 0 µV, so the
  baseline stays in place, and the zoom is kept for every channel like a
  toolbar zoom, until Restore view. The wheel no longer steps the channel in
  these views; the up and down keys and the channel menu still do.

## V0.4.7.5 (2026-11-03)

Every number below that changes does so when a node is recalculated, or a report
made again; existing nodes keep what they were computed with.

### Fixed

- **A two-tailed cluster test now holds its stated level.** The report compared
  FieldTrip's per-tail probabilities with the whole alpha, and on null data called a
  cluster significant in 12.0% of runs where FieldTrip's own mask did in 5.5%. The
  probabilities are now doubled (`correcttail = 'prob'`), so the printed *p* can be
  read against the stated level, in the scalp and source tests alike, and in a run
  split across workers, whose mask had the same fault. **Clusters reported as
  significant before this with *p* between .025 and .05 were not.**
- **Each person counts once.** Combination-bin, between-group and cluster tests took
  every recording for a subject, so two sessions of one person counted as two
  independent subjects (.154 false positives at .05 against .050). A person's
  recordings are now averaged first, and the report says so.
- **The mixed model no longer claims a slope it cannot have.** With one value per
  person per condition lme4 refuses a random slope, so the model has always been an
  intercept, labelled "singular"; on complete data that is the uncorrected
  repeated-measures ANOVA. The report now says why, and adds the Huynh-Feldt *p* on the
  complete cases, which is what the summary and the post-hoc gate read. False positives
  with eight strongly ordered conditions were .103 at .05; the correction holds them
  near .04.
- **A session design has a random intercept per person per session.** Without it the
  session effect was tested on about 75 degrees of freedom for 16 people (.19 false
  positives at .05; now .037).
- **The single-trial model keeps the condition in its random structure** when slopes
  will not fit, as an intercept per person per condition, where it used to drop to an
  intercept per person (.193 false positives at .05; now .030). `(1 + bin || person_id)`,
  which for a factor does not give uncorrelated slopes, is gone.
- **"Rank-biserial r" is the rank-biserial correlation**, signed. It was |Z| / sqrt(N)
  from `rstatix::wilcox_effsize`, which read +.85 where the correlation is -.96.
- **The SME is of the score beside it.** `erpScoreSME` and ERP Measure now share one
  scorer (`TransTools.MeasureScorer`). It had drifted: 5.0 against 266 on a peak-band
  area, 385 against 299 on a fractional area latency, and it ignored a window's
  baseline, local peaks and area mode. A window on a pool gets the pool's SME, where it
  got one for every channel. Bootstraps went from 200 to 1000, and are seeded.
- **Grand Average matches channels by label**, where it paired them by position and
  averaged Fz with Pz when the order differed. It refuses a different time axis and,
  by name, a subject with no data in a bin; time-frequency and coherence maps no longer
  average a blank cell over whichever subjects have it.
- **One rejected trial no longer spoils CoherenceTopography.** The default blanked the
  bin, and the band search silently read the bottom of the band (55 Hz for a 60 Hz tag).
  The reference spectrum and the single-window estimator leave rejected trials out too.
- **The filter-Hilbert coherence map blanks its edges**, as the wavelet map does: at the
  first sample of a 2 s epoch a pure 60 Hz signal read 1.4e8 times more 64 Hz power than
  in the middle. A 2 Hz band now blanks 562 ms at each end, and an epoch shorter than
  that is blank throughout: use a wider band.
- **Welch PSD does not cross a boundary event.** Segments are laid out in each stretch
  between boundaries, as `spectopo` does.
- **SNR leaves other rows' frequencies out of its neighbours.** On a 1 s epoch a 64 Hz
  tag sat among the neighbours of 60 Hz, and took its SNR from 1059 to 14.
- **Fourier: a rejected channel takes out only itself**, in Volt, Power, the densities
  and Complex, where it blanked the segment on every channel. The Volt scale itself is
  unchanged. **Complex phase is measured from time zero**, as in Spectral Measure and
  FieldTrip; it was from the first sample of the epoch.
- **The newcrossf phase lag is a circular mean** (an antiphase channel read -0.63 rad).
- **The single-window coherence takes the reference's power over the trials the
  cross-spectrum used** (a channel identical to its reference read .504 with half its
  trials rejected).
- **A bin with one trial has no standard error** (NaN, where it read 0), and
  CrossCorrelation's trial count leaves rejected trials out.
- **ERP Measure's results carry the window's baseline**, as its header always said, and
  a fractional area latency keeps its area mode.

### Added

- **Equalise trials across bins**, in Spectral Measure, Coherence Map and CohTopo:
  averages over random subsets that give every bin the same number of trials, since
  coherence and ITC rise as the trials fall. A note is printed when the counts differ
  and it is off.

### Changed

- **The statistics report shows each test with its check, always.** A *t*-test and its
  rank-based counterpart are both reported, and Shapiro-Wilk only describes the data:
  it used to choose one of the two, silently, and on the raw values of two groups pooled,
  as the manual did not say. Three or more conditions get the Friedman check the manual
  promised.
- **BCa intervals use 2000 resamples and are seeded**, so rendering twice gives the
  same interval. They take about a third of the time they took at 200.

## V0.4.7.4 (2026-11-02)

### Changed

- **Datasets keep EEGLAB's table of a recording's events, `EEG.urevent`, as
  EEGLAB does.** It is made at import, or by the next step on the continuous
  data of a workspace saved before; events a step or a plugin adds get an
  entry, and events since removed stay in it. So a dataset exported as `.set`
  still lets EEGLAB's `eeg_context` and `eeg_time2prev` find what came before
  and after each trial, also events no longer in the dataset. Trials cut before
  this version have no table until they are cut again from continuous data.
- **Sort by in the epoch view also offers the next and previous events on
  trials cut in EEGLAB**, measured from that table.
- **A grand average no longer carries its first subject's table.**

### Fixed

- **Recalculating the steps below a changed node now runs them as every other
  run does.** It called them directly, without converting the bins of a saved
  workspace or keeping per-channel fields in step with the channels.

## V0.4.7.3 (2026-10-24)

### Changed

- **Which trials are in a bin is kept in one place: on the trials.** Each
  trial carries the bins it is in and, beside them, the reaction time each
  bin captured (`EEG.epoch(t).bini` and `.binrt`; on continuous data the
  same pair on each event). The bins no longer list their events, trials
  and reaction times as well, which every step that changed the trials had
  to keep in step and which readers could believe over the trials' own
  tags. A trial in two bins now keeps the reaction time of each. Workspaces
  saved before are read as they were and converted when a step runs on
  them; there is nothing to do.
- **The Deconvolve, RESS and Beamformer plugins need this version.**
  Deconvolve 0.1.5, RESS and Beamformer read the bins through Alakazam
  rather than in their own way; Install plugins warns when they are
  installed on an older Alakazam.

### Fixed

- **Running DefineBins again on trials already cut updates their bins.**
  Without an epoch window it tagged the events again but left each trial
  with its old bins, so Average and the views went on using those.

## V0.4.7.2 (2026-10-22)

### Added

- **Derive Channels overwrites and removes channels.** A name the dataset
  already has is overwritten in place, keeping its place, scalp position and
  type: `let ECG = -ECG` turns an inverted ECG the right way up. `let ECG2 =
  []` removes a channel. The lines run in order, each on the channels the
  lines above left, and a channel name in double quotes works on the left
  as well (`let "53" = -"53"`). A channel the ICA decomposition was computed
  on is not removed, since the components would no longer match the data.
  On an average, an overwritten channel has no error band, as a derived one
  has none.

### Changed

- **The "please wait" indicator is Alakazam's own, and shows the busy
  cursor everywhere.** MATLAB's progress dialog dims the window with a layer
  that always shows the arrow, whatever the window's cursor is, so while a
  transformation, an export or a load ran only the dialog's bar looked busy.
  The new layer looks the same (a title, the message, a sliding or filling
  bar, the time left) and shows the busy cursor over the whole window. A
  dropped branch, Apply to All Raw Files and Install plugins show it over
  the whole window too, not only over the tree or the ribbon.
- **A let block in ERP Measure adds to the channels derived above it.**
  It used to remove every derived channel first, so a Measure with its own
  `let` lines lost the channels a Derive Channels step had made. It now
  keeps them, and overwrites one only when it names it again.

### Fixed

- **A second Derive Channels can use the channels of the first.** Each
  step removed every derived channel before it ran, so deriving ECG2 from ECG,
  removing ECG and then deriving ECG from ECG2 in another step failed with
  "ECG2 is not a channel", although the dialog listed it.
- **Sorting the trials by the next or previous event finds the next one.**
  An event between two samples, as every R-peak of the Heartbeats plugin is,
  came a fraction of a sample after its epoch's time zero and was taken for
  its own next event: sorted by "Next heartbeat", every trial was at 0. Which
  event is the trial's own is now decided on its exact latency. Epochs cut
  before this keep their old values until DefineBins is run again
  (Recalculate).

## V0.4.7.1 (2026-10-21)

### Added

- **The bin language selects events by their own fields.** `field <name>
  within <window>` tests a number the event carries, such as the interval to
  the next beat (`ibi`) and the heart rate (`hr`) the Heartbeats plugin
  gives every heartbeat: `"heartbeat" and field ibi within (1000,2000]` keeps
  the beats followed by a long interval. It combines with codes and
  relations like any other term. A missing or `NaN` value lies in no window,
  and a field no event of the recording has is an error that lists the
  fields there are, rather than an empty bin.
- **Splits, ranks and logarithms in the bin language**, for reaction times
  and fields alike. A window's bounds may be statistics of the bin's own
  trials: `mean`, `median` or a percentile such as `p75`, plus or minus a
  number of `sd`, `iqr` or `mad`, or `inf`. So `rt within (0, median] ms` and
  `rt within (median, inf) ms` split the trials at their median, `rt within
  [p25 - 1.5 iqr, p75 + 1.5 iqr] ms` applies Tukey's fences, and `field ibi
  within [median - 3 mad, median + 3 mad]` trims robustly. `rank(...)` gives
  each trial its percentile rank among the bin's trials (`rank(rt) within
  [0, 25]`, the fastest quarter) and `log(...)` the natural logarithm
  (`log(rt) within [mean - 2.5 sd, mean + 2.5 sd]`). The statistics are
  those of the trials the rest of the bin matches, in each recording, so
  every participant is split at their own median. What each test came to is
  in `EEG.bindesc(b).filters` and in the summary.

### Fixed

- **The plugin index is renewed every day again, now as a release
  asset.** V0.4.6 renewed it every day on Alakazam's web site, but those
  runs reported success and changed nothing: each deployed a commit GitHub
  Pages had published before, so the index stayed as V0.4.6 left it, and
  on 21 October the site showed V0.4.6's manual rather than V0.4.7's. The
  index is now the one file of a pre-release named "plugin-index", which is
  not a version of Alakazam and never its latest release, replaced every day
  by the new Plugin index workflow, and Alakazam reads it from there. The
  copy on the web site is still renewed with every release, for V0.4.6 and
  V0.4.7.

## V0.4.7 (2026-10-20)

### Added

- **Reaction times can be trimmed at mean ± k SD in the bin language.** A
  bound of an `rt within` window may now be `mean`, `mean + k sd` or
  `mean - k sd`, computed from the reaction times of the bin's own matches
  in each recording: `rt within (150, mean + 2.5 sd] ms` drops the trials
  more than 2.5 SD slower than the mean. Because the cutoff is computed per
  recording, one script trims every participant at their own cutoff when it
  is replayed or applied to all raw files, where a typed-in cutoff held for
  one. The summary after DefineBins gives each bin's mean, SD, resulting
  window and the number of trials removed, also kept in
  `EEG.bindesc(b).rtTrim`.

## V0.4.6 (2026-10-18)

### Changed

- **Install plugins asks GitHub as little as it can.** Without a token,
  GitHub answers 60 questions an hour from one network address, and the
  list cost 23 every time it was opened in a new session: two openings and
  a **Refresh** within the hour were enough to be refused. The list now
  comes from Alakazam's plugin index, GitHub's answers saved on Alakazam's
  web site and renewed every day, or from the list saved on this computer
  when it is less than a day old; GitHub itself is asked only after those,
  and on **Refresh**. **Install** and **Upgrade** take the release the list
  shows without asking again.

### Fixed

- **When GitHub refuses for its limit, Install plugins says until when**,
  shows the last list it had instead of none, and does not ask GitHub
  again before that time, in this session or the next.

## V0.4.5.6 (2026-10-18)

### Fixed

- **XDF recordings open with EEGLAB's own XDF reader.** Its `load_xdf` lies
  in a folder that EEGLAB adds to the path only when it builds its menus,
  and Alakazam starts EEGLAB without them. So the read fell to File-IO,
  which keeps the stream with the highest sampling rate (an ECG stream
  beside the EEG, say), or could not read the file at all. Alakazam now adds
  the folder itself, as the reader's own EEGLAB setup does, and the EEG
  stream is read at its nominal rate with its channel labels, the markers of
  the other streams as events.

## V0.4.5.5 (2026-10-17)

### Added

- **Every step's manual is a click away.** The options dialog of a step has
  a **?** in its title bar that opens the step's manual in your web browser:
  a built-in step's section of the manual on the web, a plugin's own manual.
  **Install plugins** has a **Manual** button that opens a plugin's manual,
  before it is installed as well as after. A plugin says where its manual is
  in its manifest (`Manual`), or keeps it on its GitHub repository's Pages,
  as all of markspan's do.

### Fixed

- **Install plugins shows the busy cursor** from the press until its window
  is there, over the ribbon too, and in that window while GitHub is asked
  (on **Refresh** as well). The first opening takes some seconds, and
  without it the press seemed to do nothing.

## V0.4.5.4 (2026-10-16)

### Changed

- **ASR and RESS are plugins now**, each in a repository of its own with
  its tests, its installable zip and its manual page (AlakazamASR,
  AlakazamRESS). Install them with **Install plugins**; workspaces and
  templates that use them open and recalculate as before once they are.
  The data-quality report's ASR rows and the spectral report's RESS
  section stay, tested on a record written by hand and on RESS results
  recorded when it became a plugin.

## V0.4.5.3 (2026-10-16)

### Added

- **Install plugins**, on the Alakazam tab: every repository of the
  markspan account on GitHub whose name starts with Alakazam is listed by
  the plugin it holds, with the version installed, the latest release and
  what can be done: install, upgrade, uninstall. A repository added later
  is listed without a new Alakazam, and one that holds no plugin yet is
  listed too, under its own name, saying why; trying to install it says,
  kindly, what is missing and changes nothing. **From a link** (the former
  **Install**) still installs from a zip file or any link.
- **A missing tool is offered for installation.** A template, a dropped
  branch, Recalculate or Apply to All that names a tool not installed here
  says which repository holds it and offers to install it, then carries on.

### Changed

- **Seven tools are plugins now**, each in a repository of its own with its
  tests, its installable zip and its manual page: Collapse Hemispheres
  (AlakazamCollapseHemisphere), Eye tracking (AlakazamEyetracking),
  Deconvolve (AlakazamDeconvolve, with the face-saccade and reading
  templates and the Unfold technical note), Source Estimate, Source Regions,
  Dipole Fit and Beamformer (AlakazamSourceEstimate, AlakazamSourceRegions,
  AlakazamDipolefit, AlakazamBeamformer). Install them with **Install
  plugins**; workspaces and templates that use them open and recalculate as
  before once they are. Their sections in the manual point to their own
  pages. The tests of Alakazam's own code they used (the stored source
  estimate, the dipole and beamformer views, the eye-tracking record in the
  data-quality report, the atlas on the cortical sheet) stay here, on
  results written by hand.

### Fixed

- **Update in the plugin list installed from the wrong place**: it was
  handed the list's label for a plugin rather than where the plugin came
  from. The registry now records the link, and a plugin installed before
  that is read from its recorded source.
- **The first two builds of this release** (15 October, replaced): the
  first stopped Install and Upgrade with "Too many input arguments", since
  the installer's declaration in the application's class lacked its new
  input; a test now holds every method file to its declaration, and found
  four more that had never been declared, which are declared now. In both,
  installing from Install plugins seemed to hang: its progress, its
  question and its result were drawn in the main window, behind the
  Install plugins window, where they could not be seen or answered. They
  are drawn in the Install plugins window now.

### In the Deconvolve plugin (its 0.1.0)

These were made while Deconvolve was built in, and went with it.

- **Five more of the Unfold toolbox's settings in Deconvolve**, each
  starting at the toolbox's default. **Collinearity**: the variance inflation
  factors of the time-expanded design (`uf_vif`), each term's largest in the
  notes. **Time basis**: one beta per sample, or
  cubic splines or a Fourier set (`uf_timeexpandDesignmat`'s `method`), which
  give smoother waveforms from fewer parameters; not for the trials, which
  the toolbox's `uf_erpimage` cannot make for such a fit. **Factors coded as**: reference or
  effects coding (`uf_designmat`'s `codingschema`); a bin's waveform is the
  same either way, the terms differ. **A term not named, at**: ten quantiles,
  ten evenly spaced values or the mean (`uf_predictContinuous`'s
  `auto_method`). **Model fit**: R², partial R² per term, or either
  cross-validated with folds cut at an event code (`uf_checkmodelfit`), in the
  notes and the data-quality report.
- **Deconvolve fits across a cut, as the Unfold toolbox does, unless asked
  otherwise.** It used to leave the longer side of the response window out
  on each side of every cut in the recording, always; that is now a setting,
  **Around cuts**, which starts at the toolbox's way. A trial whose window
  spans a cut is still left out. Options saved before the setting existed
  (templates included) still leave the window out, so they give the result
  they always gave.

- **Deconvolve's overlap-corrected trials are the Unfold toolbox's own.**
  They come from `uf_erpimage` (its modelled responses plus residuals, one
  channel at a time) instead of Alakazam's own arithmetic on the fitted
  model. A trial now sits where `uf_epoch` puts it, each event rounded to the
  nearest sample. Where events share a sample the toolbox keeps one trial for
  them, holding one event's fitted response under the other's label, so an
  event that shares its sample with another now has no trial, counted in the
  notes. Recalculate a trials node to bring it up to date.
- **Every Deconvolve result reads the betas `uf_condense` returns**, not the
  solver's raw ones. With the stick time basis Deconvolve uses they are the
  same numbers, so nothing changes.
- **glmnet with overlap-corrected trials is refused before fitting**: the
  toolbox's `uf_erpimage` cannot make trials for a glmnet fit (Unfold 1.3.1),
  since glmnet adds a design column whose beta `uf_condense` does not return.
  Waveforms and terms from a glmnet fit are unaffected.

## V0.4.5.2 (2026-10-15)

### Added

- **Blinks by condition in the data-quality report.** Per subject and bin,
  the share of averaged trials with a blink in the bipolar vertical EOG
  (ArtefactDetect's step function, 100 µV), with a Friedman test across
  subjects, and each bin's average vertical EOG, which shows when the
  blinks fall: blinks that differ between conditions are a confound
  (Zhang, Garrett, Simmons, Kiat & Luck, 2024). The EOG is the one
  recorded, since AutoICA and ICA correct the scalp channels only, and the
  section says so. The vertical EOG is a channel named VEOG or
  VEOG-bipolar, or FP2 less VEOG-lower (ERP CORE's), FP1 less IO1, or FP2
  less IO2.
- **The filter settings Zhang, Garrett and Luck (2024) recommend** for
  seven ERP components and four scoring methods are in the manual's filter
  section, with the warning that they were found with ERPLAB's
  12 dB per octave Butterworth filter, whose slope is gentler than that of
  Alakazam's FIR.
- **Reports and grand averages ask which analysis.** Branches that start at
  the same recording are taken to be alternative analyses. When a recording
  has more than one, ERP & Report, Spectral & Report and the Data Quality
  Report first ask which to report, since a report that took them all
  counted that recording once for every analysis; the single-trial results
  follow the choice. Define Grand shows an **Analysis** row that selects
  every subject analysed one way.
- **A grand average's inputs say which analysis they are.** Every
  subject's average is called Average, so two analyses of one recording
  were two identical rows. Each now carries what sets its branch apart, in
  square brackets: the steps only it has ("AutoICA"), the ones it does
  without ("without AutoICA"), or, when the steps are the same, the setting
  in which they differ ("Filter (lowpass.freq 30)"). Settings that differ
  between subjects, such as the components ICA removed, are not taken for
  another analysis.
- **A scale bar in the continuous view.** Left of the channel labels, an I
  as long as the microvolts written above it, at the current magnification:
  the largest 1, 2 or 5 times a power of ten within a tenth of the plot's
  height.
- **`DialogFields.FrequencyResponse`**, a filter's amplitude response for
  any dialog: the gain in dB on a logarithmic frequency axis, the
  half-amplitude level dotted, and each cutoff marked in Hz. It is the plot
  the Butterworth plugin had; the plugin (0.2.0) and the Filter dialog now
  both draw with it.

### Changed

- **The Filter dialog's frequency response has a logarithmic frequency
  axis**, with each ticked cutoff marked, so the high-pass is as legible as
  the low-pass.
- **Right-click Recalculate is called Edit/Recalculate**, since it reopens
  the step's dialog first.
- **The Face saccades template stops at the overlap-corrected trials and
  their average**; chapter 17 of the manual adds the fitted waveforms, the
  plain average and the model's terms by hand.
- **Unfold's and EYE-EEG's helpers live in their transformation's folder**:
  `+Unfold` in `Deconvolve/` and `+EyeEeg` in `EyeTracking/`, the one
  transformation that calls each toolbox.

- **Dependability is described as what it is for.** The report and the
  manual now say that it bears on individual differences, and that for a
  difference between conditions the SME is the measure of precision: a
  homogeneous sample can have low dependability and high power (Luck, 2019;
  Hedge, Powell & Sumner, 2018). It no longer says that between-person
  variance is what a group difference uses.

- **FieldTrip is pinned to 20260924 and the PREP pipeline to v0.57.0**, from
  20260812 and v0.56.0. Nothing Alakazam calls changed its results between
  them: FieldTrip's changes touch FOOOF, MEG coils and when a warning
  appears, PREP's its EEGLAB dialog and its own report. PREP v0.57.0 still
  reports itself as 0.56.0 (its version number was raised after the tag);
  that is kept and documented.
- **A new pin now reaches a machine that has the previous one.** Each
  pinned toolbox (FieldTrip, PREP, Unfold, EYE-EEG) is looked for in the
  folder its pinned archive unzips into, so the new build is downloaded,
  with consent, beside the old one, which stays on disk. Before, the first
  install found was used, which was the oldest. A FieldTrip already on the
  MATLAB path is still used as it is.

### Fixed

- **A workspace whose folders are not on this computer is asked about.**
  Opening it made any missing folder anew, so a raw folder that had moved
  to another disk came back as an empty one and the tree as an empty tree,
  with nothing to say why. Alakazam now says which folders it cannot find
  and opens Edit WorkSpace to point it at them; nothing is created
  meanwhile.

- **Installing a plugin from a link works again.** MATLAB R2026a's `isfile`
  answers true for an https address it can reach, so a link to a real
  repository was taken for a zip on this computer and GitHub's web page was
  read as one. A link is now recognised first.

- **The SME paper's authors.** Luck, Stewart, Simmons and Rhemtulla (2021),
  not Kappenman, in the manual, the data-quality report's references and
  Docs/luck.md. The report's references also list Clayson and Miller
  (2017), which its Dependability section cites.

- **A workspace whose folders were moved keeps its grand averages and
  reports.** Both record where they came from by full path, so after a move
  to another disk the grand averages vanished from the tree as another
  study's (or showed their sources as deleted), the reports vanished as
  another workspace's, and a report's page could not be opened. A grand
  average's sources are now read where they are in the moved cache, for
  listing, reports, Recalculate and Clear WorkSpace alike; a report is
  listed when its Raw folder has the same name and it names a recording of
  this workspace; and a report opens on the page beside it.

- **The manual's pictures show what a new installation shows.** Many had
  been taken with one user's own settings: the jet colour map, sorted ERP
  images reversed, trials grouped by bin and a narrower confidence band.
  Those pictures now show the default diverging map and settings the manual
  describes, and the captions of the four ERP images now say recording
  order. The capture tool (`captureManualImages`) now always takes them
  with the default settings and leaves the user's own untouched. Coherence
  Topography's result showed one of its three maps, and the ERSP was still
  cut from -200 to 800 ms where its caption describes -1000 to 1500 ms.

## V0.4.5.1 (2026-10-10)

### Changed

- **Deconvolve starts from the Unfold toolbox's defaults.** On first use the
  artefact scan covers every channel, as `uf_continuousArtifactDetect` does;
  the model's terms carry the other terms at their mean value, as
  `uf_addmarginal` does ('MEM'); and the fitted waveforms are left as the
  betas Unfold returns, without a baseline. Each is now a choice in the
  dialog, beside Alakazam's former default: **Artefact scan on** (the scalp
  EEG only), **Other terms added at** (their average marginal effect, 'AME')
  and **Baseline-correct the result**. A baseline window is taken as Unfold's
  `uf_plotParam` takes one, from its start up to but not including its stop,
  so the default -200 to 0 ms no longer includes the sample at 0 ms; and a
  term not named under **Terms evaluated at** is drawn at ten quantiles, the
  toolbox's default, not five. Templates saved before replay as they ran:
  without the new settings, they scan the scalp EEG only, use 'AME' and
  refuse missing numbers. The Figure 11 template states its choices and
  gives the chapter's numbers as before.
- **An event without a number its formula uses is no longer refused.**
  Under the new **Missing values**, the Unfold toolbox's own
  `uf_imputeMissing` fills it in with the median of the bin's other events
  (its default), the mean or a random draw, or leaves the event out of the
  model; refusing is still a choice. A factor some event has no level of is
  refused as before, now saying why: the toolbox cannot build it.

### Added

- **Dipole Fit's example in the manual is an early sensory response**, as
  its own advice asks: the visual response to the faces of Ehinger and
  Dimigen's recording, where a mirrored pair lands in the calcarine cortex
  with 1.7% of the data unexplained. It was the N400, a component the same
  paragraph calls a poor fit for a dipole.
- **Deconvolve without overlap correction.** **Overlap correction: Off** fits
  the same bins and formulas to epochs, the Unfold toolbox's own regression
  without deconvolution (`uf_epoch`, `uf_glmfit_nodc`): with `y ~ 1` a bin is
  the mean of its epochs, and with a formula it is what the toolbox compares
  a deconvolution with. Epochs on an artefact or across a cut are left out
  and counted, and the trials are the epochs as cut.
- **A choice of solver in Deconvolve.** Beside the toolbox's default (lsmr),
  MATLAB's exact solver, which needs no iteration limit but much memory, and
  glmnet's regularised fit (lasso, ridge or elastic net, by **glmnet
  alpha**), as `uf_glmfit` offers them. Its two methods its own help advises
  against are not offered.
- **A technical note on Deconvolve and Unfold**
  (`Docs/unfold-technical-note.md`, linked from chapters 9 and 17): the
  toolbox's own workflow step by step, which function Deconvolve calls with
  which settings, and every place it departs from a toolbox default.

### Fixed

- **Deconvolve's model terms stopped with a MATLAB error** ("Operands to the
  short-circuit AND...") when **Terms evaluated at** named a field no formula
  used any more, as when a saccade's spline became `y ~ 1`, in a model
  without a 2D spline. It now says so, lists the terms the model does have,
  each with its kind and its bin, and how to clear the field or put the term
  back; a part that is not "name = numbers" (a unit after the values, a
  missing equals sign) and half of a 2D spline are explained as fully.
- **An average could not be exported as .set.** EEGLAB refused the file:
  "the number of epoch indices in the epoch array/struct (233) is
  different from the number of epochs in the data (5)". An average kept
  the records of the trials it was made from, while EEGLAB reads its bins
  as its epochs. It is now saved as EEGLAB reads it: one epoch per bin,
  with one event at time zero named by the bin. Export as ERPset was not
  affected.
- **ERPLAB took an exported ERPset for a very old one.** The file gave its
  version as "Alakazam", which ERPLAB cannot read as a version number, so
  on opening it warned "created from an older ERPLAB version", rebuilt the
  ERPset and forgot its file name. The data and bins were unaffected. An
  ERPset now carries the installed ERPLAB's version, as ERPLAB's own do, and
  13.10 when ERPLAB is not installed.
- **Removing trials with SelectData left the bins naming the old trials.**
  Each bin keeps a list of its trials, and SelectData renumbered the data
  but not those lists. Average then stopped with "Index in position 3
  exceeds array bounds", or, where the old numbers were still in range,
  averaged the wrong trials. Keeping or removing trials now renumbers every
  bin's trials, with their reaction times and counts, and the records kept
  per trial: the interpolated channels, and where each trial was cut from
  and which events surrounded it.

## V0.4.5 (2026-10-09)

### Added

- **Plugins.** A transformation packed as a zip file can be installed from
  the Alakazam tab (**Install**), from the file or from a link: a zip on the
  web, or a GitHub repository, release or folder. What the zip holds is
  checked and shown before anything is installed: a plugin with an
  incomplete manifest, the name of a built-in transformation or another
  function, or a zip that would write outside its folder is refused.
  Plugins live in `Documents/MATLAB/AlakazamPlugins`, outside the
  application, so an update leaves them in place; **Installed** lists them,
  with Update, Uninstall and Show folder. A manifest may add `Version`,
  `Requires` and `Recalculable`.
- **dSPM is normalised by the baseline noise.** Average now stores the noise
  covariance of each bin's average: the baseline (up to the event) pooled
  over every clean trial, by FieldTrip's `ft_timelockanalysis` definition,
  divided by the trials averaged. Source Estimate, the 3D view and the
  source cluster test use it for dSPM, through FieldTrip's prewhitened
  minimum norm with λ = 1/SNR² (SNR 3), so a value reads as standard
  deviations of the baseline noise; white noise is used, and said, when a
  dataset has none, and the cluster test uses one model for every subject.
  Averages made before this have no covariance: average again to use it.
- **Source Regions**: the time course of each region of an atlas (AAL or
  Brainnetome), from Source Estimate's own estimate, combined by FieldTrip's
  `ft_sourceparcellate`. The result is an averaged dataset whose channels are
  regions, read by the ERP plot, ERP Measure, grand averages and the reports
  as electrodes are; the signed mean turns each vertex to its region's
  dominant orientation, so a region's polarity survives.
- **Dipole Fit**: an equivalent current dipole, or a pair mirrored across
  the midline, fitted to a bin over a time window by FieldTrip's
  `ft_dipolefitting` on the template head model, with the residual variance
  and the AAL region of each dipole; the view draws them on a see-through
  brain. Found within a centimetre of a dipole simulated in the same head.
- **Beamformer**: FieldTrip's LCMV (time domain) and DICS (at a frequency)
  on epoched data, comparing power between a baseline and an active window
  of the same length through one common filter, on the cortical sheet or on
  a regular volume grid. The view draws the map on the cortex, or on three
  slices of FieldTrip's template MRI through its peak, interpolated by
  `ft_sourceinterpolate`. Each finds a source simulated in the template head
  within 15 mm.

- **The manual is online,** at https://markspan.github.io/Alakazam/, rebuilt each
  time a version is tagged. The PDF and the in-app Help are unchanged.
- **FieldTrip's ERP tutorial as a template**
  (`library/templates/fieldtrip/preprocessing-erp.alztemplate`): its
  recording, its steps and its eight rejected trials, both tasks and their
  difference. With the same filter it gives FieldTrip's averages to within
  3e-6 µV; as shipped, Alakazam's FIR low-pass on the whole recording
  against the tutorial's Butterworth on each trial, within 0.026 µV RMS
  (`Docs/fieldtrip.md`, `FieldTripTutorialErpTest`). Chapter 20 of the
  manual walks through it.

- **Export as FieldTrip** (Export/Report tab): the workspace's analysis as a
  FieldTrip script, reading each raw recording with `ft_preprocessing`.
  ReRef, Filter, linear Derive Channels, channel selection, Baseline and
  Average are translated exactly (Filter as `firws` with Alakazam's order,
  cutoff and Kaiser deviation, the identical kernel); the trials DefineBins
  cut and the trials rejected are read back from a table written beside
  the script; anything else is marked not translated. On FieldTrip's ERP
  tutorial the script gives Alakazam's averages to 0.000003 µV. It asks
  whether to reproduce Alakazam's results (every choice read back) or to
  re-run in FieldTrip, which makes the choices it has a method for itself:
  an ICA step becomes FieldTrip's own decomposition with Alakazam's
  settings, its components matched to the ones Alakazam removed by
  topography. Reproduced, AutoEyeICA and Remove Components are exact, and
  so are grand averages; recordings run the same way share one loop.
  DefineBins now records where each trial starts in the recording
  (`etc.alz.epochStart`), which the export needs: recalculate a DefineBins
  step made before this to export it.
- **Deconvolve: 2D splines and the solver's limit.** A formula may use
  Unfold's `2dspl(x, y, n)`, a smooth surface over two fields; the terms name
  both (`x = 1 2; y = 0.5`). **Solver iterations** sets the solver's limit,
  400 by default as in the toolbox, and a fit that reaches it says which
  setting to raise.

### Changed

- **Deconvolve: bins that share events mean what they mean in Average.** An
  event in two bins counts fully in each, so a bin nested in another ("Rare"
  inside "All stimuli") is its own events' response. It used to be fitted as
  the sum of two responses, which made the nested bin its difference from the
  outer one, without a word. Bins over exactly the same events, refused
  before, now come out the same. Recalculate a Deconvolve node whose bins
  share events.
- **Deconvolve's terms carry the other terms as average marginal effects**
  (`uf_addmarginal` with `AME`), a spline averaged over its events' values
  rather than evaluated at their mean, which for a saccade angle near 0 and
  360 degrees was 199 degrees, a direction no saccade had. Only the
  intercept of a model with a spline changes.
- **Deconvolve holds an interaction with a continuous term at the pooled
  value**, as it holds the term itself, so `cat(side) * rt` is a control for
  rt across bins too.
- **ICA components are classified by ICLabel's default network**, the one
  ICLabel recommends, in AutoEyeICA and Remove Components; Alakazam called
  its `beta` network, which ICLabel keeps for replicating old results. A
  decomposition stored on an older AutoEyeICA node is kept when the node is
  recalculated (ICA is not seeded, so a new one would give other
  components) and classified again with the default network, so the
  components it prunes can change. Recalculate AutoEyeICA nodes.
- **Dipole Fit runs with FieldTrip's own defaults**, as a FieldTrip script
  does: FieldTrip chooses the optimiser (`fminunc` where MATLAB reports the
  Optimization Toolbox, `fminsearch` otherwise) and does not confine the
  dipole to the brain while optimising. Alakazam fixed both, at
  `fminsearch` and confined. A new **Optimiser** setting chooses
  `fminsearch` for a MATLAB where FieldTrip's choice cannot run, and a fit
  that stops says so. Recalculate Dipole Fit nodes; older ones replay with
  FieldTrip's choice.
- **Source Regions maps its atlas through FieldTrip's own
  `ft_sourceinterpolate`** (nearest neighbour), as FieldTrip's parcellation
  tutorials do, instead of reading the atlas voxels itself. The labels are
  the same at every vertex (checked for AAL and Brainnetome on both
  sheets), so no result changes.
- **Deconvolve's artefact scan looks between cuts, as in an Unfold script.**
  It is now handed the dataset's own events, boundaries included, so it
  scans each stretch between cuts on its own; it used to run across them,
  and a voltage step at a cut could mark the windows around it. Recalculate
  a Deconvolve node with an artefact threshold on a recording with cuts.

- **A channel named by number is written in double quotes** in Derive
  Channels and in ERP Measure's `let` field: `let eogv = LEOG - "53"`. The
  quotes also reach a name with a hyphen or a space. A bare number that is
  also the name of a channel is now refused rather than read as the number,
  so `/ 2` on a dataset with a channel called 2 asks for `2.0`.

### Fixed

- **A continuous recording exported as .set had its time axis in
  seconds.** Alakazam keeps a continuous recording's times in seconds, and
  EEGLAB in milliseconds; the export now writes EEGLAB's, so the file reads
  in EEGLAB with the right times. Export again any continuous .set made
  before this.
- **Area labels piled up in the continuous view.** The label of an event
  with a duration (a shaded area) was not cleared with its area, so every
  scroll or zoom step left another copy on the axes. It is now cleared
  and redrawn with the area.
- **`LEOG - 53` subtracted the number 53** where the dataset had a channel
  called 53 (FieldTrip's tutorial cap names its channels 1 to 64), giving a
  channel that looked like an EOG and was not. See Changed.

### Documentation

- **How Deconvolve calls the Unfold toolbox** is described in chapter 9 and
  in `Unfold.fitBins`: as an Unfold script does, with its results kept as
  they are. Four details of the toolbox are listed there, each checked
  against Unfold 1.3.1 and its current version: how `uf_combineWinrej` joins
  a marked stretch lying inside another, that a factor whose levels are all
  single letters cannot be built beside an event without the field (MATLAB's
  `struct2table` reads them as characters; the message now says so and
  names the factor), the edges of the artefact scan, and that a covariate's
  mean and quantiles leave out its zeros.
- **Dipole Fit and Beamformer checked against FieldTrip's tutorials**, on
  the tutorials' own EEG data (`Docs/fieldtrip.md`). The dipole fit finds
  the tutorial's pair to the last digit, and `FieldTripTutorialDipoleTest`
  keeps it so where the data are present; the beamformer puts the beta
  rebound where the tutorial's does. Along the way: FieldTrip's dipole
  tutorial, as published, scans a 1 mm grid instead of 1 cm, since
  `ft_dipolefitting` no longer passes `cfg.unit` on.
- **An epoch stops one sample before its end**, as EEGLAB's `epoch.m` cuts
  one: `epoch [-200,800] ms` at 500 Hz is 500 samples. The bin language
  reference and chapter 9 said it kept both ends; the epochs were always
  cut this way.

## V0.4.4.5 (2026-10-03)

### Added

- **Shift-drop moves a branch.** Dropping a node onto another dataset
  copies its branch there, as before. With Shift held at the drop, the
  cursor shows a move, and once the branch has been replayed onto the target
  the original is deleted, files, open plots and tree nodes, as Delete
  does. The original is kept, with a note saying why, when a grand average
  was made from one of its datasets (it would be left without its sources),
  when the drop was an overlay of two averages, or when the branch could not
  be replayed in full; a failed replay removes nothing.
- **The data-quality report cites the cleaning methods that ran.** Its
  references were fixed (Luck et al. for SME, and GEDAI whether or not it
  ran), while the text already cited PREP, ASR, AutoReject and EYE-EEG with
  no entry to look up. The list is now built when the report renders: Luck
  et al. always, and the works for each cleaning step in the provenance
  table, ICLabel for ICA, and FastICA or Infomax as AutoICA recorded the
  algorithm it decomposed with (a new `method` column). The ICA and GEDAI
  sections cite their methods in the text too.

- **Averages move up and down only, and keep it for every channel.**
  Dragging an average's plot, a single subject's or a grand average, and
  the toolbar's pan and zoom, change its amplitude axis alone
  (`InteractionOptions.LimitsDimensions`), the time axis staying as drawn;
  dragging is how zero is put where it is wanted. A zoom or pan was
  already kept while stepping channels; it now cannot shift the time axis
  along with it. Restore view returns to automatic scaling.

- **Continuous channels start at their labels.** In the continuous view,
  each channel's value at the left edge of the view is taken off before it
  is drawn (View-on-screen baseline, a new Graphics setting, on by
  default), so slow drifts and DC offsets no longer carry the traces
  across the screen as the view is zoomed and scrolled. The overlaid
  recording and the difference start at the labels too. Display only.

### Fixed

- **Magnifying a continuous recording moved channels off their rows.**
  The mag slider scaled each channel's samples but not the offset that
  centred it, so a channel with a DC level drifted away from its label as
  it was magnified. The centre is now taken off first.
- **Renaming a node left its plot under the old name.** The tab kept its
  title, and a renamed node opened afresh showed its file's name. A rename
  now retitles its tab, its tile when tiled and its window when undocked,
  and a renamed result's tab is its new name.
- **A report could draw another analysis's grand average, and a grand
  average could outlive its sources unnoticed.** A grand average is a fixed
  list of datasets; recalculating one of them refreshes it, but deleting
  one left it with its old numbers and nothing said so, and ERP & Report
  drew every grand average in the tree. So a report on one pipeline showed
  the waveforms of another, made from branches deleted since. Now:
  - ERP & Report draws only the grand averages made from the datasets it
    measured, and says so when none was;
  - Delete and Clear Other Analyses name the grand averages made from what
    they would delete, before deleting;
  - a grand average whose sources were deleted says so in its label,
    "(sources deleted)" or "(3 of 10 sources deleted)", and is still listed
    when the workspace is opened again, where it used to vanish as if it
    belonged to another study;
  - the waveform export names a grand average by its own name, not its
    label.
- **AutoICA opened EEGLAB's ICA dialog when FastICA was missing.** FastICA
  is installed when Alakazam starts, but only when its download works;
  without it AutoICA called `pop_runica` with no options, which opens
  EEGLAB's own ICA dialog in the middle of the step and blocks a batch run.
  It now runs extended Infomax (`runica`), as the manual says, without a
  dialog, and says in the command window that FastICA is missing and how it
  is installed. ICA by hand already did this.

## V0.4.4.4 (2026-10-01)

### Added

- **Filter shows its whole design, and it can be set.** Each filter shows
  its transition band, passband ripple and order beside its frequency and
  attenuation, and the notch the width of its stop band. With **Automatic**
  ticked, the default, they follow as before and stored settings replay
  unchanged; unticked, they can be entered and the rest follows as EEGLAB's
  firfilt ties them: the attenuation and the ripple are one deviation in two
  units, an entered transition band, attenuation or ripple gives the order
  `firwsord` computes, and an entered order the transition band
  `invfirwsord` gives.
- **A filter from MATLAB's Filter Designer.** Filter's fourth row opens the
  Filter Designer and takes the filter it exports (a `digitalFilter`, from
  the workspace or a MAT-file), refusing one designed in Hz for another
  sample rate. One designed in normalised frequency is read at the data's
  rate, which it then keeps for every replay. Its coefficients are kept in the step, so replay, templates and Apply
  to All need neither the app nor the workspace. A linear-phase FIR is
  applied once with firfilt, like the other filters; anything else forward
  and backward (`filtfilt`), zero-phase, as EEGLAB and FieldTrip apply an IIR
  filter, between boundaries and rejected stretches, and the dialog plots the
  squared response the data get. Every filter applied is recorded in
  `etc.alz.filter`.

- **AutoGEDAI asks for GEDAI's epoch size and sliding window**, as GEDAI's
  own dialog does: the epoch size in wave cycles (default 12) and a sliding
  window in seconds over which the threshold adapts (default Inf, one
  threshold for the whole recording). Both were fixed at those defaults
  before, and a step saved then replays with them.

- **PREP, ASR and AutoReject**, the standardised automated cleaning methods
  the field cites (Tools > 2. Artifact Rejection / Reduction). **PREP** runs
  the PREP pipeline (Bigdely-Shamlo et al., 2015): line noise at the mains
  frequency and its harmonics, bad channels found by robust statistics and
  RANSAC and interpolated, and a robust average reference; the line
  frequency defaults to 50 Hz where PREP's own is 60. **ASR** runs
  clean_rawdata's bad-channel and burst stages (Artifact Subspace
  Reconstruction), interpolates the removed channels back in their places,
  and repairs bursts, or marks them rejected rather than cutting them out;
  its criterion defaults to 20 SD. **AutoReject** implements local
  autoreject (Jas et al., 2017): a peak-to-peak threshold per channel chosen
  by cross-validation, and a consensus that rejects an epoch or interpolates
  its worst channels, deterministic and checked against a literal
  evaluation of autoreject's criterion. All three work on the scalp channels
  with a position and leave the peripherals alone, record what they did, and
  have their own table in the data-quality report's provenance section. PREP
  is downloaded on first use, after consent, pinned to v0.56.0;
  clean_rawdata ships with EEGLAB and is now on the startup plugin list.
- **A generator for new transformations**: `newTransformation('Name', ...)`
  writes the entry function (the contract, a generated dialog from the fields
  given, replay, an input check and a record in `etc.alz`), the manifest, a
  placeholder icon and its SVG source, a test class whose cases pass as
  generated, a manual section with an options table, and the entry on the
  Recalculate list. DEVELOPER.md now also states what a transformation may
  do to the dataset it is given.
- **Every major recording format opens**: European Data Format (.edf,
  EDF+), BioSemi (.bdf), GDF, Neuroscan and ANT Neuro (.cnt), EGI (.mff and
  simple binary .raw), Lab Streaming Layer (.xdf), Micromed (.trc), Nicolet
  (.e) and MNE-Python's .fif, alongside .set, .vhdr, .erp and .mat. Each is
  read by its dedicated EEGLAB reader, installed through EEGLAB's plugin
  manager the first time it is needed, with EEGLAB's File-IO route
  (FieldTrip's readers) as the fall-back. An EyeLink .edf beside a
  recording is recognised by its header and left for EyeTracking. The list
  is one registry (`rawFormats`), so a format is one entry.
- **A recording that cannot be read no longer stops the workspace from
  opening**: it is left out, and one message lists every such file and why.
- **ArtefactDetect has a flat-line detector**: a channel whose voltage stays
  within a set range (1 uV by default) for at least a set time (200 ms), at
  any offset. A channel that is exactly zero throughout is the reference and
  is not tested.

- **A library of ready-made files**, in `library/` at the root: templates
  (`library/templates`), bin scripts (`library/binscripts`) and measurement
  windows (`library/measures`), gathered from `templates/`, `binscripts/` and
  the Measure presets, which moved there. Every measurement file now says
  where its windows come from: the reference, and whether it matches it,
  partly matches, differs, has not been compared yet, or has no published
  source (the P300 and LRP sets match ERP CORE; the N400 set takes its window
  but uses Cz for CPz; the MMN set uses 150 to 250 ms for ERP CORE's 125 to
  225 ms). `library/README.md` indexes every file and the data it was written
  for, and `LibraryTest` checks that each loads, has its source and is
  indexed. `LibraryReplayTest` replays the templates on their own data, where
  it is present, and compares with the results recorded when each was
  checked (Docs/luck.md, Docs/dimigen.md, chapters 17 and 20 of the manual).
  `AutoEyeICA.alztemplate`, which was never checked against its data, is not
  in the library.
- **Reference tests against FieldTrip** (`FieldTripReferenceTest`, skipped
  when FieldTrip is not installed): the TimeFrequency ERSP against
  `ft_freqanalysis` and `ft_freqbaseline('db')`, the Coherence Map's wavelet
  coherence against `ft_connectivityanalysis('coh')`, Fourier's PSD
  against `ft_freqanalysis('mtmfft')`, and Spectral Measure's amplitude,
  phase, ITC, SNR and frame-averaged coherence against `ft_freqanalysis`
  (`mtmfft`, `mtmconvol`) and `ft_connectivityanalysis`. They agree to 0.027
  dB, 0.006, 1e-15 and, for Spectral Measure, to rounding, rejected trials
  included, and each fails on the error it is there to catch, including both
  halves of the time-frequency baseline bug fixed below.

### Changed

- **AutoGEDAI runs the newest GEDAI release**, no longer v1.7 pinned. Once
  per MATLAB session it looks up GEDAI-master's highest version tag on
  GitHub; a newer release is downloaded into a folder of its own under
  Documents/MATLAB/GEDAI, without asking again (the licence is agreed to
  before the first install only), said in the command window, and put first
  on the path, older releases staying on disk. Offline, or when the
  download fails, the newest installed release runs, and a failed update is
  not retried for every recording of an Apply to All. The release is read
  from its folder's name, which comes from the tag: GEDAI's own plugin file
  is not kept up to date (v1.7.1's says v1.7). The version that ran is
  recorded in `EEG.etc.GEDAI.version` and printed with the SENSAI score.
  The newest release is now v1.8, which changes the result: the N400 worked
  example (chapter 20) and its check in `LibraryReplayTest` were rerun with
  it, and the test now stops with a message to regenerate them when another
  release is installed.
- The Filter dialog plots only the frequency response of the ticked filters
  now; the impulse response above it is gone.
- **Time windows follow FieldTrip's rule.** Baseline, DC-Detrend's fitting
  range, ArtefactDetect's test window, Covariance, Cross Correlation, CohTopo,
  RESS, Source Estimate (and the source cluster statistics) and Spectral
  Measure's coherence window take the nearest sample at each end of a window
  in ms, the earlier one on an exact tie, as FieldTrip selects a latency
  range and ERPLAB a baseline. They took the samples inside the window, and
  Baseline the sample at or before each end. A window lying wholly outside
  the epoch is now refused, where it silently became the whole epoch (or, in
  ERP Measure, the edge sample). Where a window's ends fall between samples
  the result moves by at most one sample at each end; recalculate to bring
  older nodes in line. TimeFrequency's baseline and Deconvolve's keep the
  samples inside the window, as `ft_freqbaseline`, `newtimef` and Unfold do.
- **Baseline leaves rejected samples out of the mean**, as FieldTrip does: one
  rejected sample inside the window used to make that channel of the trial
  entirely missing.
- **DC-Detrend's fits are MATLAB's**: `polyfit` for least squares (the same
  numbers) and `robustfit` for the robust fit, which moves slightly, since
  `robustfit` adjusts for leverage and iterates to convergence where the
  hand-written fit stopped after five iterations.
- **Spectral Measure's phase is measured from the event** (time zero), as
  FieldTrip measures it. It was measured from the epoch's first sample, so
  the same response read a different phase depending on how long before the
  event the epoch started. Recalculate Spectral Measure nodes whose phase you
  report; amplitude, power, SNR, ITC, coherence and phase lag are unchanged.
- **Spectral Measure's transform and tapers are the Signal Processing
  Toolbox's** (`goertzel` at the exact frequency, `hann`, `dpss`), and so is
  the transform of the frame-averaged coherence. The numbers agree with the
  previous code to about 1e-13. Why these and not FieldTrip's `ft_freqanalysis`,
  which rounds every frequency to the epoch's grid, is set out in the manual
  and in the code.
- **CohTopo shows every bin's map in one plot**, side by side on one colour
  scale, with a tickbox per bin in a column on the right (as the ERP view has
  for its lines), instead of one map at a time behind a dropdown.

- **The generated settings dialog can hold much more**, so fewer
  transformations need a dialog of their own. A field can now be a channel
  picker (by label, with All, None and Scalp EEG), a bin picker (with
  Differences), an editable table of rows, a block of text checked when OK
  is pressed, a drop-down whose shown and stored values differ, a number with
  limits, or a live preview; and any field can be greyed out while other
  values say it does not apply. OK now asks every field whether its value can
  be used and stays open, saying why, when one cannot. Interpolate and Derive
  Channels lose their hand-written dialogs to it; Baseline gains a preview of
  its window over every channel's average; ArtefactDetect greys out the
  settings of detectors that are not ticked; the channel lists of Rectify,
  DC-Detrend, Covariance and Cross Correlation gain All, None and Scalp EEG.
- **Interpolating flagged channel-epochs is faster**: trials that share a set
  of bad channels are interpolated in one call, which gives the same result
  (the spline weights depend only on the set) at a fraction of the calls.
  ArtefactDetect's and ManualReject's interpolation benefit; AutoReject's
  cross-validation depends on it.

- **Apply Template, and DefineBins' and ERP Measure's Load..., open in the
  library** the first time in a session, and after that in whichever folder
  a file of that kind was last loaded from. They used to share one folder
  with each other and with EEGLAB, and Apply Template started in the
  workspace's Exports folder.

### Fixed

- **DC-Detrend read a continuous recording's fitting range in seconds.** The
  range is entered in ms, but a continuous recording keeps its time axis in
  seconds, so a 0 to 1000 ms range covered the first 1000 seconds. It is now
  converted first.

- **Spectral Measure's newcrossf coherence went missing after artefact
  rejection.** A rejected trial is NaN, and handed to `newcrossf` it made the
  whole coherence image NaN, so every row's coherence and phase lag were
  missing. Rejected trials are now left out first, as the other two
  estimators leave them out.

- **TimeFrequency reported power that was not there** at low frequencies. It
  computed the baseline over the start of the epoch, where the wavelet
  reaches past the data and the power comes out too low, so everything after
  it came out too high: on stationary noise, +1.3 to +1.5 dB after the
  stimulus at 4 to 6 Hz in a -200 to 800 ms epoch. Samples within half a
  wavelet of either end are now left blank, as FieldTrip leaves them, a
  frequency with no baseline clear of the edge is blank and the view says
  below which frequency, and the baseline is the dB of the mean power, as in
  `newtimef` and `ft_freqbaseline`. On short epochs the lowest frequencies are
  now blank: epoch longer for them. Recalculate time-frequency nodes made
  before this. Found by an audit of every hand-written computation against
  the toolboxes (`Docs/toolbox-audit.md`).

- **The Coherence Map's wavelet method computed coherence at the very ends
  of the epoch**, where the wavelet reaches past the data and is in effect
  shorter, so each value there mixed in neighbouring frequencies. Those
  samples are now blank by the same rule as TimeFrequency, recorded in
  `etc.alz.coherenceMap`, and a frequency whose wavelet is longer than the
  epoch is blank throughout, with the view saying below which frequency. The
  STFT and filter-Hilbert methods are unchanged. Recalculate wavelet
  coherence maps made before this.

- **A weighted grand average drew the wrong error band.** The line was the
  trial-count-weighted mean, but the band around it was the unweighted
  standard error, which belongs to a different mean. It is now the standard
  error of the weighted mean, and the pooled aSME uses the same weights.
  Unweighted grand averages, and weighted ones whose subjects kept equal
  trial counts, are unchanged. Recalculate weighted grand averages made
  before this.

- **A bin script could define the same bin number twice**, and both were
  accepted without a word, although a bin's number is how events and
  combination bins refer to it. It is now refused with a message naming the
  number. A shipped P3b bin script did this; it is removed, with two other
  drafts from the old `binscripts/` folder.

- **Export as Code wrote a ReRef that reconstructs an implicit reference as a
  plain `pop_reref`**, which drops the reconstructed channel and, under an
  average reference, subtracts a different average. Such a step now keeps
  ReRef's own call in the script, as Filter does.

- **The continuous view sometimes drew a sawtooth** that went away at the
  next zoom. Its min/max envelope was decimated for the axes' width as last
  measured, which before layout is a placeholder and after a window resize,
  a move into the tile grid or an undock is out of date; and between 2 and 8
  samples per pixel it used 8-sample buckets, up to 4 pixels wide. A line
  through buckets wider than a pixel zigzags. The envelope is now decimated
  for at least the widest screen, and no bucket is wider than a column: the
  samples are reduced directly where the pyramid's finest level is too
  coarse, and its buckets are merged to one per column elsewhere, which also
  draws fewer vertices than before.
- **The Reports tree listed the reports of every workspace** sharing the
  same Exports folder. A report now records the workspace that rendered it
  (its Raw folder), and each workspace lists its own; a report made before
  that is judged by the recordings its tables name. Grand averages were
  already scoped this way.
- **Recalculate on a step under a grand average recalculated the grand
  average.** A Filter run on a grand average keeps the grand average's record
  in its data, and that record was read as "this node is a grand average", so
  Recalculate reopened the subject list instead of the filter's settings. The
  grand average is now told by its place in the tree (the top-level node),
  and a step under it recalculates as that step. An Average under a grand
  average no longer offers Recalculate at all.
- **Steps under a grand average came back after reopening the workspace.**
  They were saved in a folder named after the grand average, like every
  node's children, but only the grand averages themselves were read back.
- **Derive Channels on an average could not be shown**: the step added the
  channel to the data but not to the average's standard error and aSME, and
  the waveform view failed with "Arrays have incompatible sizes". Every
  transformation's result now has those arrays (and the interpolation mask)
  brought in step with its channels as it returns (`TransTools.
  AlignChannelCompanions`, run by `TransTools.invoke`), so the same holds
  for Select Data, Channel Editor and any plugin, and a node saved before
  the fix draws too. A derived channel's error on an average is unknown and
  drawn without a band; derived before Average, it gets its own.
- **A failed step no longer leaves a node behind.** A result is saved as a
  node before it is drawn; when the drawing (or the saving) failed, the node
  stayed, looking like an unchanged copy of its parent. It is now taken out
  again, and the step either completes or leaves no trace.
- **The error dialog says what failed.** It used to read "could not run on
  this dataset" and suggest the data was of the wrong kind whatever
  happened. It now tells a failed step from a failed drawing of its result
  (and says the fault is then the view's), names the kind and shape of the
  dataset concerned, keeps the "wrong kind of data" hint for the errors
  data of the wrong shape produces, and calls any other unanticipated error
  a defect rather than the user's data.
- **The cluster statistics report printed its significance level as
  `\(\alpha\)`**, and the data-quality report its chi-square the same way.
  They were written as TeX math, which is drawn by MathJax, and MathJax does
  not run in the app's report viewer (nor offline). The reports now print
  the letters themselves (α, χ²), from one place (`ReportDoc.symbol`), and a
  test fails on TeX math in any report source. Reports are also written and
  read explicitly as UTF-8.
- **AutoGEDAI silenced every MATLAB warning for the rest of the session.**
  GEDAI v1.7 switches all warnings off before its wavelet stage and never
  switches them on again, so after one AutoGEDAI run no warning was shown,
  Alakazam's own notes included (RESS's empty components, the photodiode
  lag, event edits that did not apply). AutoGEDAI now puts the warning
  state back as soon as GEDAI returns, or stops with an error. Found by the
  test suite's new warning guard, which named LibraryReplayTest: its N400
  template runs AutoGEDAI.
- **Eight tests failed in a full run on a warning the code still gives.** A
  toolbox that switches every warning off around a call and on again after
  it (EEGLAB's `topoplot`, ERPLAB's studio functions) leaves them all off
  when the call stops with an error in between, and a warning that is off is
  not issued, so `verifyWarning` saw none. A test that checks a warning now
  turns it on for itself (`EnabledWarningsFixture`), and `runAlakazamTests`
  restores the warning state after any test class that changed it and names
  that class as it happens and at the end of the run
  (`WarningStateGuardPlugin`).

### Documentation

- **Chapter 20's N400 worked example has numbers that can be reproduced.**
  Its table and statistics could not be: the code of the day they were
  written, the template, the data and GEDAI all give other values, the run
  they came from was not recorded, and the table and the difference bin
  below it disagreed with each other. Both are now from one recorded run,
  rendered by **ERP & Report**; `src/help/examples/reproduceN400Example.m`
  repeats that run, report and all, and `LibraryReplayTest` checks the table
  and the difference bin against it. The Friedman test it quoted is gone, as
  the report no longer runs one; the Bayes factors are given instead.
- The documents in `Docs/` are brought up to date: the transformation
  provenance re-verified for all 35 transformations, the RIFT companion with
  RESS and the current templates, and the Luck companion with the current
  ribbon, report and data download. The fifth pass of the capability review
  is added as `Docs/where-alakazam-stands.md`.
- **Why each computation is Alakazam's own, or a toolbox's.** Every
  transformation that computes something a toolbox also computes now says,
  in its code (a TOOLBOX OR OWN CODE paragraph in its header) and in its
  manual section, which toolbox that is, why the computation is kept or
  handed over, and what holds it to the toolbox. Writing them down corrected
  two claims (Cross Correlation is checked against a per-lag calculation, not
  `xcorr`, which normalises differently; DC-Detrend is now also checked
  against `detrend`) and raised two decisions, since taken: Baseline's window
  rule and DC-Detrend's fits (under Changed).

## V0.4.4.3 (2026-09-28)

### Documentation

- The manual and the README cite Pütz, Span & Lorist (2025) again, the
  protocol whose workflow Alakazam follows; it had been lost when the
  README became a landing page. The manual now also cites de Cheveigné &
  Nelken (2019) on reporting filters, Dimigen (2020) on ICA for free
  viewing, and Dandekar et al. (2012) on overlapping saccade responses.

### Added

- The Filter dialog plots the impulse response of the ticked filters
  together under the three filters, with its length, from the same kernels
  the step applies, and redraws it as the settings change.
- Below it, at the bottom of the dialog, the Filter dialog plots the
  frequency response of the ticked filters together: the gain in dB from
  0 Hz to the Nyquist frequency, with a dotted line at -6 dB where each
  cutoff sits. It is the gain of the same kernels, and is shown in global
  mode only, like the impulse response.
- The continuous view marks every sample with a small filled circle once it
  is zoomed in far enough that each sample has two pixels or more to itself;
  an overlaid recording is marked by its own sampling rate.
- **An averaged spectrum overlays its bins**, as the ERP plot does: a
  tickbox per bin beside the plot, each ticked bin a line in the colour it
  has in the ERP plot, with its standard-error band (the ERP plot's own
  confidence-interval settings). With two bins ticked, **Difference** draws
  the first minus the second, **Swap** reverses it, and **Ratio in dB** draws
  their ratio in decibels (10·log10 for a power, 20·log10 for an
  amplitude); with the phase shown, the difference is the phase of one
  relative to the other.
- **Overlay on plot works on spectra**, as on ERPs: right-click an averaged
  spectrum, or a Welch spectrum of a continuous recording, and choose
  Overlay on plot, or drop one averaged spectrum onto another. Channels are
  matched by name and each spectrum keeps its own frequencies; overlaid
  lines are named by what sets their datasets apart, drawn underneath and
  paler (Overlay opacity), and taken off with Remove overlay. Difference
  and Ratio in dB compare any two ticked lines, of one dataset or two, the
  second interpolated onto the first's frequencies. A spectrum in another
  unit, or single-trial spectra, are refused with the reason.
- **Log scale** in the spectrum view draws the magnitude on a logarithmic
  axis, six decades deep; it is off by default. On a log scale the y zoom
  keeps the bottom of the axis and brings its top down.
- Fourier and Welch record what their spectrum holds (`EEG.SpectrumUnit`,
  Fourier's Output, or PSD for Welch), which Average keeps. The spectrum
  view labels its axis with it and takes the right factor for a ratio in
  dB; a spectrum computed before this has no label and no ratio until it is
  recalculated.

- **Deconvolve warns about events locked together.** When an event in no
  bin is modelled and keeps a nearly constant lag to a bin or to another
  modelled event (a fixation 12 ms after its saccade), the dialog lists a
  warning in the model and raises an alert naming the pair and the lag, and
  the fit notes it; if the solver then does not converge, its note names
  the pair as the likely cause. Such a pair makes the design nearly
  collinear, which was the likely reason for a reported "did not converge".
  Unticking the event clears the warning.

### Changed

- **The spectrum view picks the channel with a dropdown above the plot**, as
  the other views do, instead of a row of step and pan buttons below it. On
  single-trial spectra a second dropdown picks the trial and names its bin;
  an averaged spectrum's bins are tickboxes instead (above). The keys and
  the mouse wheel still step, and the dropdowns follow them. The zoom
  sliders stay; the plot's toolbar pans.
- **The Spectral Measure view picks the channel and the bin with dropdowns
  above the plot**, as the spectrum view and the other views do, instead of
  a row of step and pan buttons below it; the bin dropdown is left out when
  there is one bin. The keys, the mouse wheel and a focus shared from
  another view still step, and the dropdowns follow them. The zoom sliders
  stay; the plot's toolbar pans, and the x zoom keeps a pan made with it.
- The spectrum view still fills the frequency bands under the curve when
  one spectrum is drawn (from the bottom of the axis on a log scale), and
  shades them as pale stripes behind the lines when there are several, or
  a difference, where there is no one curve to fill under.
- `src/help/node_modules/` and `src/help/dist/`, left behind by the old help
  builder, are removed from the repository (a clone that had built the old
  help page had committed them) and ignored again, so they do not show up
  as new files after a pull.
- The Photodiode picture in the manual shows a recording with a diode
  patch; it is taken by hand, so the capture tool no longer makes it.
- **Fourier, Welch, TimeFrequency and Coherence Map show their progress in
  the app's own busy dialog**, as a bar that fills with the percentage done
  and the time left, instead of in a separate small window. The dialog
  turns back into its spinner when the computation is done. Run from a
  script or a test, with no app, they show nothing. The old window
  (`TransTools.progressbar`, from 2004) is removed.

### Fixed

- Dropping one averaged spectrum onto another replayed Average onto an
  average, which could only fail; it now overlays the two, as dropping one
  ERP onto another does.
- **Fourier's Complex output had the phase of every coefficient the wrong
  way round**: it stored the complex conjugate of each spectrum, because
  the transform was transposed with `'`, which conjugates. A cosine starting
  at phase φ read -φ. The magnitudes (Volt, Power, the densities, PSD) were
  never affected. Complex nodes computed before this fix keep the old sign
  until they are recalculated.
- **The Fourier view's phase (the P key) is wrapped to -π to π and drawn as
  points.** It was unwrapped across frequency, which piled up the ramp that
  comes from measuring phase from the segment's first sample: on a long
  recording, a straight line reaching 10^4 to 10^5 radians by 100 Hz. It was
  also drawn on an axis that started at 0, and its label stayed on the axis
  after switching back to the magnitude.
- The Filter dialog did not open for settings that stored a filter which is
  off with a frequency or attenuation of 0, as a script does; it now falls
  back to the defaults for those fields.
- **ReRef with an Average reference and a reconstructed implicit reference
  left the reference site out of its own average.** The channel is now added
  as a flat zero before re-referencing, as EEGLAB advises, so N recorded
  channels and the reference are averaged as N + 1 sites and the channels
  sum to zero. Before, the subtracted average was (N + 1)/N of what it
  should be (3% too large at 32 channels). Specific-channel references are
  unchanged.
  Nodes computed before this fix keep the old result until recalculated.
- **Fourier's Other resolution no longer drops samples.** A spacing coarser
  than the segment's own made the transform shorter than the segment, which
  used only its first samples, silently: at 200 Hz, a 1 s segment and 2 Hz,
  the first 128 of 200. The transform is now padded to at least the
  segment's length, so such a spacing gives the same spectrum as Max.
- The time-frequency and coherence views leave a cell with no value blank,
  as the ERP image already did for a rejected trial, instead of drawing it
  as the strongest decrease or as no coherence.

## V0.4.4.2 (2026-09-28)

### Added

- **Overlay on plot**, in a node's right-click menu: draws an average's
  waveforms on the ERP plot in view, from either tree, to compare two
  subjects, two conditions, or the same average before and after a step; or
  a continuous recording under the continuous recording in view, each
  channel in the lane of the channel with the same name, as a grey ghost.
  Its **Difference** draws, in each lane, the recording minus the overlaid
  one: what a filter or a cleaning step removed.
- **Difference**: with exactly two lines ticked, the ERP plot draws the
  first minus the second (**Swap** reverses it), interpolating when the two
  were sampled differently.
- **Overlay opacity**: overlaid datasets are drawn underneath the plot's own
  and paler, by a slider below the tick boxes. **Remove overlay** takes them
  off again.
- The ERP plot keeps a zoom or pan made with its toolbar while channels are
  stepped and lines ticked; **Restore view** returns to automatic scaling.

### Changed

- Overlaid ERPs are matched by channel name and drawn on their own time
  axes, so a resampled or re-referenced average overlays the original; two
  datasets with no channel or time in common are refused with the reason.
  Their lines are named by what sets the datasets apart in the tree.

### Fixed

- A right-click on a tree node also clicked it, so the node was plotted and
  its plot brought to the front before the menu opened. Only the left button
  clicks now; the right-click still selects the node for its menu.
- Overlaying two averages whose channels were in different orders drew
  different electrodes on one plot, since channels were matched by position.
- Dropping an average onto an average of another shape replayed Average
  onto it, which could only fail, instead of saying why they cannot be
  overlaid.

## V0.4.4.1 (2026-09-27)

### Documentation

- **Three documents instead of one.** The README is now a short landing
  page; the user manual moved into a Quarto book (`manual/manual.qmd`),
  rendered as a self-contained HTML page (which the Help button shows) and as
  a PDF; the architecture, plugin contract, testing and release notes moved
  into `DEVELOPER.md`; and this changelog took the history that had
  accumulated in the README.
- **Every transformation has a section in the manual**, with its method and
  the literature behind it, every option and its default, a picture of its
  dialog and, where it produces one, of its result.
- **The manual's pictures are regenerated from the running application** by
  `src/help/capture/captureManualImages.m`, on the datasets in `DATA.md`, in
  scratch workspaces that leave every real workspace untouched.
- The bibliography is a BibTeX file (`manual/references.bib`) and the manual
  cites it throughout.
- **Help shows the manual.** The in-app help page is the rendered manual,
  prepared on the first press of Help (a release ships it ready-made; a clone
  renders it with Quarto). Without Quarto, Help offers the PDF manual or the
  README. The Node.js help builder is gone. The manual's maths is MathML, so
  the page needs nothing from the internet.
- The PDF manual (`manual/manual.pdf`) is committed, and attached to each
  release.

### Added

- **An `epoch` statement in the bin language**: `epoch [-200,800] ms` in a
  script sets the epoch, so a script, a `.binscript` or a template carries
  its own. It wins over the dialog's epoch fields, and the run's summary
  says so when they differ. Deconvolve ignores it.
- **The data-quality report shows rectification**: the mode, which channels,
  and whether single trials or the average were rectified.
- **Rejection breakdown** is a small dialog with a table, instead of an
  alert.

### Changed

- `onApplyTemplate` takes an optional template file, so a script can apply a
  template without the file picker.
- Text before the first statement of a bin script, other than comments, is
  refused with an explanation, where it used to be dropped without a word.
- Recordings taken out of the study under **Grouping** are marked
  "(not in study)" in Define Grand and the cluster dialogs, and the cluster
  dialogs no longer select them.
- The Spectral Measure view keeps the selected bin, as well as the channel,
  when another node is opened.

### Fixed

- **Average**: the standard error, the aSME and the trial count included
  rejected trials. Averages computed before this fix keep the old values
  until they are recalculated.
- **TimeFrequency**: one rejected trial made the whole ERSP map NaN.
- **Coherence Map**: one rejected trial made a channel's coherence NaN.

## V0.4.4 (2026-09-25)

### Added

- **Deconvolve**: regression-based, overlap-corrected ERPs through the Unfold
  toolbox (Ehinger & Dimigen, 2019). Bins in `DefineBins`' language, a
  formula per bin in Unfold's notation (linear terms, factors, splines,
  circular splines, interactions), and three results: one waveform per bin,
  overlap-corrected single trials, or the model's terms at chosen values.
  Every bin is evaluated at the same values of a term, so a covariate that
  differs between bins does not show up as a difference between them.
- **EyeTracking**: joins an EyeLink recording onto the EEG through EYE-EEG
  (Dimigen et al., 2011), refusing a join whose synchronisation is poor and
  reporting its quality.
- **ERP images sort** by the latency of the next or previous event of any
  type, by reaction time, or by any numeric event field, with the sort value
  drawn across the image; a bin selector and a colour range control.
- **RESS**: rhythmic entrainment source separation (Cohen & Gulbinaite,
  2017), one spatial-filter component per tagging frequency, with its null in
  the spectral report; checked against the authors' own code.
- The frame-averaged coherence estimator, now the default for Spectral
  Measure, Coherence Topography and the Coherence Map, agreeing with EEGLAB's
  `newcrossf`.
- **Apply to All Raw Files** runs several recordings at once with the Parallel
  Computing Toolbox.
- Templates for Ehinger & Dimigen's Figure 11 (face task) and for reading
  data.

### Changed

- The statistical report runs one test per comparison rather than a battery,
  with Bayes factors for mixed models.
- **Clear WorkSpace** asks for a normal clear or a deep clean.
- The reports' R code moved out of MATLAB string literals into template
  files.
- Caches are written uncompressed, with the MAT version chosen by size.

### Fixed

- Coherence frequency is read from the reference channel, not from the EEG
  average.
- Deconvolve reads a covariate from its own event, not from another event at
  the same sample.

## V0.4.3.12 (2026-09-14)

### Added

- **Derive Channels**: channel arithmetic (`let LRP = C3 - C4`) as a
  transformation of its own.
- **Collapse Hemispheres**: contralateral and ipsilateral waveforms for an
  N2pc or LRP across every lateral pair at once.
- A template per chapter of Luck's *Applied ERP Data Analysis*.
- **Rejection breakdown**: which artefact detector rejected which trials,
  on right-click and in the data-quality report.
- The manual component selector shows ICLabel's verdict per component.

### Changed

- Epoch time-locking truncates the latency, as EEGLAB and ERPLAB do; with
  that, the N400 chain reproduces Luck's published erpset to 0.0004 µV.
- Channel Editor looks positions up in any electrode template, not only 10-5.
- Recalculate is offered for six more transformations.

### Fixed

- Two bugs found by validating against Luck's published stage outputs, and
  `areaMode` is honoured in fractional area latency.

## V0.4.3.9 (2026-09-11)

### Added

- An **Update** button that checks GitHub for a newer release and applies it
  on the next start.
- Photodiode: falling edges, trigger ranges, onsets timed to the foot of the
  edge, and a preview drawn as a signal view.
- The running version in the title bar.

## V0.4.3.6 (2026-09-10)

### Added

- A Getting started chapter.
- **Undock** a plot into a window of its own; **Close others** on the tab menu.
- **Open in Word** in the report view.
- A quick test suite alongside the full one.
- The channel and bin a user is looking at follow them between views.

### Changed

- The Help button builds its own page instead of printing build commands.

## V0.4.3.5 (2026-09-08)

### Added

- **Source-space cluster statistics** (dSPM or sLORETA on a template cortical
  sheet, TFCE, a compiled kernel), with a report written to the COBIDAS MEEG
  checklist.
- **Source Estimate**: the inversion as a stored, reusable node.
- **EventEditor** and **Photodiode**.
- `Docs/transformation-provenance.md`.

### Changed

- Fourier gained a Complex output.
- Artefact detection no longer tests, or interpolates, the eye channels.
- Every window opens where its title bar can be reached.

## V0.4.3.3 (2026-08-29)

- `TransTools.invoke`, the single checked entry point for every
  transformation.
- ERPLAB bin-descriptor import for DefineBins.

## V0.4.3 (2026-08-29)

- **Export as Code**: the whole workspace as a runnable MATLAB script.
- The design editor (groups, persons, sessions) and a report refactor.

## V0.4.2 (2026-08-28)

- An About dialog; safer cache handling; grand-average candidate selection.

## V0.4.1 (2026-08-27)

- Interpolated channel loss is tracked into the data-quality report.

## V0.4.0 (2026-08-27)

- **Data Quality Report** and the in-app help page.
- A release workflow and a Quarto report test suite.

## V0.3.1 (2026-08-24)

- EEGLAB `.set` export, the DefineBins editor, ManualReject improvements, and
  the Luck example data download.

## V0.3.0 (2026-08-21)

- **Cluster Statistics** (FieldTrip-based cluster permutation testing).
- **Quarto statistical reports**, design-aware, with mixed models and Bayes
  factors; person and session metadata.
- **Measure**: areas, fractional latencies, per-window baselines, derived
  channels. **Spectral Measure**, **Coherence Map**, **Coherence Topography**,
  **TimeFrequency**.
- Templates: **Save Template** and **Apply Template**, and batch replay.
- ERPLAB erpset import and export; the **Filter** transformation; the
  ribbon's overflow groups.

## V0.2.0 and earlier

The application's first versions (2022 to 2024): the tree of datasets with
replayable transformations, built on EEGLAB, in a Java-based window shell
that later MATLAB releases retired (see `migration.md`).
