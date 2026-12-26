function [EEG, bindesc] = cutEpochs(EEG, bindesc, win, centerLat, zeroLat)
%CUTEPOCHS  Cut a chan x time x trials stack around every matched anchor.
%   Every event some bin matched (a non-empty .bini) becomes a trial, which
%   carries the event's .bini and .binrt (an event in several bins is one
%   trial carrying several bin tags). Windows that run off
%   either end of the recording are padded with NaN. Produces an EPOCHED
%   dataset that plots with EpochView and can later be averaged per bin.
%
%   AN EPOCH ACROSS A BREAK in the recording (a boundary event, see
%   TransTools.IsBoundary) is left empty, all NaN, as a rejected trial is: its
%   two halves were not recorded next to each other, and the step between
%   them is no brain signal. The test is EEGLAB's own, which pop_epoch and
%   ERPLAB's pop_epochbin drop such epochs by: a boundary from the epoch's
%   first sample up to, but not including, the one after its last.
%   EEG.etc.alz.epochSpansBreak says which trials they were.
%
%   CENTERLAT is each event's time-zero sample; ZEROLAT, optional, the exact
%   latency it was taken from (evaluateBins), by which the neighbours tell a
%   trial's own event from the others. Without it the sample is used.
    if ~isfield(EEG, 'data') || isempty(EEG.data)
        throw(MException('Alakazam:DefineBins', ...
            ['You gave an Epoch start/stop, so DefineBins tried to cut the data into ' ...
             'trials, but I''m afraid this dataset has no continuous EEG.data to cut ' ...
             'from. This usually means it was already segmented (or is missing data ' ...
             'entirely) before it reached DefineBins.']));
    end
    if ~ismatrix(EEG.data) || (isfield(EEG, 'DataFormat') && ...
            strcmpi(EEG.DataFormat, 'EPOCHED'))
        throw(MException('Alakazam:DefineBins', ...
            ['You gave an Epoch start/stop, but I''m afraid this dataset is already ' ...
             'epoched (channels x time x trials), and DefineBins only knows how to cut ' ...
             'trials out of continuous data. If you would like to re-tag bins on data ' ...
             'you have already segmented, please leave both Epoch fields blank.']));
    end

    srate = EEG.srate;
    if strcmpi(win.unit, 'samples')
        loS = round(win.lo);  hiS = round(win.hi);
    else
        loS = round(win.lo / 1000 * srate);
        hiS = round(win.hi / 1000 * srate);
    end
    pnts = hiS - loS;
    if pnts <= 0
        throw(MException('Alakazam:DefineBins', ...
            ['The epoch window (%g to %g %s) rounds to zero or a negative number ' ...
             'of samples at this dataset''s sampling rate (%g Hz), I''m afraid, so ' ...
             'there is nothing to cut. Would you widen the window, or double-check ' ...
             'the sampling rate is what you expect?'], win.lo, win.hi, win.unit, srate));
    end

    % Every event some bin matched (its .bini, see evaluateBins), in order.
    if ~isfield(EEG.event, 'bini')
        [EEG.event.bini] = deal(zeros(1, 0));
    end
    if ~isfield(EEG.event, 'binrt')
        [EEG.event.binrt] = deal(zeros(1, 0));
    end
    allEvents = find(~cellfun(@isempty, {EEG.event.bini}));
    if isempty(allEvents)
        throw(MException('Alakazam:DefineBins', ...
            ['None of your bins matched a single event in this dataset, I''m afraid, ' ...
             'so there is nothing to epoch. Would you double-check the marker codes in ' ...
             'your script against the ones actually present in this recording ' ...
             '(EEG.event(i).type), and that any next(...)/prev(...)/within windows ' ...
             'are wide enough to catch the responses you expect?']));
    end

    nchan = size(EEG.data, 1);
    total = size(EEG.data, 2);
    ntr   = numel(allEvents);
    lat   = centerLat;   % sample to centre each epoch on (timelock-aware)

    breaks = double([EEG.event(TransTools.IsBoundary(EEG.event)).latency]);
    spansBreak = false(1, ntr);

    data = nan(nchan, pnts, ntr);
    for k = 1:ntr
        ei = allEvents(k);
        if isnan(lat(ei)); continue; end
        a = lat(ei) + loS;              % first sample of the epoch (1-based)
        b = a + pnts - 1;
        spansBreak(k) = any(breaks >= a & breaks < b + 1);
        if spansBreak(k); continue; end
        srcA = max(a, 1);  srcB = min(b, total);
        if srcB < srcA; continue; end   % epoch entirely outside the data
        dstA = srcA - a + 1;
        dstB = dstA + (srcB - srcA);
        data(:, dstA:dstB, k) = EEG.data(:, srcA:srcB);
    end

    if any(spansBreak)
        fprintf(['DefineBins: %d of %d epochs cross a break in the recording (a boundary ' ...
            'event) and are left empty, as rejected trials are.\n'], nnz(spansBreak), ntr);
    end

    times = ((loS + (0:pnts - 1)) / srate) * 1000;   % ms, t = 0 at the anchor

    EEG.data       = data;
    EEG.pnts       = pnts;
    EEG.trials     = ntr;
    EEG.times      = times;
    EEG.xmin       = times(1) / 1000;
    EEG.xmax       = times(end) / 1000;
    EEG.DataFormat = 'EPOCHED';

    % Where each trial's neighbours were, measured now, while the events
    % still carry their continuous latencies: what EpochView sorts by when
    % asked for "the next saccade" or "the stimulus before".
    if ~isfield(EEG, 'etc') || ~isstruct(EEG.etc)
        EEG.etc = struct();
    end
    if ~isfield(EEG.etc, 'alz') || ~isstruct(EEG.etc.alz)
        EEG.etc.alz = struct();
    end
    if nargin < 5 || isempty(zeroLat)
        zeroLat = lat;
    end
    EEG.etc.alz.epochNeighbours = TransTools.EpochNeighbours(EEG.event, lat(allEvents), ...
        srate, times([1 end]), zeroLat(allEvents));
    % Where each trial began in the recording it was cut from: the sample
    % (1-based, of DefineBins' input) holding its first point, below 1 where
    % the epoch ran off the start and was padded. The events are rewritten
    % onto the epoched timeline below, so this is the record of it, which a
    % FieldTrip script exported from the analysis cuts its trials by.
    EEG.etc.alz.epochStart = reshape(lat(allEvents), 1, []) + loS;
    EEG.etc.alz.epochSpansBreak = spansBreak;

    % Per-trial epoch table. Each trial carries its event's bins and their
    % reaction times, the one store of bin membership on epoched data (see
    % TransTools.BinMembership); EEGLAB keeps them with the trial from here on.
    EEG.epoch = struct('event', {}, 'eventtype', {}, ...
                       'eventlatency', {}, 'bini', {}, 'binrt', {});
    for k = 1:ntr
        ei = allEvents(k);
        EEG.epoch(k).event        = ei;
        EEG.epoch(k).eventtype    = EEG.event(ei).type;
        EEG.epoch(k).eventlatency = 0;
        EEG.epoch(k).bini         = EEG.event(ei).bini;
        EEG.epoch(k).binrt        = EEG.event(ei).binrt;
        % EEGLAB expects every event to carry its own containing epoch
        % number once EEG.trials > 1 (eeg_checkset errors "the event info
        % structure does not contain an 'epoch' field" otherwise --
        % surfaced by pop_saveset on export, since nothing internal to
        % Alakazam itself ever reads this field). Set on each trial's own
        % anchor event only, matching this epoching model's one-anchor-
        % per-trial design (see EEG.epoch itself, above).
        EEG.event(ei).epoch = k;
    end

    % Every event that never matched a bin belongs to no trial in this
    % one-anchor-per-trial model. Leaving it at MATLAB's default [] for a
    % struct field none of its siblings set is NOT safe to trust to
    % eeg_checkset's own pruning: struct-field comma-list concatenation
    % (eeg_checkset's own [EEG.event.epoch]) silently DROPS an empty entry
    % rather than keeping a placeholder, so an all-[] event can survive
    % that pruning check undetected and reach eeg_checkset's later "build
    % epoch structure" step instead, where its .epoch no longer matches
    % every other field's length and throws inside eeg_point2lat -- surfaced
    % only as EEGLAB's own blocking "minor problem encountered when
    % generating the EEG epoch structure" dialog, which stops a template
    % partway through. Whether that happens depends on how large an unmatched
    % event's own stale, still-continuous-recording latency is relative to
    % this dataset's pnts*trials. 0 is an explicit, always-present,
    % always-invalid epoch number (eeg_checkset's own check is
    % `allepochs < 1 | allepochs > EEG.trials`), so it participates in the
    % concatenation like every other event's real epoch number and is
    % reliably pruned by eeg_checkset's own early cleanup, before the fragile
    % step above is ever reached.
    nonAnchor = setdiff(1:numel(EEG.event), allEvents);
    for i = nonAnchor
        EEG.event(i).epoch = 0;
    end

    % An anchor's own .latency is still on the ORIGINAL CONTINUOUS-recording
    % sample numbering at this point; EEGLAB expects it on the per-epoch
    % concatenated timeline once EEG.trials > 1 (see
    % rewriteEpochedEventLatencies' own header comment). Rewrite it here,
    % right after epoching, so the dataset stays EEGLAB-consistent for
    % every later pipeline step (AutoEyeICA onward), not just deferred to
    % eventual .set export (onExportSet.m calls the same function again;
    % it is idempotent, so that is harmless, defence-in-depth redundancy).
    EEG = rewriteEpochedEventLatencies(EEG);

    % The bins hold no lists of their own; a caller's bindesc that still has
    % them (built before 2026-10-24) loses them here.
    bindesc = rmfield(bindesc, intersect(fieldnames(bindesc), {'events', 'rt', 'trials'}));
end
