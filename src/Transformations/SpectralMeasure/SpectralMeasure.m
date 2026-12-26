function [EEG, options] = SpectralMeasure(input, varargin)
%% SpectralMeasure  Quantify frequency-tagging / SSVEP / RIFT responses at
%   named frequencies: power, SNR, inter-trial phase-locking, phase, and
%   (against an optional reference channel) coherence and phase-lag.
%
%   Works on EPOCHED single-trial data (channels x samples x trials, with
%   bins from DefineBins) -- per-trial data is required because the phase-
%   locking and coherence measures pool over trials. For each named
%   frequency row, each selected channel and each bin it reports:
%     * power / amplitude -- of the trial-averaged (evoked) complex, since a
%       tagged response is phase-locked to the flicker.
%     * SNR -- power(f) / mean(power at the neighbouring frequency bins each
%       side, past a guard band): the standard SSVEP signal-to-noise ratio. A
%       neighbour as close to ANOTHER ROW's frequency as the guard keeps it from
%       its own is left out, since the other tag is signal, not noise: on a 1 s
%       epoch a 64 Hz tag sits among the neighbours of 60 Hz, and took its SNR
%       from 1059 to 14. Only the rows are known; name any other tag as a row.
%     * itc -- inter-trial coherence / phase-locking value in [0,1],
%       |mean_trials(X/|X|)|; reference-free consistency of the response.
%     * phase -- angle of the evoked complex, measured from the event (time
%       zero), as FieldTrip measures it; see phaseTimeAxis.
%     * coherence / phaselag -- magnitude-squared coherence and cross phase
%       to the reference channel (e.g. a photodiode), pooled over trials;
%       NaN when no reference is set.
%     * inPhaseAmplitude -- the in-phase amplitude (uV) to the reference:
%       how much of the response follows the reference, unbiased by the
%       number of trials. NaN when no reference is set. See below.
%
%   IN-PHASE AMPLITUDE, for comparing bins that hold different numbers of
%   trials. Coherence, phase locking and the evoked power all rise as the
%   trials fall, about 1/N by chance, so 18 trials before an error and 1269
%   before a correct response cannot be compared on them. Each trial's
%   coefficient X is turned by the reference's phase in that trial,
%   z = X conj(R) / |R|, which takes out where in its cycle the flicker
%   happened to be. Each channel has one lag behind the reference, the
%   angle of the mean z, and the in-phase amplitude is the mean over the
%   bin's trials of the real part of z turned back by that lag, scaled
%   like the amplitude (2 / sum(taper), so a sinusoid of A uV that follows
%   the reference reads A). Noise has no preferred phase, so it averages to
%   zero instead of adding to the value, whatever the number of trials. A
%   response that keeps its lag counts in full, one that drifts from it
%   counts by the cosine of the drift.
%     THE LAG comes from every trial of the dataset, or from the bins named in
%   options.inPhaseLagBins ("Task images", or several separated by commas),
%   whichever bin is measured. The lag of a channel is a property of the
%   channel, not of a condition: take it from trials where the response is
%   clear. FOR EACH TRIAL IT IS READ FROM THE OTHERS, leaving out the trial
%   itself and any epoch that overlaps it, since a trial projected onto a lag
%   that its own noise helped to set reads above zero without any response
%   (inPhaseProjection). So a trial needs at least one other to have a value.
%     A pool's value is the mean of its members' own in-phase amplitudes, each
%   turned by its own lag, since electrodes a few centimetres apart can be
%   well out of phase at 60 Hz and their mean waveform would cancel.
%   Equalise trials does not apply: there is no bias to even out. The lag of
%   each row's channels, from all the lag trials together, is kept as
%   .inPhaseLag (radians, nChan x 1).
%     It is the measure of gcpt_5_extract_DVs (MEASURE = 'ipa') but for one
%   thing: that script projects every trial onto the one lag all of them
%   give, itself included, which adds a little to a weak response. That
%   script uses no taper, as the Boxcar here; with Hann or the first Slepian
%   the in-phase amplitude uses that taper, as the amplitude does.
%
%   Frequencies are written as expressions over named fundamentals (see
%   spectralFreqSpecs): a "let f1 = 63" block plus rows like f1, 2*f1 (a
%   harmonic) or f1+f2 / 2*f1-f2 (intermodulation terms). The complex
%   coefficient is the DFT of the tapered epoch at exactly the requested
%   frequency (TransTools.Tdft), so harmonic/intermodulation terms off the
%   fs/N grid are still exact. A single Hann taper by default; optional DPSS
%   multitaper averages over K tapers to cut variance.
%     THE TAPER WEIGHS THE EPOCH. Hann counts the middle of the epoch most and
%   its ends hardly at all; Boxcar (no taper) counts every sample the same.
%   For a tag that holds a whole number of cycles in the epoch (60 Hz in 0.8,
%   5 or 9.6 s) the boxcar has no leakage from the other frequencies of the
%   fs/N grid, so the Hann taper is not needed there, and over a long epoch
%   it changes what is measured: in GradCPT, the RIFT difference between on-
%   and off-task in the 5 s before each probe was half as large with Hann as
%   with the boxcar (0.012 against 0.022 uV in-phase amplitude, p = .136
%   against .010, n = 26), Hann giving the seconds nearest the probe little
%   weight. A frequency that does not fit the epoch a whole number of times
%   leaks strongly through a boxcar (sidelobes at -13 dB), so a boxcar row
%   off that grid is warned about; a band row (alpha) is better served by
%   Hann. Each epoch's own mean is taken out before the taper, as
%   ft_freqanalysis does by default, so that an offset (an epoch that was not
%   baselined, or an unfiltered recording) cannot leak into a row through any
%   taper. The frame and newcrossf coherences take the signals as they are.
%
%   BANDS AND INDIVIDUAL FREQUENCIES, for rhythms such as alpha that are not
%   locked to the event. A row whose frequency is "lo .. hi" is a band, and
%   reports one measure, inducedPower: the power spectral density (units^2/Hz)
%   of each trial, averaged over the trials and over the band, so a rhythm
%   whose phase varies from trial to trial is counted in full where the evoked
%   power above would average it away. A channel pool's power is the mean of
%   its members' powers, not the power of their mean waveform, for the same
%   reason. The evoked measures (power, amplitude, SNR, ITC, phase, coherence)
%   are NaN on a band row.
%     A fundamental can be read from the data, per dataset:
%       let iaf = peak(7, 13, O1 O2 Oz)
%       row  alpha = iaf-2 .. iaf+2
%     peak() is the centre frequency of the highest spectral peak in the
%     range, the spectrum modelled as specparam models it (fitPeakFrequency):
%     Welch spectra within each epoch, averaged over the named channels and
%     the trials, a 1/f background fitted over 2-40 Hz, and the peaks above it
%     as Gaussians. By default the trials are every trial of the dataset;
%     peak(7, 13, Oz, bins Rest) takes only the Rest bin's, so a frequency
%     found at rest places the band in every bin, the task's included (cut the
%     rest into epochs of the task's length with DefineBins' 'every'). A peak
%     below 1.5 times the background (peak(7, 13, Oz, above 2) sets another
%     threshold), or within two SD of the flattened spectrum's noise, does not
%     count, and the middle of the range is used instead, with a warning.
%     cog() is the centre of gravity of the flattened spectrum in the range. It
%     asks for no height, but where nothing in the range stands two SD above
%     that noise it too gives way to the middle of the range, with a warning:
%     the centre of gravity of noise is a number like any other.
%     See findPeak and fitPeakFrequency.
%     A custom finder may still return NaN: every row computed
%     from it is then NaN. What was found is printed, and kept in
%     EEG.etc.alz.spectralMeasure.fundamentalsHz and .peaks, so that a
%     subject's band can be checked; the CSV's frequency_hz is a band's centre.
%
%   TOOLBOX OR OWN CODE.
%     The transform and the tapers are the Signal Processing Toolbox's:
%       goertzel (the DFT at one frequency, fractional indices included),
%       hann and dpss. FieldTrip's ft_freqanalysis is the obvious
%       alternative, but it rounds every requested frequency to the grid of
%       the padded epoch, 1/T Hz (ft_specest_mtmfft), so a row is read at its
%       exact frequency only when the epoch or its padding holds a whole
%       number of that frequency's cycles, which a harmonic or
%       intermodulation row generally does not. At a frequency on the grid
%       the two give the same coefficients.
%     What is computed from the coefficients is Alakazam's, because neither
%       FieldTrip nor EEGLAB has it as a function for one exact frequency:
%       the calibrated amplitude (2 |X| / sum(taper)), the SNR (power over
%       the mean power of the neighbouring bins past a guard band) and the
%       ITC (|mean(X ./ |X|)|). Each is its one-line textbook definition.
%     The coherence is FieldTrip's estimator, the trial-averaged
%       cross-spectrum normalised by the trial-averaged powers
%       (ft_connectivity_corr, squared), computed on these exact-frequency
%       coefficients rather than on FieldTrip's grid. One deliberate
%       difference: the reference's power is averaged over the trials the
%       cross-spectrum used. FieldTrip averages it over every trial the
%       reference has, so once trials are rejected per channel its ratio is
%       no longer quite a coherence. EEGLAB's newcrossf stays available as
%       a coherence method (below).
%     FieldTripReferenceTest holds the amplitude, phase, ITC and SNR to
%       ft_freqanalysis('mtmfft') at frequencies on its grid, rejected trials
%       included, and the frame coherence to ft_freqanalysis('mtmconvol') with
%       ft_connectivityanalysis('coh') on the same frames; all agree to
%       rounding.
%
%   THREE WAYS TO ESTIMATE COHERENCE (options.coherenceMethod). Only the
%   coherence and phase-lag depend on it; power, amplitude, SNR, ITC and phase
%   are single-channel and do not.
%     'frames'     THE ESTIMATOR OF RECORD, and the default for a new run. The
%                  signals are cut into frames (crossf.WinSize samples, slid with
%                  75% overlap), each frame is transformed at the row's EXACT
%                  frequency, the coherence across trials is taken per frame, and
%                  the frames are averaged: TransTools.FrameCoherence. It needs
%                  no EEGLAB, reads a row at the frequency asked for whatever the
%                  band, and agrees with CoherenceMap and newcrossf, so the
%                  number in a report, the map beside it and the topography are
%                  one quantity.
%     'window'     ONE tapered DFT bin per trial, the whole selected epoch as
%                  a single window, pooled over trials. Cheap, but biased upwards:
%                  far fewer independent samples go into the average, and on ten
%                  RIFT recordings it read 2.4 to 2.9 times the frame-averaged
%                  value. Kept as an option, and named as such in the report.
%     'newcrossf'  EEGLAB's newcrossf (via pop_newcrossf), which slides a shorter
%                  window across each trial and averages over the frames as well as
%                  the trials. The estimator the RIFT paper used; kept as the
%                  reference implementation. Needs EEGLAB, and can only report a
%                  row inside its band (crossf.MinFreq to crossf.MaxFreq): a row
%                  outside it is NaN with a warning, not the value at the band edge.
%   Options saved before the method existed carry only crossf.enabled, and keep
%   the meaning they had (newcrossf when on, 'window' when off), so replaying or
%   recalculating an old node reproduces its numbers. See crossfCoherence for how
%   crossf maps onto the newcrossf call.
%
%   The epoched data passes through unchanged; the result adds
%   EEG.spectralMeasures (1xN cell of scalar structs, mirroring
%   EEG.measurements: .label, .freq, .channels, .refChannel, and
%   .power/.amplitude/.snr/.itc/.phase/.coherence/.phaselag/.inPhaseAmplitude
%   as nChan x nBins matrices, .inPhaseLag (nChan x 1), and .band ([lo hi] Hz,
%   [] for a single frequency) and
%   .inducedPower (a band row's measure, NaN otherwise)), plus EEG.spectrum / EEG.specFreqs (a per-channel evoked
%   amplitude spectrum, for SpectralMeasureView). Persisted, replayable,
%   Apply-to-All-able and grand-average-able like any transform.
%
%   Signature (Alakazam transformation contract):
%     [EEG, options] = SpectralMeasure(input)       % interactive dialog
%     [EEG, options] = SpectralMeasure(input, opts) % replay a stored struct
%
%   See also: SPECTRALFREQSPECS, SPECTRALMEASUREDIALOG, MEASURECHANNELSPECS,
%   EXPORTSPECTRALCSV, SPECTRALMEASUREVIEW, TIMEFREQUENCY.

%% Guard
[opts, interactive] = TransTools.InitGuard(nargin, 'Alakazam:SpectralMeasure', varargin{:});
EEG = input;
% An .ersp left over from a TimeFrequency run on the same epochs would send
% this result to TimeFrequencyView (AlakazamPlotter goes by the field).
EEG = TransTools.ClearForeignResultFields(EEG, 'TimeFrequency');
if ~isfield(input, 'DataFormat') || ~strcmpi(input.DataFormat, 'EPOCHED')
    throw(MException('Alakazam:SpectralMeasure', sprintf([ ...
        'Problem in SpectralMeasure: this needs single-trial epoched data (DataFormat = ' ...
        '"EPOCHED"), and not this dataset (DataFormat = "%s"). Would you run DefineBins with an ' ...
        '''epoch'' statement first? Phase-locking and coherence are computed across ' ...
        'trials, so they need the individual trials.'], input.DataFormat)));
end
if interactive
    options = askOptions(input);
    if isempty(options)
        EEG = [];   % cancelled
        return;
    end
elseif isstruct(opts) && isfield(opts, 'rows')
    options = opts;
else
    throw(MException('Alakazam:SpectralMeasure', ...
        ['SpectralMeasure has been asked to replay a previous run, but I''m afraid the stored settings ' ...
         'do not look like ones it produced (there is no .rows field).']));
end
if isstruct(options.rows)
    % A template's JSON turns a cell array of alike structs into a struct
    % array. Put back in the options too, which are saved with the node.
    options.rows = num2cell(options.rows);
end
rows = options.rows;
if isempty(rows)
    throw(MException('Alakazam:SpectralMeasure', ...
        'No frequencies have been defined, so there is nothing for SpectralMeasure to do.'));
end
method    = TransTools.FieldOr(options, 'method', 'Hann');
lagLabels = binList(TransTools.FieldOr(options, 'inPhaseLagBins', ''));

%% Tapers and time axis
nsamp = size(EEG.data, 2);
[t, phaseReference] = phaseTimeAxis(EEG, nsamp);
allLabels = string({EEG.chanlocs.labels});
grid = struct('t', t, 'df', EEG.srate / nsamp, 'nyq', EEG.srate / 2, ...
    'tapers', buildTapers(method, nsamp, TransTools.FieldOr(options, 'tapers', 3)));

%% Resolve frequencies (Hz) from the expression rows + fundamentals
% A peak() or cog() fundamental is read from this dataset's own spectrum
% (findPeak); PEAKLOG, a handle, keeps what each one found, for the record.
freqExprs = cellfun(@(r) r.freq, rows, 'UniformOutput', false);
peakLog = containers.Map('KeyType', 'double', 'ValueType', 'any');
finder = @(kind, lo, hi, chans, name, popts) findPeak(EEG, kind, lo, hi, chans, name, popts, ...
    allLabels, grid.nyq, peakLog);
[freqHz, fundHz, bands] = spectralFreqSpecs(freqExprs, TransTools.FieldOr(options, 'fundamentals', ''), finder);
% A row vector, as FREQHZ is: rows from a template are a column (jsondecode),
% and a column against a row would index by their outer product.
isBand = reshape(cellfun(@(e) contains(char(string(e)), '..'), freqExprs), 1, []);
toneHz = freqHz(~isBand & isfinite(freqHz));   % the single frequencies: SNR neighbours, newcrossf band
warnOffGridBoxcar(method, toneHz, nsamp / EEG.srate);

%% The coherence estimator, the reference and the in-phase lag's trials
[crossf, options.crossf] = coherenceSettings(options, toneHz);
options.coherenceMethod = crossf.Method;
options.crossfUsed = coherenceUsed(crossf, nsamp);

refIdx = referenceIndex(TransTools.FieldOr(options, 'refChannel', ''), allLabels);
lagTrials = [];
if ~isempty(refIdx)
    lagTrials = trialsOfBins(EEG, lagLabels, 'The in-phase lag');
    if isscalar(lagTrials)
        fprintf(['SpectralMeasure: the in-phase lag is to be read from one trial. A trial''s lag is ' ...
            'read from the others, so that trial has no in-phase amplitude.\n']);
    end
end
[trialDraws, trialCounts, equalisedTo] = trialSubsets(EEG, crossf, any(~isBand), ~isempty(refIdx));

%% Per-row computation
% What every tone row needs. CROSSFCACHE is keyed by channel and bin and
% shared by the rows: newcrossf's image of a channel does not depend on which
% of its frequencies is read, so it is computed once.
context = struct('grid', grid, 'refIdx', refIdx, 'crossf', crossf, ...
    'snrNeighbours', TransTools.FieldOr(options, 'snrNeighbours', 10), ...
    'snrGuard', TransTools.FieldOr(options, 'snrGuard', 1), 'rowFreqs', abs(toneHz), ...
    'crossfCache', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'trialDraws', {trialDraws}, 'lagTrials', lagTrials, 'sharing', trialsSharingData(EEG));
measurements = cell(1, numel(rows));
for w = 1:numel(rows)
    if isnan(freqHz(w))
        % Rests on a peak() this dataset does not have (findPeak has said so).
        measurements{w} = missingRow(rows{w}, isBand(w), allLabels, refIdx, numel(EEG.bindesc));
    elseif isBand(w)
        measurements{w} = computeBandRow(EEG, rows{w}, bands(w, :), allLabels, grid);
    else
        measurements{w} = computeRow(EEG, rows{w}, freqHz(w), allLabels, context);
    end
end
EEG.spectralMeasures = measurements;
EEG.etc.alz.spectralMeasure = struct('options', options, 'phaseReference', phaseReference, ...
    'trialCounts', trialCounts, 'equalisedTo', equalisedTo, ...
    'fundamentalsHz', fundamentalsRecord(fundHz), 'peaks', peakRecord(peakLog), ...
    'inPhaseLagBins', {lagLabels}, 'inPhaseLagTrials', numel(lagTrials), 'inPhaseLagFrom', 'other trials');

%% Evoked amplitude spectrum per channel x bin, for the view
[EEG.spectrum, EEG.specFreqs] = evokedSpectrum(EEG, grid.tapers(:, 1), grid.df);
end

% ======================================================================= %
function options = askOptions(input)
%ASKOPTIONS  The settings from the dialog, remembered for the next run, or []
%   when it was cancelled.
    options = [];
    stored = TransformSettings.get('SpectralMeasure');
    [rows, fundamentals, refChannel, method, nTapers, snrN, snrGuard, crossf, lagBins] = ...
        SpectralMeasureDialog(input.chanlocs, stored);
    if isempty(rows)
        return;
    end
    options = struct('rows', {rows}, 'fundamentals', fundamentals, ...
        'refChannel', refChannel, 'method', method, 'tapers', nTapers, ...
        'snrNeighbours', snrN, 'snrGuard', snrGuard, 'crossf', crossf, ...
        'inPhaseLagBins', lagBins);
    TransformSettings.set('SpectralMeasure', options);
end

function [crossf, choice] = coherenceSettings(options, toneHz)
%COHERENCESETTINGS  The coherence estimator's settings with its defaults filled
%   in (CROSSF), and what the user chose (CHOICE, saved as options.crossf).
%
%   The frame and newcrossf estimators share a window (in samples) and the time
%   range the frames are averaged over. newcrossf also needs its band: left
%   blank, it is the span of the rows' own frequencies TONEHZ and 8 Hz either
%   side. A row outside a band that was given is reported as missing (see
%   crossfCoherence).
%     The two are kept apart because a band or window left blank stays [] in
%   CHOICE ("auto", "whole epoch"): a node reopened for recalculation shows it
%   blank again, and an automatic band follows its rows when they are changed.
%   It depends on nothing but the rows, so replaying the choice reproduces the
%   numbers. What the estimator ran with is recorded as options.crossfUsed.
    crossf = TransTools.FieldOr(options, 'crossf', struct('enabled', false));
    crossf.enabled = logical(TransTools.FieldOr(crossf, 'enabled', false));
    crossf.Method = coherenceMethodOf(options, crossf);
    crossf.enabled = strcmp(crossf.Method, 'newcrossf');   % the older flag, kept true to the method

    choice = crossf;
    for name = {'MinFreq', 'MaxFreq', 'TimeStart', 'TimeStop'}
        choice.(name{1}) = numOr(TransTools.FieldOr(choice, name{1}, []), []);
    end
    if any(strcmp(crossf.Method, {'frames', 'newcrossf'}))
        crossf.WinSize   = TransTools.FieldOr(crossf, 'WinSize', 510);     % samples, matches newcrossf's own 'winsize'
        crossf.PadRatio  = TransTools.FieldOr(crossf, 'PadRatio', 4);
        crossf.TimeStart = numOr(TransTools.FieldOr(crossf, 'TimeStart', NaN), NaN);
        crossf.TimeStop  = numOr(TransTools.FieldOr(crossf, 'TimeStop', NaN), NaN);
    end
    if strcmp(crossf.Method, 'newcrossf')
        if exist('newcrossf', 'file') ~= 2
            throw(MException('Alakazam:SpectralMeasure', sprintf([ ...
                'Problem in SpectralMeasure: "coherence via newcrossf" is turned on, but EEGLAB''s ' ...
                'own newcrossf function isn''t on the path here. Would you initialise EEGLAB first ' ...
                '(eeglab), or choose the frame-averaged coherence, which needs no EEGLAB?'])));
        end
        crossf.TimesOut  = TransTools.FieldOr(crossf, 'TimesOut', 500);
        crossf.MinFreq   = numOr(TransTools.FieldOr(crossf, 'MinFreq', NaN), min(toneHz) - 8);
        crossf.MaxFreq   = numOr(TransTools.FieldOr(crossf, 'MaxFreq', NaN), max(toneHz) + 8);
    end
    for name = {'WinSize', 'PadRatio', 'TimesOut'}   % no "auto" meaning, so the default is the choice
        if isfield(crossf, name{1})
            choice.(name{1}) = crossf.(name{1});
        end
    end
end

function refIdx = referenceIndex(refChannel, allLabels)
%REFERENCEINDEX  The reference channel's row, [] when none was named.
    refIdx = [];
    name = strtrim(char(string(refChannel)));
    if isempty(name)
        return;
    end
    refIdx = find(strcmpi(allLabels, name), 1);
    if isempty(refIdx)
        throw(MException('Alakazam:SpectralMeasure', ...
            'Reference channel "%s" doesn''t appear to be a channel in this dataset.', refChannel));
    end
end

function [draws, counts, equalisedTo] = trialSubsets(EEG, crossf, hasTone, hasReference)
%TRIALSUBSETS  The random subsets that even out the bins' trial counts, {} when
%   that was not asked for; the COUNTS themselves; and the number each bin was
%   brought to (0 for none). Coherence and phase locking rise as the trials
%   fall, so when the counts differ that is said, and it is evened out on
%   request (see TransTools.EqualisedDraws), for the ITC and for the frame and
%   single-window coherence.
    trialSets = arrayfun(@(b) TransTools.BinTrials(EEG, b), 1:numel(EEG.bindesc), 'UniformOutput', false);
    [equalDraws, nEqual, counts] = TransTools.EqualisedDraws(EEG, trialSets, ...
        TransTools.FieldOr(crossf, 'EqualiseDraws', 20));
    draws = {};
    if logical(TransTools.FieldOr(crossf, 'EqualiseTrials', false))
        draws = equalDraws;
        if strcmp(crossf.Method, 'newcrossf')
            fprintf(['SpectralMeasure: Equalise trials applies to the ITC here, not to the coherence: ' ...
                'newcrossf runs as EEGLAB runs it, on every trial.\n']);
        end
    elseif hasTone
        % Only a single frequency measures ITC, and coherence against a reference;
        % a band's induced power averages each trial's own power, which the number
        % of trials does not bias, so a node of bands alone has nothing to warn of.
        remedy = 'tick Equalise trials';
        if hasReference
            remedy = 'tick Equalise trials, or compare them on the in-phase amplitude, which has no such bias';
        end
        TransTools.TrialCountNote(counts, {EEG.bindesc.label}, 'SpectralMeasure', remedy);
    end
    equalisedTo = nEqual * ~isempty(draws);
end

function peaks = peakRecord(peakLog)
%PEAKRECORD  What every peak() and cog() fundamental found, as a struct array.
    peaks = struct('name', {}, 'kind', {}, 'range', {}, 'channels', {}, 'hz', {}, ...
        'height', {}, 'above', {}, 'fallback', {}, 'fwhm', {}, 'exponent', {}, 'r2', {}, ...
        'bins', {}, 'trials', {});
    for k = 1:peakLog.Count
        peaks(end + 1) = peakLog(k); %#ok<AGROW>
    end
end

function record = fundamentalsRecord(fundHz)
%FUNDAMENTALSRECORD  Each fundamental's frequency, as a struct.
    record = struct();
    names = keys(fundHz);
    for k = 1:numel(names)
        record.(matlab.lang.makeValidName(names{k})) = fundHz(names{k});
    end
end

% ======================================================================= %
function m = computeRow(EEG, row, fHz, allLabels, context)
%COMPUTEROW  All metrics for one frequency row, per channel x bin. CONTEXT
%   carries what the rows share: the time axis and tapers (.grid), the
%   reference, the coherence settings, the trials each channel's in-phase lag
%   is read from (.lagTrials) and which trials hold some of the same samples
%   (.sharing, see trialsSharingData).
    [t, tapers, nyq] = deal(context.grid.t, context.grid.tapers, context.grid.nyq);
    [refIdx, trialDraws] = deal(context.refIdx, context.trialDraws);
    frameOptions = struct('Times', TransTools.FieldOr(EEG, 'times', []));
    for name = {'WinSize', 'TimeStart', 'TimeStop'}
        frameOptions.(name{1}) = TransTools.FieldOr(context.crossf, name{1}, []);
    end
    nBins = numel(EEG.bindesc);
    specs = measureChannelSpecs(row.channels, allLabels, row.label);
    nCh = numel(specs);

    fUse = abs(fHz);
    if fUse <= 0 || fUse >= nyq
        throw(MException('Alakazam:SpectralMeasure', sprintf([ ...
            'Frequency "%s" resolves to %.4g Hz, which falls outside the analysable range ' ...
            '(0, %.4g) Hz for this dataset''s sample rate.'], row.label, fHz, nyq)));
    end
    neigh = snrFrequencies(fUse, context);

    power = nan(nCh, nBins); amplitude = nan(nCh, nBins); snr = nan(nCh, nBins);
    itc = nan(nCh, nBins); phase = nan(nCh, nBins);
    coherence = nan(nCh, nBins); phaselag = nan(nCh, nBins);
    inPhase = nan(nCh, nBins); inPhaseLag = nan(nCh, 1);

    % Taper 0 (the first Slepian / the Hann window) is the one with real
    % coherent gain, so it carries the calibrated amplitude; sum() of the
    % higher DPSS tapers is ~0, so they are used only through magnitude/ratio
    % measures (SNR, ITC, coherence) where the taper scale cancels.
    coh1 = 2 / sum(tapers(:, 1));

    % Every trial of each electrode projected onto the electrode's own lag
    % behind the reference, for the in-phase amplitude.
    lagOf = nan(1, numel(allLabels));
    projected = nan(numel(allLabels), size(EEG.data, 3));
    if ~isempty(refIdx)
        everyTrial = 1:size(EEG.data, 3);
        forLag = ismember(everyTrial, context.lagTrials);
        unitRef = referencePhasors(EEG, refIdx, fUse, t, tapers(:, 1));
        for member = unique([specs.members])
            z = TransTools.Tdft(centred(poolWave(EEG, member, everyTrial)), fUse, t, tapers(:, 1)) .* unitRef;
            [projected(member, :), lagOf(member)] = inPhaseProjection(z, forLag, context.sharing);
        end
        for c = 1:nCh
            inPhaseLag(c) = angle(mean(exp(1i * lagOf(specs(c).members)), 'omitnan'));
        end
    end

    for b = 1:nBins
        trials = TransTools.BinTrials(EEG, b);
        if isempty(trials)
            continue;   % combination bins have no trials of their own
        end
        if ~isempty(refIdx)
            Vref = poolWave(EEG, refIdx, trials);          % nsamp x nT
            Xref = TransTools.Tdft(centred(Vref), fUse, t, tapers);   % K x nT (raw)
        end
        % The subsets of this bin's trials to average over (trialSubsets); by
        % default the one set of them all, which a colon stands for.
        subsets = {':'};
        if ~isempty(trialDraws)
            subsets = cellfun(@(d) ismember(trials, d), trialDraws{b}, 'UniformOutput', false);
        end
        for c = 1:nCh
            Vc = poolWave(EEG, specs(c).members, trials);  % nsamp x nT
            Vz = centred(Vc);
            X = TransTools.Tdft(Vz, fUse, t, tapers);                 % K x nT (raw)

            % A rejected trial is NaN, not absent, and stays in its bin: it is a
            % NaN column of X, which 'omitnan' leaves out of every mean below.
            Ek = mean(X, 2, 'omitnan');                    % K x 1 evoked per taper
            amplitude(c, b) = coh1 * abs(Ek(1));           % calibrated (uV) via taper 0
            power(c, b)     = amplitude(c, b)^2;
            phase(c, b)     = angle(Ek(1));
            itc(c, b)       = mean(cellfun(@(s) mean(abs(mean(X(:, s) ./ max(abs(X(:, s)), eps), 2, 'omitnan'))), subsets));

            if ~isempty(neigh)
                Pf = mean(abs(Ek).^2);                     % raw evoked power (ratio use)
                np = zeros(1, numel(neigh));
                for q = 1:numel(neigh)
                    np(q) = mean(abs(mean(TransTools.Tdft(Vz, neigh(q), t, tapers), 2, 'omitnan')).^2);
                end
                snr(c, b) = Pf / mean(np);
            end

            if ~isempty(refIdx)
                switch context.crossf.Method
                    case 'frames'
                        [coherence(c, b), phaselag(c, b)] = overSubsets(@(s) TransTools.FrameCoherence( ...
                            Vc(:, s), Vref(:, s), EEG.srate, fUse, frameOptions), subsets);
                    case 'newcrossf'
                        [coherence(c, b), phaselag(c, b)] = crossfCoherence( ...
                            EEG, specs(c).members, refIdx, b, trials, fUse, context.crossf, context.crossfCache);
                    otherwise    % 'window': one DFT bin per trial over the whole epoch
                        [coherence(c, b), phaselag(c, b)] = overSubsets(@(s) windowCoherence( ...
                            X(:, s), Xref(:, s)), subsets);
                end
                % In-phase amplitude: every trial, no subsets, as it has no
                % trial-count bias to even out. Each member by its own lag.
                perMember = coh1 * mean(projected(specs(c).members, trials), 2, 'omitnan');
                inPhase(c, b) = mean(perMember, 'omitnan');
            end
        end
    end

    ref = '';
    if ~isempty(refIdx); ref = char(allLabels(refIdx)); end
    m = struct('label', row.label, 'freq', fHz, 'channels', {{specs.label}}, ...
        'refChannel', ref, 'power', power, 'amplitude', amplitude, 'snr', snr, ...
        'itc', itc, 'phase', phase, 'coherence', coherence, 'phaselag', phaselag, ...
        'band', [], 'inducedPower', nan(nCh, nBins), ...
        'inPhaseAmplitude', inPhase, 'inPhaseLag', inPhaseLag);
end

function [coh, lag] = overSubsets(estimate, subsets)
%OVERSUBSETS  A coherence and its lag, averaged over the trial SUBSETS (the lags
%   on the circle).
    [cohs, lags] = cellfun(estimate, subsets);
    coh = mean(cohs);
    lag = angle(mean(exp(1i * lags)));
end

function neigh = snrFrequencies(fUse, context)
%SNRFREQUENCIES  The neighbour frequencies the SNR divides by: a number of
%   grid steps either side of FUSE past the guard, inside (0, Nyquist), without
%   those as close to another row's frequency as the guard keeps them from FUSE.
    df = context.grid.df;
    offs = (context.snrGuard + (1:context.snrNeighbours)) * df;
    neigh = [fUse - offs, fUse + offs];
    neigh = neigh(neigh > 0 & neigh < context.grid.nyq);
    clearance = (context.snrGuard + 1) * df;
    for other = context.rowFreqs(abs(context.rowFreqs - fUse) > 1e-9)
        neigh = neigh(abs(neigh - other) >= clearance - 1e-9);
    end
end

function shares = trialsSharingData(EEG)
%TRIALSSHARINGDATA  Which trials hold some of the same samples (nT x nT,
%   sparse): each with itself, and epochs that overlap in the recording, when
%   DefineBins recorded where each began (EEG.etc.alz.epochStart).
    nT = size(EEG.data, 3);
    shares = speye(nT) > 0;
    alz = TransTools.FieldOr(TransTools.FieldOr(EEG, 'etc', struct()), 'alz', struct());
    starts = reshape(double(TransTools.FieldOr(alz, 'epochStart', [])), 1, []);
    if numel(starts) ~= nT
        return;
    end
    overlapping = arrayfun(@(s) find(abs(starts - s) < size(EEG.data, 2)), starts, 'UniformOutput', false);
    trial = repelem(1:nT, cellfun(@numel, overlapping));
    shares = shares | sparse([overlapping{:}], trial, true, nT, nT);
end

function V = centred(V)
%CENTRED  Each trial (column) without its own mean.
    V = V - mean(V, 1, 'omitnan');
end

function unit = referencePhasors(EEG, refIdx, fHz, t, taper)
%REFERENCEPHASORS  conj(R) / |R| for every trial (1 x nT): the reference's
%   coefficient at FHZ turned into a unit phasor, which a channel's coefficient
%   is multiplied by to take out the reference's phase in that trial. A trial
%   in which the reference has no signal at FHZ (a rejected, NaN trial, or a
%   flat one) has no phase to take out, and is NaN.
    R = TransTools.Tdft(centred(poolWave(EEG, refIdx, 1:size(EEG.data, 3))), fHz, t, taper);
    unit = conj(R) ./ abs(R);
    unit(~(abs(R) > 0)) = NaN;
end

function labels = binList(value)
%BINLIST  Bin labels from a text of labels separated by commas ("Task images,
%   Rest"), or from a cell array of them; {} when there are none.
    if iscell(value)
        labels = cellfun(@(v) strtrim(char(string(v))), value(:)', 'UniformOutput', false);
    else
        labels = strtrim(strsplit(char(string(value)), ','));
    end
    labels = labels(~cellfun(@isempty, labels));
end

function m = computeBandRow(EEG, row, band, allLabels, grid)
%COMPUTEBANDROW  A band row (frequency "lo .. hi"): the induced power spectral
%   density averaged over the band, per channel x bin. Every trial's own power
%   is taken before averaging, so activity whose phase differs from trial to
%   trial counts in full; a pool's value is the mean of its members' powers.
%   The band is read on a grid a quarter of the 1/T resolution apart, edges
%   included, so a band moves smoothly with an individual frequency instead of
%   jumping a whole bin at a time.
    specs = measureChannelSpecs(row.channels, allLabels, row.label);
    nCh = numel(specs);
    nBins = numel(EEG.bindesc);
    lo = band(1); hi = band(2);
    if lo <= 0 || hi >= grid.nyq
        throw(MException('Alakazam:SpectralMeasure', sprintf([ ...
            'Band "%s" runs from %.4g to %.4g Hz, which reaches outside the analysable range ' ...
            '(0, %.4g) Hz for this dataset''s sample rate.'], row.label, lo, hi, grid.nyq)));
    end
    freqs = linspace(lo, hi, max(2, ceil((hi - lo) / (grid.df / 4)) + 1));
    inducedPower = nan(nCh, nBins);
    for b = 1:nBins
        trials = TransTools.BinTrials(EEG, b);
        if isempty(trials)
            continue;   % combination bins have no trials of their own
        end
        for c = 1:nCh
            P = inducedSpectrum(EEG, specs(c).members, trials, freqs, grid.t, grid.tapers);
            inducedPower(c, b) = mean(P);
        end
    end
    % No reference: a band measures no coherence, and a reference named here
    % would tell the report there is a coherence to describe.
    m = bandResult(row, band, specs, '', nBins);
    m.inducedPower = inducedPower;
end

function m = missingRow(row, isBand, allLabels, refIdx, nBins)
%MISSINGROW  A row whose frequency rests on a peak this dataset does not have:
%   every value NaN, so the subject drops out of that row instead of being read
%   at a frequency that is not theirs.
    specs = measureChannelSpecs(row.channels, allLabels, row.label);
    ref = '';
    if ~isBand && ~isempty(refIdx); ref = char(allLabels(refIdx)); end
    m = bandResult(row, [NaN NaN], specs, ref, nBins);
    if ~isBand
        m.band = [];
    end
end

function m = bandResult(row, band, specs, ref, nBins)
%BANDRESULT  A row's result with every measure NaN, its frequency the band's
%   centre: what a band row fills in only .inducedPower of.
    nCh = numel(specs);
    blank = nan(nCh, nBins);
    m = struct('label', row.label, 'freq', mean(band), 'channels', {{specs.label}}, ...
        'refChannel', ref, 'power', blank, 'amplitude', blank, 'snr', blank, ...
        'itc', blank, 'phase', blank, 'coherence', blank, 'phaselag', blank, ...
        'band', band, 'inducedPower', blank, ...
        'inPhaseAmplitude', blank, 'inPhaseLag', nan(nCh, 1));
end

function P = inducedSpectrum(EEG, members, trials, freqs, t, tapers)
%INDUCEDSPECTRUM  One-sided power spectral density (units^2/Hz) at FREQS,
%   averaged over TRIALS, over the tapers and over the channels MEMBERS. Each
%   taper's periodogram is divided by srate * sum(taper.^2), Fourier's and
%   Welch's PSD calibration, so a DPSS taper with no coherent gain counts the
%   same as the first. A rejected (NaN) trial is left out.
    K = size(tapers, 2);
    norms = EEG.srate * sum(tapers .^ 2, 1).';          % K x 1
    P = zeros(numel(members), numel(freqs));
    for i = 1:numel(members)
        V = squeeze(EEG.data(members(i), :, trials));
        if isvector(V); V = V(:); end
        for q = 1:numel(freqs)
            X = TransTools.Tdft(centred(V), freqs(q), t, tapers);  % K x nT
            P(i, q) = mean(mean(2 * abs(X) .^ 2 ./ norms(1:K), 1), 'omitnan');
        end
    end
    P = mean(P, 1, 'omitnan');
end

function hz = findPeak(EEG, kind, lo, hi, chans, name, popts, allLabels, nyq, peakLog)
%FINDPEAK  The value of a peak() or cog() fundamental on this dataset, from
%   the spectrum of the channels CHANS (all their electrodes together, pools
%   included) over its trials, or over the trials of the bins POPTS.bins.
%
%   The spectrum is modelled as specparam models it (fitPeakFrequency): a
%   1/f background fitted over 2-40 Hz, and peaks above it as Gaussians.
%   'peak' is the centre of the highest peak centred in LO..HI. It must stand
%   POPTS.above times the background (default 1.5) and two SD of the flattened
%   spectrum above it; a bump in the noise does not. 'cog' is the centre of
%   gravity of the flattened spectrum in LO..HI, for a peak of any height that
%   stands two SD above it.
%     WITHOUT SUCH A PEAK, the value is the middle of the range, with a
%   warning: the canonical band, instead of a frequency found in the noise.
%   What was found is kept in the log (.height, .fwhm, .exponent, .r2,
%   .fallback, .bins, .trials).
    if hi >= nyq
        throw(MException('Alakazam:SpectralMeasure', sprintf([ ...
            'A %s() search runs up to %.4g Hz, which is at or above this dataset''s Nyquist ' ...
            'frequency (%.4g Hz).'], kind, hi, nyq)));
    end
    above = TransTools.FieldOr(popts, 'above', []);
    if isempty(above)
        above = 1.5;
    end
    binLabels = cellstr(TransTools.FieldOr(popts, 'bins', {}));
    specs = measureChannelSpecs(chans, allLabels, sprintf('%s(%g, %g)', kind, lo, hi));
    members = unique([specs.members]);
    trials = trialsOfBins(EEG, binLabels, name);
    r = fitPeakFrequency(EEG.data(members, :, trials), EEG.srate, [lo hi], ...
        struct('minHeight', above));
    where = sprintf('%g-%g Hz over %s', lo, hi, describeChannels(chans));
    if ~isempty(binLabels)
        where = sprintf('%s, in bin%s %s', where, repmat('s', 1, numel(binLabels) > 1), strjoin(binLabels, ', '));
    end
    isCog = strcmp(kind, 'cog');
    fallback = ~isfinite(r.hz);
    if isCog && fallback   % a peak of any height will do
        anyHeight = fitPeakFrequency(EEG.data(members, :, trials), EEG.srate, [lo hi], struct('minHeight', 1));
        fallback = ~isfinite(anyHeight.hz);
    end
    if fallback
        hz = (lo + hi) / 2;
        needed = sprintf('%.3g times above the 1/f background', above);
        if isCog
            needed = 'out of the noise around the 1/f background';
        end
        warning('Alakazam:SpectralMeasure:noPeak', ['SpectralMeasure: in %s, no peak stands ' ...
            '%s, so %s is the middle of the range, %.4g Hz, for this dataset.'], where, needed, name, hz);
    elseif isCog
        hz = r.cog;
        fprintf('SpectralMeasure: %s = cog() = %.2f Hz, in %s.\n', name, hz, where);
    else
        hz = r.hz;
        fprintf(['SpectralMeasure: %s = peak() = %.2f Hz, %.2f times the 1/f background, ' ...
            '%.1f Hz wide, in %s.\n'], name, hz, r.height, r.fwhm, where);
    end
    height = NaN;
    if ~isCog && ~fallback
        height = r.height;
    end
    peakLog(peakLog.Count + 1) = struct('name', name, 'kind', kind, 'range', [lo hi], ...
        'channels', char(string(chans)), 'hz', hz, 'height', height, 'above', above, ...
        'fallback', fallback, 'fwhm', r.fwhm, 'exponent', r.exponent, 'r2', r.r2, ...
        'bins', {binLabels}, 'trials', numel(trials));
end

function trials = trialsOfBins(EEG, labels, name)
%TRIALSOFBINS  The trials of the bins LABELS (case-insensitive), or all of
%   them when LABELS is empty.
    if isempty(labels)
        trials = 1:size(EEG.data, 3);
        return;
    end
    known = {EEG.bindesc.label};
    trials = [];
    for k = 1:numel(labels)
        b = find(strcmpi(known, labels{k}), 1);
        if isempty(b)
            throw(MException('Alakazam:SpectralMeasure', sprintf([ ...
                '%s is to be read from bin "%s", which this dataset does not have. Its bins: %s.'], ...
                name, labels{k}, strjoin(known, ', '))));
        end
        trials = union(trials, TransTools.BinTrials(EEG, b));
    end
    if isempty(trials)
        throw(MException('Alakazam:SpectralMeasure', sprintf( ...
            '%s is to be read from bin %s, which holds no trials here.', name, strjoin(labels, ', '))));
    end
end

function s = describeChannels(chans)
    s = strtrim(char(string(chans)));
    if isempty(s); s = 'every channel'; end
end

function [coh, lag] = windowCoherence(X, Xref)
%WINDOWCOHERENCE  Magnitude-squared coherence and cross phase of the single-window
%   coefficients X and XREF (tapers x trials). A coefficient missing from either
%   side is left out of BOTH, so the reference's power runs over the trials the
%   cross-spectrum used, as FrameCoherence does and as this file's header says.
%   Otherwise a channel rejected in half the trials reads half its coherence:
%   .504 for a channel identical to its reference.
    usable = isfinite(X) & isfinite(Xref);
    cross = sum(X(usable) .* conj(Xref(usable)));
    den = sum(abs(X(usable)) .^ 2) * sum(abs(Xref(usable)) .^ 2);
    coh = NaN;
    lag = NaN;
    if den > 0
        coh = abs(cross) ^ 2 / den;
        lag = angle(cross);
    end
end

function [coh, phlag] = crossfCoherence(EEG, members, refIdx, b, trials, fUse, crossf, cache)
%CROSSFCOHERENCE  Magnitude-squared coherence and phase-lag at frequency
%   FUSE, for one channel spec and one bin, computed via EEGLAB's newcrossf
%   instead of SpectralMeasure's own single-window DFT (see this file's
%   header comment for why the two differ numerically).
%
%   newcrossf produces a whole time x frequency coherence image per
%   channel/bin, shared across every row that asks about this same
%   channel/bin (CACHE, a containers.Map keyed by "<members>_<bin>",
%   created once per SpectralMeasure call and threaded through every
%   computeRow) -- exactly mirroring how the source analyses this mirrors
%   (e.g. the RIFT paper's own script) compute one newcrossf call per
%   channel/condition and read multiple frequencies back out of it.
    key = sprintf('%s_%d', mat2str(members), b);
    if isKey(cache, key)
        img = cache(key);
    else
        Vc   = poolWave(EEG, members, trials);          % nsamp x nTrials
        Vref = poolWave(EEG, refIdx, trials);            % nsamp x nTrials
        % REJECTED TRIALS ARE LEFT OUT, as the other two estimators leave them
        % out: rejection blanks a trial to NaN, and newcrossf, handed one,
        % returned NaN for the whole image, so a single rejected trial left
        % every row's coherence missing.
        intact = all(isfinite(Vc), 1) & all(isfinite(Vref), 1);
        Vc = Vc(:, intact);
        Vref = Vref(:, intact);
        if size(Vc, 2) < 2   % with one trial the coherence is 1 by construction
            coh = NaN; phlag = NaN;
            return;
        end

        % newcrossf wants each signal flattened to 1 x (frames*nepochs),
        % frame-then-epoch -- exactly what reshape(V, 1, []) gives a
        % nsamp x nTrials matrix (column-major: each trial's samples run
        % together before the next trial's), the same layout pop_newcrossf
        % itself builds from EEG.data(chan,:,:) internally.
        xflat = reshape(Vc, 1, []);
        yflat = reshape(Vref, 1, []);
        nsamp = size(Vc, 1);
        tlimits = [EEG.times(1), EEG.times(end)];   % ms

        % newcrossf's 'coh' output is already a REAL magnitude (coherence),
        % not a complex coherency -- phase lives in the separate 'cohangle'
        % output (its own positional output #6; mcoh/cohboot in between are
        % unused here). See this function's header comment for how each is
        % reduced to a scalar below.
        [cohImg, ~, timesOut, freqsOut, ~, angleImg] = newcrossf(xflat, yflat, nsamp, tlimits, ...
            EEG.srate, 0, 'type', 'coher', 'winsize', crossf.WinSize, 'padratio', crossf.PadRatio, ...
            'freqs', [crossf.MinFreq crossf.MaxFreq], 'timesout', crossf.TimesOut, ...
            'plotamp', 'off', 'plotphase', 'off');

        img = struct('coh', cohImg, 'angle', angleImg, 'times', timesOut, 'freqs', freqsOut);
        cache(key) = img;
    end

    if isnan(crossf.TimeStart) || isnan(crossf.TimeStop)
        tIdx = true(size(img.times));
    else
        % FieldTrip's rule for a latency range over the image's time points:
        % the nearest at each end (TransTools.NearestSample); a window wholly
        % outside them holds none.
        tIdx = false(size(img.times));
        if crossf.TimeStop >= img.times(1) && crossf.TimeStart <= img.times(end)
            tIdx(TransTools.NearestSample(img.times, crossf.TimeStart): ...
                TransTools.NearestSample(img.times, crossf.TimeStop)) = true;
        end
    end
    if ~any(tIdx)
        coh = NaN; phlag = NaN;
        return;
    end

    % The nearest frequency in the image is only the answer if the image
    % reaches FUSE. A row outside the band (a 30 Hz row against a 52 to 68 Hz
    % band) would be read at the band edge: 0.065 where the true value was
    % about 0.39, on real data. It is missing instead, with a warning, once
    % per frequency.
    [gap, fIdx] = min(abs(img.freqs - fUse));
    if gap > median(diff(img.freqs)) / 2 + 1e-9
        warnKey = sprintf('outside_%.10g', fUse);
        if ~isKey(cache, warnKey)
            cache(warnKey) = true; %#ok<NASGU>  cache is a handle: this records that the warning was given
            warning('Alakazam:SpectralMeasure:outsideCrossfBand', ...
                ['SpectralMeasure: %g Hz is outside the newcrossf band (%g to %g Hz), so I cannot ' ...
                 'read its coherence and have left it missing. Would you widen the band, or use ' ...
                 'the frame-averaged coherence, which has no band?'], ...
                fUse, img.freqs(1), img.freqs(end));
        end
        coh = NaN; phlag = NaN;
        return;
    end
    % Magnitude-squared coherence: square EACH time frame's (already real,
    % already trial-pooled) coherence magnitude, THEN average over the
    % chosen time window -- exactly mean(crosscoh(:, window_ix).^2, 2) in
    % the RIFT paper's own script, not "average then square".
    coh = mean(img.coh(fIdx, tIdx) .^ 2, 2);
    % Phase-lag: newcrossf reports this separately per time frame (in
    % radians). An angle wraps at +/-pi, so the frames are averaged on the
    % circle, as FrameCoherence averages its own: the arithmetic mean of 179
    % and -179 degrees is 0. This is an addition beyond what the
    % paper itself reports (its own script never uses cohangle).
    phlag = angle(mean(exp(1i * img.angle(fIdx, tIdx)), 2));
end

function V = poolWave(EEG, members, trials)
%POOLWAVE  nsamp x nTrials waveform for a channel spec: the electrode itself
%   or the NaN-tolerant mean of a pool's members.
    if isscalar(members)
        V = squeeze(EEG.data(members, :, trials));
    else
        V = squeeze(mean(EEG.data(members, :, trials), 1, 'omitnan'));
    end
    if size(V, 1) == 1   % single trial -> keep nsamp x 1
        V = V(:);
    end
end

function warnOffGridBoxcar(method, toneHz, epochSec)
%WARNOFFGRIDBOXCAR  A boxcar reads a frequency cleanly only when the epoch
%   holds a whole number of its cycles: off that grid its -13 dB sidelobes let
%   the neighbouring frequencies in. Say which rows are off it, and what helps.
    if ~strcmpi(char(string(method)), 'Boxcar') || isempty(toneHz)
        return;
    end
    cycles = toneHz * epochSec;
    off = abs(cycles - round(cycles)) > 0.01;
    if any(off)
        warning('Alakazam:SpectralMeasure:boxcarOffGrid', ['SpectralMeasure: the epoch is %.4g s, ' ...
            'which holds %s cycles of %s Hz: not a whole number, so the boxcar taper lets the ' ...
            'neighbouring frequencies leak in. An epoch whose length fits the frequency, or the ' ...
            'Hann taper, would avoid that.'], epochSec, strjoin(compose('%.4g', cycles(off)), ', '), ...
            strjoin(compose('%.4g', toneHz(off)), ', '));
    end
end

function tapers = buildTapers(method, nsamp, K)
%BUILDTAPERS  nsamp x K taper matrix: a single Hann taper, or K DPSS tapers,
%   both the Signal Processing Toolbox's (hann, the symmetric window, and
%   dpss), which Alakazam requires; or the boxcar, ones, which is no taper.
    if strcmpi(char(string(method)), 'Boxcar')
        tapers = ones(nsamp, 1);
    elseif strcmpi(char(string(method)), 'Multitaper')
        if exist('dpss', 'file') ~= 2
            throw(MException('Alakazam:SpectralMeasure', ...
                ['Multitaper needs the Signal Processing Toolbox (dpss), which doesn''t appear to be ' ...
                 'available here. Would you choose the Hann taper instead?']));
        end
        K = max(1, round(K));
        NW = (K + 1) / 2;                 % time-bandwidth; K = 2*NW-1
        tapers = dpss(nsamp, NW, K);      % nsamp x K
    else
        tapers = hann(nsamp);             % nsamp x 1
    end
end

function [t, reference] = phaseTimeAxis(EEG, nsamp)
%PHASETIMEAXIS  The time axis, in seconds, the DFT measures phase against:
%   the epoch's own, so that phase is measured from the event (time zero),
%   as FieldTrip measures it, and the same response reads the same phase
%   however long before the event the epoch starts. A dataset without a
%   usable time axis falls back to the first sample, and REFERENCE says which
%   was used.
    times = TransTools.FieldOr(EEG, 'times', []);
    if numel(times) == nsamp && all(isfinite(times))
        t = double(times(:)).' / 1000;
        reference = 'time zero';
    else
        t = (0:nsamp - 1) / EEG.srate;
        reference = 'first sample';
    end
end

function m = coherenceMethodOf(options, crossf)
%COHERENCEMETHODOF  Which coherence estimator these options ask for:
%   'frames' (sliding frames at the exact frequency, TransTools.FrameCoherence),
%   'window' (one DFT bin per trial over the whole epoch) or 'newcrossf'
%   (EEGLAB's newcrossf, kept as the reference implementation).
%
%   Options saved before the method existed have only the older crossf.enabled
%   flag, and mean what they always meant: newcrossf when it was on, the
%   single window when it was off. That is what keeps a recalculated or replayed
%   node computing the numbers it was made with; the dialog offers 'frames' by
%   default only to a new run.
    m = lower(char(string(TransTools.FieldOr(options, 'coherenceMethod', ''))));
    if isempty(m)
        m = lower(char(string(TransTools.FieldOr(crossf, 'Method', ''))));
    end
    if isempty(m)
        if crossf.enabled
            m = 'newcrossf';
        else
            m = 'window';
        end
    end
    if ~any(strcmp(m, {'frames', 'window', 'newcrossf'}))
        throw(MException('Alakazam:SpectralMeasure', ...
            ['Problem in SpectralMeasure: I''m afraid "%s" is not a coherence method I know. ' ...
             'Please use frames, window or newcrossf.'], m));
    end
end

function used = coherenceUsed(crossf, nsamp)
%COHERENCEUSED  The settings the coherence estimator actually ran with, for the
%   record: the frame length it really used (TransTools.FrameCoherence shortens
%   a window longer than the epoch to the epoch), the averaging range, and
%   newcrossf's band once it has been worked out. The range is [] for the whole
%   epoch, including when only one end was given, since both estimators then
%   average over every frame.
    used = struct('Method', crossf.Method);
    if ~any(strcmp(crossf.Method, {'frames', 'newcrossf'}))
        return;
    end
    used.WinSize = crossf.WinSize;
    if strcmp(crossf.Method, 'frames')
        used.WinSize = min(max(4, round(double(crossf.WinSize))), nsamp);
    end
    used.TimeStart = [];
    used.TimeStop = [];
    if ~isnan(crossf.TimeStart) && ~isnan(crossf.TimeStop)
        used.TimeStart = crossf.TimeStart;
        used.TimeStop = crossf.TimeStop;
    end
    if strcmp(crossf.Method, 'newcrossf')
        used.PadRatio = crossf.PadRatio;
        used.TimesOut = crossf.TimesOut;
        used.MinFreq = crossf.MinFreq;
        used.MaxFreq = crossf.MaxFreq;
    end
end

function v = numOr(value, default)
%NUMOR  VALUE, unless it's empty or NaN, in which case DEFAULT.
    if isempty(value) || (isnumeric(value) && isscalar(value) && isnan(value))
        v = default;
    else
        v = value;
    end
end

function [spectrum, freqs] = evokedSpectrum(EEG, taper, df)
%EVOKEDSPECTRUM  One-sided evoked (trial-averaged) amplitude spectrum per
%   channel x bin, for display only (the first taper).
    [nChan, nsamp, ~] = size(EEG.data);
    nF = floor(nsamp / 2) + 1;
    nBins = numel(EEG.bindesc);
    spectrum = zeros(nChan, nF, nBins);
    w = taper(:)';
    g = sum(w);
    for b = 1:nBins
        trials = TransTools.BinTrials(EEG, b);
        if isempty(trials); continue; end
        % 'omitnan': see the matching comment in computeRow -- rejected
        % trials are NaN-blanked in place, not removed from this list.
        evoked = mean(EEG.data(:, :, trials), 3, 'omitnan');   % nChan x nsamp
        evoked = evoked - mean(evoked, 2, 'omitnan');
        F = fft((evoked .* w).', nsamp).';              % nChan x nsamp
        spectrum(:, :, b) = (2 / g) * abs(F(:, 1:nF));
    end
    freqs = (0:nF - 1) * df;
end
