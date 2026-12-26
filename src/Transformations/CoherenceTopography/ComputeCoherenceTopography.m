function [coh, detFreq, refAmp, ampFreqs] = ComputeCoherenceTopography(input, opts)
%COMPUTECOHERENCETOPOGRAPHY  Per-bin scalp coherence to a reference channel at
%   the reference's own tagging frequency, the RIFT / frequency-tagging topography.
%
%   For each bin, the target frequency is OPTS.Frequency (when > 0, a manual
%   override applied to every bin) or found from the reference itself (see
%   TAGSOURCE below). At that frequency, every channel's magnitude-squared
%   coherence to the reference is estimated across the bin's trials, by one of
%   two estimators (see METHOD below).
%
%   INPUT is an EEGLAB-style epoched EEG struct (DataFormat 'EPOCHED', data
%   channels x samples x trials, each bin's trials read by
%   TransTools.BinMembership). OPTS fields:
%     RefIndex             row of the reference channel in EEG.data
%     Frequency            fixed frequency (Hz); 0 = find it from the reference
%     TimeStart, TimeStop  analysis window (ms); TimeStop <= TimeStart = whole epoch
%     Method               'frames' or 'window' (default 'window', see below)
%     TagSource            'reference' or 'band' (default 'band', see below)
%     MinFreq, MaxFreq     search band (Hz), used when TagSource is 'band'
%     FreqStep             search-grid step (Hz) for that search (default 0.1)
%     WindowMs, Taper      frame length in ms (default 510) and taper, 'frames' only
%     EqualiseTrials       true: average over random subsets giving every bin the
%                          same number of trials (TransTools.EqualisedDraws)
%
%   METHOD. 'frames' is the estimator of record (TransTools.FrameCoherence): the
%   coherence is taken in sliding frames and averaged, which is what CoherenceMap
%   draws and what a SpectralMeasure row reports, so this topography and those
%   are on one scale. 'window' is the earlier estimator: ONE Hann-tapered DFT
%   bin per trial over the whole analysis window. It is biased upwards (on ten RIFT
%   recordings it read 2.4 to 2.9 times the frame-averaged value, with a topography
%   scale of 0.6 to 0.9 against a map's 0.13 to 0.3), and is kept for
%   comparison. Stored options from before the method existed have neither field,
%   and so keep the values they were made with.
%
%   TAGSOURCE. 'reference' takes each bin's frequency from the reference's own
%   spectrum, the strongest component at 5 Hz or above over the whole epoch
%   (TransTools.ReferenceSpectrum, the same peak CoherenceMap stores), with no
%   band. 'band' searches the reference's evoked (phase-locked) amplitude within
%   [MinFreq, MaxFreq]: a condition tagged outside the band is then reported at
%   whatever is strongest inside it. On real RIFT data the 30 Hz SSVEP condition
%   was drawn at its 60 Hz harmonic for that reason.
%
%   Returns COH (nChan x nBins; the reference row and combination/difference
%   bins are left NaN), DETFREQ (1 x nBins, the frequency used per bin),
%   REFAMP (numel(AMPFREQS) x nBins, the reference's evoked amplitude over the
%   search grid, NaN columns where the band was not searched) and AMPFREQS
%   (the search-grid frequency vector).
%
%   TOOLBOX OR OWN CODE. The coherence is TransTools.FrameCoherence, the
%   estimator SpectralMeasure reports: its transform and taper are the Signal
%   Processing Toolbox's goertzel and hann, and it agrees with FieldTrip's
%   sliding-window coherence (ft_freqanalysis 'mtmconvol' with
%   ft_connectivityanalysis) frame by frame (FieldTripReferenceTest). What is
%   Alakazam's is the choice of each bin's tagged frequency and the assembly
%   into one map per bin; the electrode positions are EEGLAB's (readlocs and
%   the 10-5 template) and the map is drawn by TransTools.DrawScalpMap, a port
%   of EEGLAB's topoplot.
    nChan = size(input.data, 1);
    refIdx = opts.RefIndex;
    method    = oneOf(TransTools.FieldOr(opts, 'Method', 'window'), {'frames', 'window'}, 'coherence method');
    tagSource = oneOf(TransTools.FieldOr(opts, 'TagSource', 'band'), {'reference', 'band'}, 'tag source');
    window = analysisWindow(input, opts);

    fixedF = TransTools.FieldOr(opts, 'Frequency', 0);
    step   = TransTools.FieldOr(opts, 'FreqStep', 0.1);
    if step <= 0; step = 0.1; end
    ampFreqs = (opts.MinFreq:step:opts.MaxFreq).';
    if numel(ampFreqs) < 2; ampFreqs = [opts.MinFreq; opts.MaxFreq]; end

    nBins   = numel(input.bindesc);
    coh     = nan(nChan, nBins);
    detFreq = nan(1, nBins);
    refAmp  = nan(numel(ampFreqs), nBins);

    trialSets = arrayfun(@(b) TransTools.BinMembership.of(input, b), 1:nBins, 'UniformOutput', false);
    [draws, ~, counts] = TransTools.EqualisedDraws(input, trialSets, TransTools.FieldOr(opts, 'EqualiseDraws', 20));
    equalise = logical(TransTools.FieldOr(opts, 'EqualiseTrials', false));
    if ~equalise
        TransTools.TrialCountNote(counts, {input.bindesc.label}, 'CoherenceTopography');
    end

    refPeak = nan(1, nBins);
    if fixedF <= 0 && strcmp(tagSource, 'reference')
        [~, ~, refPeak] = TransTools.ReferenceSpectrum(input, refIdx);
    end

    for b = 1:nBins
        tr = TransTools.BinMembership.of(input, b);
        if isempty(tr)
            continue;   % combination/difference bin: coherence is not linear across bins
        end

        if fixedF > 0
            fUse = fixedF;
        elseif strcmp(tagSource, 'reference')
            fUse = refPeak(b);
        else
            [fUse, refAmp(:, b)] = strongestInBand(input.data(refIdx, window.samples, tr), ampFreqs, window);
        end
        if ~isfinite(fUse)
            continue;   % the reference has no component to take as the tag
        end
        detFreq(b) = fUse;

        % The trials to average over: all of them, or the random subsets that
        % give every bin the same number.
        subsets = {tr};
        if equalise && ~isempty(draws{b})
            subsets = draws{b};
        end
        one = nan(nChan, numel(subsets));
        for k = 1:numel(subsets)
            if strcmp(method, 'frames')
                one(:, k) = frameCoherences(input.data(:, :, subsets{k}), refIdx, input.srate, fUse, window.frames);
            else
                one(:, k) = windowCoherences(input.data(:, window.samples, subsets{k}), refIdx, fUse, window);
            end
        end
        coh(:, b) = mean(one, 2);
    end
end

% ======================================================================= %
function value = oneOf(value, allowed, what)
    value = lower(char(string(value)));
    if ~any(strcmp(value, allowed))
        throw(MException('Alakazam:ComputeCoherenceTopography', ...
            'I''m afraid the %s must be "%s" or "%s", not "%s".', what, allowed{:}, value));
    end
end

function window = analysisWindow(input, opts)
%ANALYSISWINDOW  The window [TimeStart, TimeStop] in ms, or the whole epoch when
%   it is unset: .samples, its .t in seconds and .taper for the one-window
%   transforms, and .frames, the options of TransTools.FrameCoherence.
    startMs = TransTools.FieldOr(opts, 'TimeStart', 0);
    stopMs  = TransTools.FieldOr(opts, 'TimeStop', 0);
    isSet   = stopMs > startMs;
    [lo, hi] = TransTools.WindowOrEpoch(input, startMs, stopMs, 'Alakazam:CoherenceTopography');
    window.samples = lo:hi;
    n = numel(window.samples);
    window.t = (0:n - 1) / input.srate;
    window.taper = hann(n);

    window.frames = struct( ...
        'WinSize', max(4, round(TransTools.FieldOr(opts, 'WindowMs', 510) / 1000 * input.srate)), ...
        'Taper', TransTools.FieldOr(opts, 'Taper', 'Hann'), ...
        'Times', TransTools.FieldOr(input, 'times', []), 'TimeStart', NaN, 'TimeStop', NaN);
    if isSet
        window.frames.TimeStart = startMs;
        window.frames.TimeStop = stopMs;
    end
end

function [frequency, amplitude] = strongestInBand(reference, frequencies, window)
%STRONGESTINBAND  The frequency at which the reference (1 x samples x trials)
%   has its largest evoked, phase-locked amplitude, and that amplitude at every
%   one of FREQUENCIES. NaN when no trial is intact.
%
%   The evoked magnitude is |mean over trials of the tapered DFT|. The DFT is
%   linear, so the trials are averaged once and each frequency transforms one
%   column instead of every trial. A rejected trial is left out: let into the
%   mean, its NaN would make every amplitude NaN, and max of all NaN is the
%   first entry, the bottom of the search band.
    frequency = NaN;
    amplitude = nan(numel(frequencies), 1);
    trials = reshape(reference, size(reference, 2), []);
    intact = all(isfinite(trials), 1);
    if ~any(intact)
        return;
    end
    evoked = mean(trials(:, intact), 2);
    for k = 1:numel(frequencies)
        amplitude(k) = abs(TransTools.Tdft(evoked, frequencies(k), window.t, window.taper));
    end
    [~, at] = max(amplitude);
    frequency = frequencies(at);
end

function coh = frameCoherences(data, refIdx, srate, frequency, frameOpts)
%FRAMECOHERENCES  Each channel's frame-averaged coherence to the reference; the
%   reference itself, trivially 1, is left NaN.
    [nChan, nSamp, ~] = size(data);
    coh = nan(nChan, 1);
    reference = reshape(data(refIdx, :, :), nSamp, []);
    for c = setdiff(1:nChan, refIdx)
        coh(c) = TransTools.FrameCoherence(reshape(data(c, :, :), nSamp, []), reference, ...
            srate, frequency, frameOpts);
    end
end

function coh = windowCoherences(data, refIdx, frequency, window)
%WINDOWCOHERENCES  Each channel's coherence to the reference from one tapered
%   DFT bin per trial; the reference itself is left NaN. A trial missing from
%   either side is left out of both, so the ratio stays a coherence and a
%   rejected trial does not blank the map.
    [nChan, nSamp, ~] = size(data);
    coh = nan(nChan, 1);
    transform = @(c) TransTools.Tdft(reshape(data(c, :, :), nSamp, []), frequency, window.t, window.taper);
    Xref = transform(refIdx);                    % 1 x trials
    for c = setdiff(1:nChan, refIdx)
        Xc = transform(c);
        usable = isfinite(Xc) & isfinite(Xref);
        den = sum(abs(Xc(usable)) .^ 2) * sum(abs(Xref(usable)) .^ 2);
        if den > 0
            coh(c) = abs(sum(Xc(usable) .* conj(Xref(usable)))) ^ 2 / den;
        end
    end
end
