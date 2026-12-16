function [EEG, bindesc, centerLat, zeroLat] = segmentEvents(EEG, bins, bindesc, win, centerLat, zeroLat)
%SEGMENTEVENTS  Cut the stretches of the bins written with 'every' into
%   consecutive epochs, before cutEpochs cuts them.
%
%       bin 6 "Rest" 150 every 2000 ms within [1000, 59000] ms
%       epoch [0, 2000] ms
%
%   For every event such a bin matched, the stretch WITHIN (from that event)
%   is covered by epochs of the script's epoch length, one starting every STEP:
%   the first starts at the window's start, and the last is the last one that
%   ends inside it. A step shorter than the epoch overlaps them, as a Welch
%   spectrum overlaps its segments; a longer one leaves gaps.
%
%   HOW. Each epoch becomes an event of its own: a copy of the matched event
%   moved so that the epoch window around it covers that piece of the stretch,
%   carrying only this bin, and marked with .segment (1, 2, ... within the
%   stretch) and .segmentOf (the latency, in samples, of the event it was cut
%   from, which tells the stretches apart). The matched
%   event leaves the bin; it stays a trial only if another bin has it. The
%   events are then put back in time order, and cutEpochs cuts every one of
%   them as it cuts any other. So a segment is an ordinary trial: averaging,
%   rejection, Spectral Measure and the bins' counts all treat it as one.
%
%   WHY ITS OWN STEP. A recording usually marks the start of a resting block,
%   not every two seconds of it, and a 60-second epoch is a poor unit for a
%   spectrum (one periodogram, nothing to average) and cannot share a dataset
%   with the shorter epochs of a task, since every trial of a dataset has the
%   same length. Cut into pieces of the task epochs' length, rest and task are
%   in one dataset, and a measure can use one set of trials for the other
%   (peak(7, 13, O1 Oz O2, bins Rest)).
%
%   CENTERLAT and ZEROLAT (evaluateBins) are extended to the new events and
%   reordered with them. BINDESC's .n counts the segments.
%
%   See also EVALUATEBINS, CUTEPOCHS, PARSEBINSTATEMENT.
    hasSegment = arrayfun(@(b) isfield(b, 'segment') && ~isempty(b.segment), bins);
    if ~any(hasSegment)
        return;
    end
    if isempty(win)
        throw(MException('Alakazam:DefineBins', ['A bin is cut into pieces with ''every'', ' ...
            'but there is no epoch window to give the pieces their length. Would you add ' ...
            'an epoch line, e.g. epoch [0, 2000] ms?']));
    end
    srate = EEG.srate;
    toSamples = @(v, unit) iff(strcmpi(unit, 'samples'), v, v / 1000 * srate);
    loS = round(toSamples(win.lo, win.unit));
    pnts = round(toSamples(win.hi, win.unit)) - loS;

    if ~isfield(EEG.event, 'segment');   [EEG.event.segment] = deal([]);   end
    if ~isfield(EEG.event, 'segmentOf'); [EEG.event.segmentOf] = deal([]); end
    added = EEG.event([]);
    addedCenter = [];
    addedZero = [];
    for b = find(hasSegment)
        seg = bins(b).segment;
        index = bins(b).index;
        stepS = round(toSamples(seg.step, seg.stepUnit));
        if stepS < 1
            throw(MException('Alakazam:DefineBins', ['bin %g "%s": the step of ''every'' ' ...
                'rounds to no samples at %g Hz.'], index, bins(b).label, srate));
        end
        fromS = round(toSamples(seg.window.lo, seg.window.unit));
        toS = round(toSamples(seg.window.hi, seg.window.unit));
        count = 0;
        for e = find(cellfun(@(x) any(x == index), {EEG.event.bini}))
            member = EEG.event(e).bini == index;
            rts = EEG.event(e).binrt;
            rt = NaN;
            if numel(rts) == numel(member)
                rt = rts(member);
            end
            starts = (centerLat(e) + fromS):stepS:(centerLat(e) + toS - pnts);
            for k = 1:numel(starts)
                ev = EEG.event(e);
                ev.latency = starts(k) - loS;   % the epoch around it starts at STARTS(k)
                ev.bini = index;
                ev.binrt = rt(1);
                ev.segment = k;
                ev.segmentOf = EEG.event(e).latency;
                added(end + 1) = ev; %#ok<AGROW>
                addedCenter(end + 1) = starts(k) - loS; %#ok<AGROW>
                addedZero(end + 1) = starts(k) - loS; %#ok<AGROW>
            end
            count = count + numel(starts);
            % the matched event itself leaves this bin
            EEG.event(e).bini = EEG.event(e).bini(~member);
            if numel(rts) == numel(member)
                EEG.event(e).binrt = rts(~member);
            end
        end
        bindesc([bindesc.index] == index).n = count;
    end

    events = [EEG.event, added];
    centerLat = [centerLat(:)', addedCenter];
    zeroLat = [zeroLat(:)', addedZero];
    [~, order] = sort([events.latency]);
    EEG.event = events(order);
    centerLat = centerLat(order);
    zeroLat = zeroLat(order);
end

function v = iff(cond, a, b)
    if cond, v = a; else, v = b; end
end
