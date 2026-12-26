function text = individualFrequencySection(entries)
%INDIVIDUALFREQUENCYSECTION  The frequencies each recording's peak() and cog()
%   fundamentals found, in a table, with where each band was placed. '' when no
%   entry's Spectral Measure read a fundamental from its data.
%
%   WHY IT IS IN THE REPORT. A band written iaf-2 .. iaf+2 sits somewhere else
%   in every recording, and every number in the sections below is read from
%   it. A reader has to be able to see where: an individual alpha frequency of
%   7.1 Hz is a different finding from one of 10.4 Hz, and a recording whose
%   search found no peak high enough was measured over the canonical band
%   instead (Spectral Measure falls back to the middle of the range). Until
%   this section the frequencies were printed while the analysis ran and
%   otherwise reached the report only as a column of the CSV, and which
%   recordings had fallen back not at all.
%
%   Read from EEG.etc.alz.spectralMeasure.peaks, which SpectralMeasure writes
%   per recording (name, kind, range, channels, hz, height, above, fallback).
%   Grand averages are left out: their peaks are found on averaged data and
%   describe no one. A result made before peaks were kept has none, and is
%   simply absent from the table.
%
%   The numbers are formatted here, in MATLAB, rather than by the report's
%   table helper, which shows three decimals: a frequency to two and a height
%   to one are what the measurement supports.
%
%   See also SPECTRALMEASURE, SPECTRALFREQSPECS, GENERATEQUARTOREPORT.
    text = '';
    rows = strings(0, 7);
    definitions = {};
    bands = {};
    fallbacks = {};
    found = [];
    for i = 1:numel(entries)
        if ~strcmp(char(string(TransTools.FieldOr(entries(i), 'datasetType', 'subject'))), 'subject')
            continue;
        end
        record = peakRecord(entries(i).EEG);
        if isempty(record.peaks)
            continue;
        end
        if isempty(definitions)
            definitions = cellfun(@describe, num2cell(record.peaks), 'UniformOutput', false);
            bands = record.bands;
        end
        recording = char(string(entries(i).subject));
        for k = 1:numel(record.peaks)
            p = record.peaks(k);
            [status, height] = statusOf(p);
            rows(end + 1, :) = [string(recording), string(p.name), string(p.kind), ...
                string(sprintf('%.2f', p.hz)), string(height), string(widthOf(p)), string(status)]; %#ok<AGROW>
            if isFallback(p)
                fallbacks{end + 1} = sprintf('%s (%s)', ReportSections.mdLit(recording), p.name); %#ok<AGROW>
            elseif isfinite(p.hz)
                found(end + 1) = p.hz; %#ok<AGROW>
            end
        end
    end
    if isempty(rows)
        return;
    end

    lines = ReportDoc.lines([{ ...
        '## Individual frequencies' ...
        '' ...
        ['Some frequencies in this report were read from each recording''s own spectrum rather than ' ...
         'fixed in advance: ' strjoin(definitions, '; ') '. ' bandSentence(bands) ...
         'Each spectrum was modelled as specparam models it (Donoghue et al., 2020): Welch ' ...
         'spectra within the epochs, a straight 1/f background in log power against log frequency ' ...
         'fitted over 2 to 40 Hz, and the peaks above it as Gaussians, a peak counting only when it ' ...
         'stands out from the residual noise as well. The table gives, for every recording, the ' ...
         'frequency found, how many times the background its peak stood, how wide it was, and ' ...
         'whether it was used.'] ...
        '' ...
        summarySentence(found, fallbacks) ...
        '' ...
        '```{r}' ...
        '#| label: individual-frequencies' ...
        '#| results: asis' ...
        ['ifreq <- tibble(Recording = ' rVector(rows(:, 1)) ','] ...
        ['                Fundamental = ' rVector(rows(:, 2)) ', Method = ' rVector(rows(:, 3)) ','] ...
        ['                `Frequency (Hz)` = ' rVector(rows(:, 4)) ','] ...
        ['                `Height (x background)` = ' rVector(rows(:, 5)) ','] ...
        ['                `Width (Hz)` = ' rVector(rows(:, 6)) ','] ...
        ['                Used = ' rVector(rows(:, 7)) ')'] ...
        'cat(as_raw_html(blank_missing(apa_gt(ifreq, "Frequencies Read from Each Recording"))))' ...
        ['cat("\n*Frequency: the value each band in this report was placed with. Height: the peak''s ' ...
         'power over the fitted 1/f background at its centre. Width: its full width at half maximum. ' ...
         'Both blank for cog(), which takes no peak, and where no peak was clear enough to use.*\n\n")'] ...
        '```' ...
        ''}]);
    text = strjoin(lines, newline);
end

% ======================================================================= %
function record = peakRecord(EEG)
%PEAKRECORD  A recording's peak log and band rows ('' when it has none).
    record = struct('peaks', [], 'bands', {{}});
    sm = TransTools.FieldOr(TransTools.FieldOr(TransTools.FieldOr(EEG, 'etc', struct()), ...
        'alz', struct()), 'spectralMeasure', struct());
    peaks = TransTools.FieldOr(sm, 'peaks', []);
    if isempty(peaks) || ~isstruct(peaks)
        return;
    end
    record.peaks = peaks;
    options = TransTools.FieldOr(sm, 'options', struct());
    optionRows = TransTools.FieldOr(options, 'rows', {});
    if isstruct(optionRows); optionRows = num2cell(optionRows); end
    for r = 1:numel(optionRows)
        freq = char(string(optionRows{r}.freq));
        if contains(freq, '..')
            record.bands{end + 1} = sprintf('%s at %s', ReportSections.mdLit(optionRows{r}.label), ...
                ReportSections.mdLit(regexprep(strtrim(freq), '\s*\.\.\s*', ' to ')));
        end
    end
end

function s = describe(p)
%DESCRIBE  One fundamental's definition, in words.
    where = strtrim(char(string(p.channels)));
    if isempty(where); where = 'every channel'; end
    if strcmp(p.kind, 'cog')
        s = sprintf(['*%s* is the centre of gravity of the induced spectrum from %g to %g Hz over %s, ' ...
            'or the middle of that range, %g Hz, where nothing in it stands out of the noise'], ...
            ReportSections.mdLit(p.name), p.range(1), p.range(2), ReportSections.mdLit(where), mean(p.range));
    else
        s = sprintf(['*%s* is the highest spectral peak centred between %g and %g Hz over %s, ' ...
            'counted when it is at least %g times the background, and otherwise the middle of that ' ...
            'range, %g Hz'], ReportSections.mdLit(p.name), p.range(1), p.range(2), ...
            ReportSections.mdLit(where), aboveOf(p), mean(p.range));
    end
    bins = {};
    if isfield(p, 'bins') && ~isempty(p.bins)
        bins = cellstr(p.bins);
    end
    if ~isempty(bins)
        s = sprintf('%s, read from the trials of %s %s', s, plural(numel(bins), 'bin', 'bins'), ...
            strjoin(cellfun(@(b) ['"' ReportSections.mdLit(b) '"'], bins, 'UniformOutput', false), ', '));
    end
end

function w = widthOf(p)
    w = '';
    if isfield(p, 'fwhm') && strcmp(p.kind, 'peak') && ~isFallback(p) && isfinite(p.fwhm)
        w = sprintf('%.1f', p.fwhm);
    end
end

function s = plural(n, one, many)
    if n == 1, s = one; else, s = many; end
end

function s = bandSentence(bands)
    s = '';
    if ~isempty(bands)
        s = sprintf('The bands placed with them are %s. ', strjoin(bands, ', '));
    end
end

function s = summarySentence(found, fallbacks)
%SUMMARYSENTENCE  How many peaks were found, their spread, and who fell back.
    if isempty(found)
        s = 'No recording had a peak high enough, so every band was placed at the middle of its range.';
    elseif isscalar(found)
        s = sprintf('One peak was found, at %.2f Hz.', found);
    else
        s = sprintf('%d peaks were found, at %.2f Hz on average (SD %.2f, range %.2f to %.2f Hz).', ...
            numel(found), mean(found), std(found), min(found), max(found));
    end
    if ~isempty(fallbacks)
        if isscalar(fallbacks)
            who = 'this recording was'; own = 'its'; them = 'it';
        else
            who = 'these recordings were'; own = 'their'; them = 'them';
        end
        s = sprintf(['%s Without a peak high enough, the middle of the range was used for %s: %s ' ...
            'measured over the canonical band, not %s own, and a reader may want to see whether the ' ...
            'results hold without %s.'], s, strjoin(fallbacks, ', '), who, own, them);
    end
end

function [status, height] = statusOf(p)
    height = '';
    if isfield(p, 'height') && isfinite(p.height)
        height = sprintf('%.1f', p.height);
    end
    if isFallback(p)
        if isempty(height)
            status = 'middle of range: no peak';
        else
            status = sprintf('middle of range: peak below %g', aboveOf(p));
        end
    elseif strcmp(p.kind, 'cog')
        status = 'centre of gravity';
    elseif ~isfinite(p.hz)
        status = 'missing';
    else
        status = 'peak';
    end
end

function tf = isFallback(p)
    tf = isfield(p, 'fallback') && logical(p.fallback);
end

function a = aboveOf(p)
    a = 1.5;
    if isfield(p, 'above') && ~isempty(p.above)
        a = p.above;
    end
end

function v = rVector(values)
    v = ['c(' strjoin(cellfun(@(x) ['"' ReportSections.rLit(x) '"'], cellstr(values), ...
        'UniformOutput', false), ', ') ')'];
end
