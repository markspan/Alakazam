function qmdText = generateQuartoReport(entries, csvFileName, sourceEstimates, grandAverageCsv, trialCsv, spectraCsv, coherenceCsvs)
%GENERATEQUARTOREPORT  A design-aware Quarto (.qmd) report for an exported
%   measurements CSV: rendering it (self-contained HTML) produces a short,
%   APA-styled results report -- APA-formatted tables (gt) with a caption
%   under each test, a reading guide and a closing summary in prose, and
%   embedded plots -- rather than a plain R console script.
%
%   This file chooses the sections and puts the document together. What the
%   report is about (its kind, design, conditions and measures) is worked out
%   once, by reportContents, and read from there by everything else. The
%   sections are one file each in +ReportSections: the preamble, the reading
%   guide, one per statistical design, the closing summary. What every Alakazam
%   report shares (YAML header, package bootstrap, APA helpers) is in +ReportDoc.
%
%   WHAT EACH DESIGN GETS (see the section builders for the exact calls):
%     - 1 ordinary bin, no groups: descriptive statistics only -- no
%       comparison is possible.
%     - 1 ordinary bin, 2+ groups: a between-subjects test (Welch t /
%       Welch ANOVA + Games-Howell), betweenSection.
%     - 2 ordinary bins, nothing else: a paired t-test + Cohen's dz, and a
%       Wilcoxon signed-rank test + rank-biserial r beside it. The Shapiro-Wilk
%       p describes the differences and chooses nothing.
%     - Any other multi-bin design: lmmSection, a linear mixed model whose
%       fixed effects come from the plan -- bin, bin * group, bin * session,
%       or (bin + session + group)^2 (every main effect and every two-way
%       interaction; the three-way is deliberately omitted). Random effect
%       (1 + bin | person_id) where a person has replicates of a condition (the
%       session designs, which also get (1 | person_id:session)), otherwise an
%       intercept with the Huynh-Feldt p beside the model's; and a simpler FIXED
%       structure, with the reason printed, when the recordings cannot support
%       session.
%     - Each COMBINATION (difference) bin, separately: a one-sample t-test
%       and a Wilcoxon beside it against zero, on one value per person, never folded into
%       the omnibus test above, since a combination bin is computed from the
%       OTHER bins' waveforms, not an independent condition, so including it
%       there would be statistically invalid.
%
%   An LMM rather than a repeated-measures ANOVA, throughout: a subject
%   missing one bin still contributes their other bins instead of being
%   dropped from the whole channel. Grouped by person rather than by
%   recording, so a person measured in two sessions counts once.
%
%   Every block's own key p-value also feeds one final cross-report summary
%   table, where the primary tests are BH/FDR-corrected together across
%   every channel x window x measure the export produced; the secondary ones
%   (combination bins, single-trial models) are listed uncorrected.
%
%   Results are tables, not narrated sentences: descriptives, then the one
%   test chosen for the comparison, with a one-sentence caption saying what
%   that test tests (testCaption).
%
%   ENTRIES is the struct array Alakazam.collectEntriesWithField produces:
%   one element per dataset, carrying .subject, .datasetType
%   ('subject'/'grand_average'), .group, .person, .session and a loaded
%   .EEG. ENTRIES(1).EEG supplies the bin structure (EEG.bindesc) plus
%   either EEG.measurements (an ERP export -- see measureRowTypes) or
%   EEG.spectralMeasures (a Spectral export -- see spectralBlocks),
%   auto-detected from whichever field is present, so onExportMeasurements
%   and onExportSpectral call this the same way. The remaining fields carry
%   the design, and reach the generated R through the CSV.
%
%   CSVFILENAME is the bare file name the report's own read_csv() call
%   references, relative to where the report itself is written.
%
%   SOURCEESTIMATES is optional: generateSourceEstimateReportAssets' own
%   return value (a struct array, possibly empty/omitted). When non-empty,
%   a "Source Estimate (Exploratory)" section is appended after the
%   statistical summary, built by ReportSections.sourceEstimateSection --
%   pure markdown (pre-rendered images, pre-computed fit percentages), so
%   it adds no R or FieldTrip dependency here.
%
%   GRANDAVERAGECSV, TRIALCSV and SPECTRACSV are optional too: the names of the
%   files exported beside the measurements, '' for one that was not. COHERENCECSVS
%   is a struct of such names, .Trace, .Map and .Reference, with .Channels the
%   channels to draw. Each adds the sections made from it.
%
%   Rendering needs a working Quarto installation (https://quarto.org) and
%   R with tidyverse, rstatix, coin, ggpubr, gt, lme4, lmerTest, emmeans,
%   performance, effectsize and BayesFactor -- the setup chunk installs
%   whichever are missing on the first render.
%
%   See also REPORTCONTENTS, DERIVEDESIGN, REPORTDESIGNPLAN, DESIGNRECORDS,
%   EXPORTMEASUREMENTSCSV, EXPORTSPECTRALCSV, MEASUREROWTYPES,
%   GENERATESOURCEESTIMATEREPORTASSETS, REPORTSECTIONS.SOURCEESTIMATESECTION.
    if nargin < 3; sourceEstimates = []; end
    if nargin < 4; grandAverageCsv = ''; end
    if nargin < 5; trialCsv = ''; end
    if nargin < 6; spectraCsv = ''; end
    if nargin < 7 || isempty(coherenceCsvs)
        coherenceCsvs = struct('Trace', '', 'Map', '');
    end
    files = struct('measurements', csvFileName, 'grandAverages', grandAverageCsv, ...
        'trials', trialCsv, 'spectra', spectraCsv, 'coherence', coherenceCsvs);

    contents = reportContents(entries);
    results = resultSections(contents, files);
    uses = @(marker) any(contains(results, marker));
    parts = [ ...
        {ReportSections.preamble(contents, files)}, ...
        {ReportSections.readersGuide(contents.title, uses('bf10_ttest('), uses('bf10_effect('))}, ...
        methodNotes(contents, entries), ...
        results, ...
        {ReportSections.summarySection(contents.title)}];
    parts = ReportDoc.uniqueChunkLabels(parts);

    % After the summary, since neither carries a test: the source estimates are
    % exploratory, and the time-resolved coherence describes the recording
    % rather than any one window, so it comes once.
    parts = [parts, sourceSections(sourceEstimates), timeResolvedCoherence(coherenceCsvs)];

    qmdText = char(strjoin(parts, [newline newline]));
end

% ======================================================================= %
function sections = resultSections(contents, files)
%RESULTSECTIONS  The figures and tests, window by window (or frequency by
%   frequency) and measure by measure.
    sections = {};
    if isempty(contents.ordinaryLabels)
        sections = {noConditionsSection()};
    end
    for block = contents.blocks
        sections = [sections, blockFigure(block, contents, files)]; %#ok<AGROW>
        for type = block.measureTypes
            sections = [sections, ...
                conditionSection(block.label, type{1}, contents), ...
                singleTrialSection(block.label, type{1}, contents, files), ...
                combinationSections(block.label, type{1}, contents)]; %#ok<AGROW>
        end
    end
end

function text = noConditionsSection()
%NOCONDITIONSSECTION  Said when every bin is a combination bin, so that a
%   reader does not look for a comparison that is not there.
    text = strjoin({ ...
        '## Condition comparison', ...
        '', ...
        ['This design has no ordinary condition bins: every bin defined for it is a ' ...
         'combination (difference) bin. There is therefore nothing to compare between ' ...
         'conditions, and no omnibus section appears below. The combination bins ' ...
         'themselves are analysed in full, each in its own section.'], ...
        '', ''}, newline);
end

function sections = blockFigure(block, contents, files)
%BLOCKFIGURE  The waveform of a time window, or the spectrum around a
%   frequency: once per block, since every measure of it is read off the same
%   curve. Only one of the two files is written for any export. A band has
%   none: its measure is induced power, which an evoked spectrum averages away.
    sections = {};
    if isempty(contents.ordinaryLabels)
        return;
    end
    if ~isempty(files.grandAverages)
        sections{end + 1} = ReportSections.waveformSection(block.label, contents.ordinaryLabels, files.grandAverages);
    end
    if ~isempty(files.spectra) && ~isequal(block.measureTypes, {'induced_power'})
        sections{end + 1} = ReportSections.spectrumSection(block.label, contents.ordinaryLabels);
    end
end

function sections = conditionSection(label, measureType, contents)
%CONDITIONSECTION  The section for the ordinary bins that this design calls
%   for (see the header), {} when there are none. An angle (isCircularType) gets
%   its own, whatever the design: a t-test, a mixed model or a mean says nothing
%   about values that wrap at +/-pi.
    bins = contents.ordinaryLabels;
    if ReportSections.isCircularType(measureType)
        text = ReportSections.circularSection(label, measureType, bins);
    elseif isempty(bins)
        sections = {};
        return;
    elseif isscalar(bins) && contents.hasGroups
        text = ReportSections.betweenSection(label, measureType, bins{1});
    elseif isscalar(bins)
        text = ReportSections.descriptiveSection(label, measureType, bins{1});
    elseif numel(bins) == 2 && ~contents.useLmm
        text = ReportSections.pairedSection(label, measureType, bins{1}, bins{2});
    else
        text = ReportSections.lmmSection(label, measureType, bins, contents.plan);
    end
    sections = {text};
end

function sections = singleTrialSection(label, measureType, contents, files)
%SINGLETRIALSECTION  The single-trial model, beside the averaged one and never
%   instead of it: the two answer one question from different data.
    sections = {};
    if ~isempty(files.trials) && numel(contents.ordinaryLabels) >= 2 && ...
            ~ReportSections.isCircularType(measureType)
        sections = {ReportSections.singleTrialSection(label, measureType, contents.ordinaryLabels)};
    end
end

function sections = combinationSections(label, measureType, contents)
%COMBINATIONSECTIONS  One section per combination bin. With groups, a latency is
%   compared between them but not against zero, and an angle is not tested at all
%   (see isDescriptiveOnlyType and isCircularType).
    sections = cell(1, numel(contents.comboBins));
    for k = 1:numel(contents.comboBins)
        bin = contents.comboBins(k);
        if contents.hasGroups
            sections{k} = ReportSections.comboSectionGrouped(label, measureType, bin.label, bin.recipeText, ...
                ~ReportSections.isDescriptiveOnlyType(measureType), ~ReportSections.isCircularType(measureType));
        else
            sections{k} = ReportSections.comboSection(label, measureType, bin.label, bin.recipeText);
        end
    end
end

function notes = methodNotes(contents, entries)
%METHODNOTES  How the values of a spectral report were estimated, before any
%   result that quotes one: the coherence, the in-phase amplitude and its lag,
%   the RESS components and their null, and the frequencies read from each
%   recording. Each is left out when the report has no such value.
    notes = {};
    if ~strcmp(contents.title, 'Spectral')
        return;
    end
    notes = {ReportSections.coherenceMethodText(entries), ReportSections.inPhaseMethodText(entries), ...
        ReportSections.ressSection(entries), ReportSections.individualFrequencySection(entries)};
    notes = notes(~cellfun(@isempty, notes));
end

function sections = sourceSections(sourceEstimates)
    sections = {};
    if ~isempty(sourceEstimates)
        sections = {ReportSections.sourceEstimateSection(sourceEstimates)};
        sections = sections(~cellfun(@isempty, sections));
    end
end

function sections = timeResolvedCoherence(files)
%TIMERESOLVEDCOHERENCE  The coherence over time, when either file was written.
    sections = {};
    written = @(field) isfield(files, field) && ~isempty(char(string(files.(field))));
    if isstruct(files) && (written('Trace') || written('Map'))
        channels = {};
        if isfield(files, 'Channels')
            channels = files.Channels;
        end
        sections = {ReportSections.coherenceSection(channels)};
    end
end
