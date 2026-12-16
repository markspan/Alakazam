function [EEG, options] = DefineBins(input, varargin)
%% DefineBins  Assign events to ERP bins with an event-selection language.
%
% DefineBins replaces the ERPLAB EVENTLIST + BINLISTER step with a small,
% readable event-selection language. Each statement defines one bin as a
% predicate over the events in the recording; every event that satisfies the
% predicate becomes a time-locked point for that bin. Nothing is reshaped
% here (the data stays CONTINUOUS): DefineBins only tags events with their
% bin membership, so a later EpochBins step can cut the epochs and an
% AverageBins step can average per bin.
%
% TOOLBOX OR OWN CODE. This replaces ERPLAB's EVENTLIST and BINLISTER, which
% Alakazam does not install; ERPLAB bin descriptor files are translated into
% this language (erplabBdfToBinScript) rather than run. Epoching follows
% EEGLAB's and ERPLAB's latency rule (floor, below). Measured against
% BINLISTER on Luck's N2pc data (Docs/luck.md): 642 of 642 events in the same
% bins, and the epochs bit-identical to pop_epochbin.
%
% Signature (Alakazam transformation contract):
%   [EEG, options] = DefineBins(input)        % interactive: prompt for a script
%   [EEG, options] = DefineBins(input, opts)  % replay: opts is a stored struct
%
% The returned OPTIONS struct carries .script (the text the user typed) and
% .bins (the compiled query plan). On replay the compiled plan is evaluated
% directly against the new dataset's events - no re-parsing, no eval of text.
%
% The language itself (lexer, parser, evaluator, epoch cutter) lives in
% @DefineBinsEngine, one method per file, alongside this transformation
% (src/Transformations/DefineBins/); the modal script editor lives in
% DefineBinsDialog.m (beside this file), matching every other transformation's own
% dialog. This file stays the callable transformation itself, orchestrating
% the two: the plugin contract dispatches transformations with
% feval('DefineBins', ...), which needs a plain function returning
% [EEG, options], not a class.
%
%% LANGUAGE
%
% One statement per bin (the ':' after the label is optional):
%
%   bin <n> "<label>" : <expr>
%
% <expr> is a boolean combination (and / or / not, grouped with parentheses;
% 'and' between two adjacent terms is optional) of three kinds of terms, all
% evaluated relative to a candidate event e:
%
%   * anchor     a marker code (or set of codes), true when e's own marker
%                matches one of them. Codes are integers (112) or quoted text
%                markers ("S112"); a quoted marker may use wildcards, ? for
%                any single character and * for any run ("s??" matches s + two
%                characters). A set of alternatives is written either
%                pipe-separated (112|122) or as a braced list, which reads
%                well for many markers: {"s11" "s22" "s33" "s44"} (elements
%                separated by spaces and/or commas). Both forms may be used
%                anywhere a code appears, including inside next(...)/any(...).
%
%   * relation   a constraint on a neighbouring event, measured as a signed
%                delay from e (positive = later):
%                   next(code)                the nearest following event of
%                                             that code (skipping others)
%                   prev(code)                the nearest preceding event
%                   adjacent(code)            the immediately next event must
%                                             be that code
%                   any(code) within (lo,hi]  some event of that code exists
%                                             in the window
%                Any relation may be constrained by a window:
%                   ... within (200,1200] ms
%                Interval notation is explicit about open/closed bounds and
%                takes an optional unit (ms, the default; samples; or events,
%                an ordinal count in the event stream instead of elapsed time
%                -- within [-2,-2] events means "exactly two events before",
%                immune to jitter in the interval itself, e.g. from variable
%                RTs). Windows are signed, so [-1200,-200) means "before".
%
% EVENT FIELDS. A third kind of term, 'field <name> within <window>', tests
% a number the candidate event carries itself, such as the interbeat
% interval the Heartbeats plugin gives every beat; the window has no unit:
%
%   bin 1 "Long intervals" : "heartbeat" and field ibi within (1000,2000]
%
% REACTION TIME. A bin matched through a forward relation records the delay
% to that neighbour, and 'rt within <window>' keeps the matches whose delay
% lies in the window. Its bounds may be numbers of ms or relative to the
% bin's own reaction times in the recording being processed, so one script
% trims every participant at their own cutoff:
%
%   bin 1 "Trimmed" : 112 and next(118) rt within (150, mean + 2.5 sd] ms
%
% THE EPOCH, the window cut around every matched event, is shared by all
% bins and comes from one of two places:
%
%   * an epoch statement in the script, in the same interval notation as a
%     relation's window:  epoch [-200,800] ms  (or [lo,hi] samples);
%   * the "Epoch start (ms)"/"Epoch stop (ms)" fields above the script
%     editor, or programmatically struct('script', ..., 'epoch',
%     struct('lo', -200, 'hi', 800, 'unit', 'ms')).
%
% The script's statement wins when both are given, and the post-run summary
% says so when it overrode a different window. With neither (the fields
% both blank and no epoch line) the data stays continuous and only the bin
% tags are added; with tagsOnly true (Deconvolve) any epoch is ignored for
% the same result. With an epoch, DefineBins returns a segmented
% (channels x time x trials) dataset that plots in EpochView.
%
% Example (the N400-style case: a target whose response falls in a plausible
% reaction-time window):
%
%   epoch [-200,800] ms
%   bin 1 "Related"   : 112 and next(118) within (200,1200] ms
%   bin 2 "Unrelated" : 122 and next(118) within (200,1200] ms
%   bin 3 "No response": (112|122) and not next(118) within (0,2000] ms
%
% Lines beginning with % or # are comments. See bin_language.md for the full
% reference.
%
%% RESULT
%
% Adds to EEG:
%   EEG.bindesc(b) : struct per bin with fields index, label, script, plan,
%                    combo, n (how many events it matched), rtTrim (for a
%                    bin whose 'rt within' window is relative to the mean
%                    reaction time, e.g. (150, mean + 2.5 sd] ms: the mean,
%                    sd and bounds it resolved to in this recording, and how
%                    many trials it removed; [] otherwise), and filters (for
%                    every other test about the bin's trials as a whole,
%                    such as rank(rt) within [0, 50] or field ibi within
%                    (median, inf): the test, the statistics of its values,
%                    the window it resolved to and how many trials it
%                    removed; [] when there are none). Which events are in
%                    a bin is not listed here but on the events:
%   EEG.event(i).bini : row vector of bin numbers this event belongs to
%                    (ERPLAB-style; an event may be in several bins), and
%   EEG.event(i).binrt : beside it, the delay to the neighbour each of those
%                    bins captured (ms; NaN when none), the reaction time.
% With an .epoch window (see above) it also segments EEG.data into
% channels x time x trials, sets DataFormat = 'EPOCHED', fills EEG.times and
% EEG.epoch (one entry per trial, carrying its event's .bini and .binrt, the
% one store of bin membership once epoched: see TransTools.BinMembership),
% and records in EEG.etc.alz.epochStart the sample of the input each trial
% starts at. Run on data that is already epoched, without a window, it tags
% the events again and copies their tags onto the trials.
%
%% WHICH SAMPLE IS t = 0
%
% Event latencies are fractional once a recording has been resampled (a
% 1024->256 Hz file carries latencies ending .00, .25, .50 and .75), so the
% sample labelled t = 0 in each epoch has to be chosen. DefineBins TRUNCATES
% the latency (floor), which is what EEGLAB does (epoch.m: pos0 =
% floor(events(index)*srate)) and what ERPLAB's pop_epochbin does.
%
% This matters when comparing Alakazam against those tools, so it is worth
% being explicit that it is a choice and not an accident. Truncating puts the
% t = 0 sample up to a full sample BEFORE the event, giving every latency
% measure a systematic half-sample bias (about 2 ms at 256 Hz); rounding to
% the nearest sample would remove that bias and halve the worst-case error.
% Alakazam truncates anyway, because a uniform half-sample bias shifts every
% condition equally and so cancels in difference waves and condition
% contrasts, whereas being unable to reproduce a published ERPLAB result does
% not cancel. Validated against Luck's own published output: with floor,
% Alakazam's epochs are bit-identical to pop_epochbin's, and the full
% DefineBins + Baseline + ArtefactDetect + Average chain reproduces a
% published erpset to 0.0004 uV with exactly ERPLAB's trial counts
% (Docs/luck.md has the figures, and what rounding cost instead).
%
% See also: Epoch, Segmentation, Average, DEFINEBINSENGINE, DEFINEBINSDIALOG.

    %% Guard input
    if nargin < 1
        throw(MException('Alakazam:DefineBins', ...
            ['I''m afraid DefineBins needs a dataset to work on, and none was given ' ...
             'here. This usually happens when it''s called directly rather than run ' ...
             'from the Alakazam gallery (or dragged onto a dataset) -- would you try ' ...
             'that instead?']));
    end

    EEG = input;

    %% Mode: interactive (Init) or replay (stored options struct)
    % nargin is already known >= 1 (see the guard above), so InitGuard's own
    % "no dataset" check never fires here -- this call only supplies the
    % opts-default-to-'Init'/interactive-flag half of what it does, kept
    % separate from DefineBins' own more specific "needs a dataset" message.
    [options, interactive] = TransTools.InitGuard(nargin, 'Alakazam:DefineBins', varargin{:});
    epochNote = '';

    if interactive
        template = [ ...
            '% Codes are markers; ? = any char; { } lists alternatives; | is or.'              newline ...
            '% Relations: next(c) prev(c) adjacent(c) any(c) within (lo,hi] ms/samples/events.' newline ...
            '% let names a reusable expression (codes or relations); = makes a difference bin.' newline ...
            'let related = {"s11" "s22" "s33" "s44" "s55"}'                                    newline ...
            'bin 1 "Related"    related           and next("S201") within (200,1200] ms'       newline ...
            'bin 2 "Unrelated"  "s??" not related and next("S201") within (200,1200] ms'       newline ...
            'bin 3 "Effect"     = bin 1 - bin 2' ];

        % Prefill with the last script and epoch bounds run in this workspace
        % (see TransformSettings), falling back to the built-in template on
        % first use.
        stored = TransformSettings.get('DefineBins');
        if isempty(stored); stored = struct(); end
        if isfield(stored, 'script'); default = stored.script; else; default = template; end
        if isfield(stored, 'epochStart')
            prevEpoch = {stored.epochStart, stored.epochStop};
        else
            prevEpoch = {'-200', '800'};
        end

        result = DefineBinsDialog(default, prevEpoch);
        if isempty(result)
            % Cancel is not a failure. Returning an empty EEG is how every
            % other transformation says "the user changed their mind":
            % Alakazam.onTransformation reads it as cancelled, persists
            % nothing and shows nothing. This used to throw instead, so
            % backing out of the dialog raised an error the user then had
            % to dismiss -- a second click to undo a decision they had
            % already made.
            EEG = [];
            options = [];
            return;
        end

        script   = result.script;
        fieldWin = DefineBinsEngine.parseEpochBounds(result.start, result.stop);   % may throw parse errors
        spec     = DefineBinsEngine.parseSpec(script);                            % may throw parse errors
        [epochWin, epochNote] = effectiveEpoch(spec.epoch, fieldWin);

        % Remember the epoch bounds regardless of whether the script itself
        % turns out to be valid -- a typo in the script is no reason to
        % discard separately-fine epoch bounds -- but both are only reached
        % (and so only remembered) once parseSpec above has already
        % succeeded, so in practice they are always saved together.
        stored.script     = script;
        stored.epochStart = result.start;
        stored.epochStop  = result.stop;
        TransformSettings.set('DefineBins', stored);

        options = struct('script', script, 'bins', spec.bins, 'epoch', epochWin);
    elseif isstruct(options) && isfield(options, 'script') && ~isfield(options, 'bins')
        % Script mode: parse a supplied script without a dialog (for scripting
        % and tests). Optionally carries an 'epoch' window struct, which an
        % epoch statement in the script overrides; with tagsOnly true, any
        % epoch is ignored and the data stay continuous (Deconvolve, which
        % fits its own window against the continuous recording).
        script = char(options.script);
        spec   = DefineBinsEngine.parseSpec(script);
        if isfield(options, 'epoch'); passedWin = options.epoch; else; passedWin = []; end
        epochWin = effectiveEpoch(spec.epoch, passedWin);
        if logical(TransTools.FieldOr(options, 'tagsOnly', false))
            epochWin = [];
        end
        options = struct('script', script, 'bins', spec.bins, 'epoch', epochWin);
    else
        if ~isstruct(options) || ~isfield(options, 'bins')
            throw(MException('Alakazam:DefineBins', ...
                ['DefineBins was asked to replay a previous run, but I''m afraid the ' ...
                 'stored settings it was given do not look like ones DefineBins itself ' ...
                 'produced (there is no .bins field). This should not normally happen ' ...
                 'from the gallery or drag-and-drop; if you are calling DefineBins ' ...
                 'programmatically, would you pass either the char/string it should ' ...
                 'parse as a script (struct(''script'', ...)), or the exact options ' ...
                 'struct DefineBins previously returned?']));
        end
        spec.bins = options.bins;
        if isfield(options, 'epoch'); epochWin = options.epoch; else; epochWin = []; end
    end
    bins = spec.bins;

    if isempty(bins)
        throw(MException('Alakazam:DefineBins', ...
            ['Your script does not define any bins, I''m afraid, so there is nothing ' ...
             'for DefineBins to do just yet. Would you add at least one line like:' newline newline ...
             '    bin 1 "My first bin" 112' newline newline ...
             '(a bin number, a quoted label, then which events belong to it).']));
    end

    %% Validate events
    if ~isfield(EEG, 'event') || isempty(EEG.event) ...
            || ~isfield(EEG.event, 'type') || ~isfield(EEG.event, 'latency')
        throw(MException('Alakazam:DefineBins', ...
            ['This dataset has no usable events for DefineBins to match against, ' ...
             'I''m afraid (EEG.event is empty, or missing the .type/.latency fields ' ...
             'every event needs). Would you check that the recording was imported ' ...
             'with its event markers intact, and that no earlier step removed them?']));
    end

    %% Match every bin's predicate against every event, and tag EEG.event
    [EEG, bindesc, centerLat, zeroLat] = DefineBinsEngine.evaluateBins(EEG, bins);
    % Bins written with 'every' cut their stretches into consecutive epochs.
    [EEG, bindesc, centerLat, zeroLat] = DefineBinsEngine.segmentEvents(EEG, bins, bindesc, ...
        epochWin, centerLat, zeroLat);

    %% Cut epochs when an epoch window was given (dialog), so the result plots
    %  as an epoched dataset (EpochView). Without it, the data stays continuous
    %  and only the bin tags are added.
    if ~isempty(epochWin)
        [EEG, bindesc] = DefineBinsEngine.cutEpochs(EEG, bindesc, epochWin, centerLat, zeroLat);
    elseif (isfield(EEG, 'data') && size(EEG.data, 3) > 1) ...
            || strcmpi(TransTools.FieldOr(EEG, 'DataFormat', ''), 'EPOCHED')
        % Bins tagged again on trials already cut: each trial takes its own
        % events' new tags, the store a trial's bins are read from.
        EEG = TransTools.BinMembership.fromEvents(EEG);
    end
    EEG.bindesc = bindesc;

    %% Interactive summary
    if interactive
        reportBins(bindesc, EEG, epochNote);
    end
end

function [win, note] = effectiveEpoch(scriptWin, otherWin)
%EFFECTIVEEPOCH  The epoch to cut: the script's epoch statement when there is
%   one, otherwise OTHERWIN (the dialog's fields, or an epoch passed in).
%   NOTE says so when the script overrode a different window, for the
%   post-run summary: a field that was ignored should not look as though
%   it counted.
    note = '';
    if isempty(scriptWin)
        win = otherWin;
        return;
    end
    win = scriptWin;
    if ~isempty(otherWin) && ~(otherWin.lo == scriptWin.lo && otherWin.hi == scriptWin.hi ...
            && strcmpi(otherWin.unit, scriptWin.unit))
        note = sprintf(['The script''s epoch line (%g to %g %s) was used; the Epoch ' ...
            'start/stop fields (%g to %g %s) were not.'], scriptWin.lo, scriptWin.hi, ...
            scriptWin.unit, otherWin.lo, otherWin.hi, otherWin.unit);
    end
end

function reportBins(bindesc, EEG, epochNote)
%REPORTBINS  Post-run summary popup (interactive mode only): per-bin match
%   counts and mean reaction times, plus the resulting segmentation shape,
%   and EPOCHNOTE when the script's epoch line overrode the dialog's fields.
    lines = strings(0, 1);
    if nargin >= 3 && ~isempty(epochNote)
        lines(end+1) = string(epochNote);
        lines(end+1) = "";
    end
    for b = 1:numel(bindesc)
        d = bindesc(b);
        [~, rts] = TransTools.BinMembership.of(EEG, b);
        valid = ~isnan(rts);
        if any(valid)
            rtStr = sprintf('  (mean delay %.0f ms)', mean(rts(valid)));
        else
            rtStr = '';
        end
        lines(end+1) = sprintf('bin %d "%s": %d events%s', ...
            d.index, d.label, d.n, rtStr); %#ok<AGROW>
        if isfield(d, 'rtTrim') && ~isempty(d.rtTrim)
            lines(end+1) = "    " + rtTrimLine(d.rtTrim); %#ok<AGROW>
        end
        if isfield(d, 'filters')
            for f = 1:numel(d.filters)
                lines(end+1) = "    " + filterLine(d.filters(f)); %#ok<AGROW>
            end
        end
    end
    if isfield(EEG, 'DataFormat') && strcmpi(EEG.DataFormat, 'EPOCHED')
        lines(end+1) = sprintf('--> segmented: %d epochs x %d samples', ...
            EEG.trials, EEG.pnts); %#ok<AGROW>
    end
    % A uifigure (infoDialog), not helpdlg's older kind of figure, so the
    % guided tour can point at its OK.
    infoDialog(strjoin(lines, newline), 'DefineBins: bins created');
end

function line = rtTrimLine(trim)
%RTTRIMLINE  One summary line for a reaction-time window relative to the
%   mean: what it was computed from, the window it came to, and how many
%   trials it dropped. A window that could keep nothing says why, so an
%   empty bin is never left unexplained.
    if ~isempty(trim.note)
        line = sprintf('rt window: no trials kept, %s', trim.note);
        return;
    end
    brackets = '[(';
    closers  = '])';
    line = sprintf(['rt window %c%.0f, %.0f%c ms (mean %.0f, sd %.0f ms, from %d ' ...
        'reaction times): %d trials removed'], brackets(trim.loOpen + 1), trim.lo, ...
        trim.hi, closers(trim.hiOpen + 1), trim.mean, trim.sd, trim.nRt, trim.removed);
end

function line = filterLine(record)
%FILTERLINE  One summary line for a test about the bin's trials: the window
%   it came to in this recording, from how many values, and how many trials
%   it dropped; or, when it could keep none, why.
    if ~isempty(record.note)
        line = sprintf('%s: no trials kept, %s', record.text, record.note);
        return;
    end
    brackets = '[(';
    closers  = '])';
    line = sprintf('%s came to %c%s, %s%c (from %d values): %d trials removed', ...
        record.text, brackets(record.loOpen + 1), boundText(record.lo), ...
        boundText(record.hi), closers(record.hiOpen + 1), record.n, record.removed);
end

function text = boundText(v)
    if isinf(v)
        text = strrep(sprintf('%g', v), 'Inf', 'inf');
    else
        text = sprintf('%.4g', v);
    end
end
