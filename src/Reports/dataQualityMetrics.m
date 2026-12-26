function q = dataQualityMetrics(epoched, averaged, windows, rejectionRan)
%DATAQUALITYMETRICS  Per-subject ERP data-quality metrics, adapted from the
%   pupillometry data-quality assessment of Mathot & Vilotijevic (2023,
%   Behav Res Methods, "Methods in cognitive pupillometry"). Their section
%   is built around four questions, each of which has a direct ERP
%   counterpart:
%
%     Pupillometry (Mathot & Vilotijevic)   ERP counterpart computed here
%     -----------------------------------   -----------------------------
%     % missing samples / blinks per trial   % trials rejected (all-NaN),
%                                            % channel-epochs flagged
%     blinks per trial BY CONDITION and by   rejection rate per BIN per
%     participant (their Fig. 9)             subject -- see below
%     histogram of baseline pupil size;      histogram of per-trial
%     z-score it, flag |z| > 2               pre-stimulus noise; same rule
%     gaze deviation over time               per-channel baseline SD
%
%   The condition-wise one is the point of the whole exercise, and the
%   reason this is worth a report rather than a single number: a rejection
%   rate that DIFFERS between bins biases the ERP contrast itself, exactly
%   as a condition-dependent blink rate biases a pupil contrast. A high
%   but even rejection rate costs power; an uneven one costs validity.
%
%   Two deliberate departures from the pupillometry original:
%
%   1. Their baseline metric is baseline pupil SIZE. The literal ERP
%      translation (mean pre-stimulus amplitude) is useless here, because
%      Alakazam's own Baseline transformation sets it to exactly zero by
%      construction. The pre-stimulus SD is used instead: it survives
%      baseline correction, and it is what ERP practice already treats as
%      the per-trial noise estimate.
%   2. SME (standardized measurement error, Luck et al. 2021) is reported
%      alongside. It has no pupillometry analogue but is the field's own
%      headline single-subject quality statistic, so leaving it out of an
%      ERP quality report would be perverse. It appears at two grains:
%      AVERAGED.aSME, the whole-epoch figure Average.m already computes,
%      and, when WINDOWS is supplied, the SME of each Measure window's own
%      score (see erpScoreSME). The second is the one Luck et al. actually
%      argue for, since SME is only interpretable as the error on the score
%      you report: a whole-epoch summary averages together a time range the
%      subject was clean in and one they were not.
%
%   Nothing here excludes anything. Mathot & Vilotijevic's own advice is
%   that exclusion criteria be specified in advance and reported
%   transparently; this reports, and leaves the decision with the user.
%
%   A NOTE ON WHAT "REJECTED" MEANS HERE. A trial counts as rejected when
%   every one of its channels is entirely NaN, which is what ArtefactDetect
%   and ManualReject both write. It is NOT, however, the only way to get
%   one: DefineBins leaves an epoch empty when it crosses a break in the
%   recording, or when its event is past the end of the file or has no usable
%   latency. The first kind it records, and it is counted here
%   (.n_trials_break). The others are indistinguishable from a rejected trial
%   in the data, so REJECTIONRAN says whether any artefact step is actually in
%   this dataset's processing chain, and the report words the count
%   accordingly rather than asserting a cause it cannot check. An epoch that
%   merely OVERLAPS the recording edge is a different case and is counted
%   separately, as truncated (see below).
%
%   AND WHAT "INTERPOLATED" MEANS. The NaN convention above can only ever
%   describe data that was REMOVED. ArtefactDetect and ManualReject can both
%   instead RECONSTRUCT a flagged channel-epoch from its neighbours, which
%   leaves real numbers in the cell -- invisible to every count here, and
%   indistinguishable from a channel that was never flagged at all. Those two
%   therefore record EEG.etc.alz.interpolated (logical nChan x nTrials), the
%   only trace reconstruction leaves, and it is reported separately: a
%   reconstructed cell is neither rejected nor clean, and rolling it into
%   either would misstate the recording. See
%   TransTools.InterpolateFlaggedCells.
%
%   EPOCHED is the segmented dataset (channels x samples x trials, with
%   rejected data already set to NaN by ArtefactDetect/ManualReject).
%   AVERAGED is its Average result, or [] when there is none (only the
%   whole-epoch SME column depends on it). WINDOWS is a cell array of
%   Measure window structs (a downstream Measure node's own
%   EEG.measurements), or {} when the subject has no Measure result yet.
%   REJECTIONRAN is true/false when the caller knows whether an
%   ArtefactDetect or ManualReject step is in this dataset's chain (see
%   Alakazam.collectDataQualityEntries, which reads it off the tree), or []
%   when it does not.
%
%   Returns a struct of seven long-format tables, one row per unit of
%   analysis, ready for exportDataQualityCSVs:
%     q.subject         scalar struct: n_trials/n_rejected/pct_rejected/...
%     q.byBinChannel    struct array, one row per (bin, channel)
%     q.byTrial         struct array, one row per (trial, bin) membership
%     q.byWindowChannel struct array, one row per (window, bin, channel);
%                       empty when WINDOWS is empty
%     q.provenance      struct array, one row per cleaning step x item:
%                       WHAT each step did, rather than how much was lost.
%                       Which detector cost which trials, and what the
%                       correction steps removed. Empty when no step in the
%                       chain recorded anything. See provenanceRows.
%     q.blinks          struct array, one row per bin: how many of its
%                       averaged trials hold a blink in the vertical EOG;
%     q.veog            struct array, one row per bin x sample: the bin's
%                       average vertical EOG. Both empty when there is no
%                       vertical EOG. See blinkRows.
%
%   NOISE IS A SCALP-CHANNEL MEASURE. Each byBinChannel row carries its
%   channel's group, 'EEG', 'EOG' or 'OTHER' (CHANNELGROUP: the recorded
%   type, or the label when no type was recorded), and the per-trial noise
%   is the mean over the 'EEG' channels only. An eye channel swings by
%   hundreds of microvolts on every blink, and a photodiode is not in
%   microvolts at all: in a GradCPT recording its pre-stimulus SD is some
%   60000 units against 3 to 11 uV on the scalp, so in a mean over every
%   channel it was the per-trial noise, and the baseline outliers were its
%   own. When no channel is scalp EEG, every channel counts, as in
%   EEGCHANNELMASK.
%
%   See also ERPSCORESME, EXPORTDATAQUALITYCSVS, GENERATEDATAQUALITYREPORT,
%   AVERAGE, MEASURE.
    if ~isfield(epoched, 'data') || isempty(epoched.data) || ndims(epoched.data) < 3
        throw(MException('Alakazam:dataQualityMetrics', ...
            ['I''m afraid data-quality metrics need segmented (epoched) data with more than one ' ...
             'trial, so there is a trial-to-trial distribution to describe.']));
    end
    if nargin < 2
        averaged = [];
    end
    if nargin < 3 || isempty(windows)
        windows = {};
    end
    if nargin < 4 || isempty(rejectionRan)
        rejectionRan = NaN;   % unknown: caller did not say
    else
        rejectionRan = double(logical(rejectionRan));
    end

    [nChan, ~, nTrials] = size(epoched.data);
    labels = TransTools.ChannelLabels(epoched, nChan);
    groups = channelGroups(epoched, labels);
    noiseChannels = strcmp(groups, 'EEG');
    if ~any(noiseChannels)
        noiseChannels(:) = true;
    end
    [baseIdx, isPrestimulus] = baselineSamples(epoched);

    % Rejection state, straight off the NaN convention ArtefactDetect and
    % ManualReject both write (see their own Scope options): a whole-epoch
    % rejection NaNs every channel, a channel-scoped one NaNs just that
    % channel's row -- so the two are told apart by how many channels of a
    % trial are gone, not by a separate flag either of them records.
    chanGone = false(nChan, nTrials);
    for t = 1:nTrials
        for c = 1:nChan
            chanGone(c, t) = all(isnan(epoched.data(c, :, t)));
        end
    end
    trialRejected = all(chanGone, 1);
    chanFlagged = chanGone & ~repmat(trialRejected, nChan, 1);

    % INTERPOLATED cells cannot be read off the NaN convention at all: the
    % whole point of interpolation is that the cell holds real numbers again,
    % so a reconstructed channel-epoch is indistinguishable from one that was
    % never flagged. Counting it as clean would let a recording that had been
    % half rebuilt from its own neighbours report a spotless rejection rate.
    % The transformations that reconstruct data therefore leave a mask behind
    % (see TransTools.InterpolateFlaggedCells), and it is the only way to know.
    % Absent mask = nothing was interpolated, which is also the right answer
    % for every dataset produced before the mask existed.
    chanInterpolated = interpolatedMask(epoched, nChan, nTrials);

    % TRUNCATED trials: samples that are NaN across EVERY channel at once,
    % in a trial that still has usable data elsewhere. Neither detector
    % writes that pattern (ArtefactDetect and ManualReject NaN whole
    % channels or whole trials, never a sample range across all of them),
    % so it can only come from DefineBins/cutEpochs, which allocates the
    % epoch stack as NaN and fills only the part of each epoch that
    % overlaps the recording. An event too close to the start or end of the
    % file therefore yields a partly-empty epoch.
    %
    % Worth counting separately because it is otherwise invisible AND still
    % contributes: a truncated trial goes into the average through
    % Average's own omitnan, so its shortened span silently carries less
    % weight at the ends than the trials around it. If truncation clusters
    % in one condition (a block that ran up to the end of the recording),
    % it biases that condition's average exactly the way uneven rejection
    % would.
    sampleGone = squeeze(all(isnan(epoched.data), 1));   % samples x trials
    if nTrials == 1
        sampleGone = sampleGone(:);
    end
    trialTruncated = any(sampleGone, 1) & ~trialRejected;
    truncatedSamples = sum(sampleGone, 1);

    % Per-trial pre-stimulus noise: the SD over the baseline window, meaned
    % across the scalp channels (see the header). Channels flagged in THIS
    % trial are NaN and drop out via omitnan rather than poisoning the whole
    % trial's value.
    baselineSd = nan(1, nTrials);
    baselineSdChan = nan(nChan, nTrials);
    for t = 1:nTrials
        if trialRejected(t)
            continue;
        end
        for c = 1:nChan
            baselineSdChan(c, t) = std(epoched.data(c, baseIdx, t), 0, 'omitnan');
        end
        baselineSd(t) = mean(baselineSdChan(noiseChannels, t), 'omitnan');
    end

    % z over the KEPT trials only: including rejected (NaN) trials would
    % not change the mean/SD, but scoring a trial that is already gone as
    % an "outlier" would double-count it in every summary below.
    baselineZ = zScore(baselineSd);
    isOutlier = abs(baselineZ) > 2 & ~trialRejected;

    bins = binMemberships(epoched, nTrials);

    q.subject = struct( ...
        'n_channels', nChan, ...
        'n_trials', nTrials, ...
        'n_trials_rejected', sum(trialRejected), ...
        'pct_trials_rejected', pct(sum(trialRejected), nTrials), ...
        'n_channel_epochs_flagged', sum(chanFlagged(:)), ...
        'pct_channel_epochs_flagged', pct(sum(chanFlagged(:)), nChan * nTrials), ...
        'n_channel_epochs_interpolated', sum(chanInterpolated(:)), ...
        'pct_channel_epochs_interpolated', pct(sum(chanInterpolated(:)), nChan * nTrials), ...
        'n_trials_break', breakTrials(epoched, nTrials), ...
        'n_trials_truncated', sum(trialTruncated), ...
        'pct_trials_truncated', pct(sum(trialTruncated), nTrials), ...
        'max_truncated_pct_of_epoch', maxTruncation(truncatedSamples, trialTruncated, size(epoched.data, 2)), ...
        'rejection_ran', rejectionRan, ...
        'n_baseline_outlier_trials', sum(isOutlier), ...
        'pct_baseline_outlier_trials', pct(sum(isOutlier), nTrials), ...
        'median_baseline_sd_uv', median(baselineSd, 'omitnan'), ...
        'noise_prestimulus', isPrestimulus, ...
        'n_bins', numel(bins));

    q.byBinChannel = struct('bin', {}, 'channel', {}, 'channel_group', {}, 'n_trials', {}, 'n_trials_rejected', {}, ...
        'pct_trials_rejected', {}, 'n_flagged', {}, 'pct_flagged', {}, ...
        'n_interpolated', {}, 'pct_interpolated', {}, 'baseline_sd_uv', {}, 'sme_uv', {});
    for b = 1:numel(bins)
        member = bins(b).trials;
        for c = 1:nChan
            inBinRejected = trialRejected(member);
            q.byBinChannel(end + 1) = struct( ... %#ok<AGROW>
                'bin', bins(b).label, ...
                'channel', labels{c}, ...
                'channel_group', groups{c}, ...
                'n_trials', numel(member), ...
                'n_trials_rejected', sum(inBinRejected), ...
                'pct_trials_rejected', pct(sum(inBinRejected), numel(member)), ...
                'n_flagged', sum(chanFlagged(c, member)), ...
                'pct_flagged', pct(sum(chanFlagged(c, member)), numel(member)), ...
                'n_interpolated', sum(chanInterpolated(c, member)), ...
                'pct_interpolated', pct(sum(chanInterpolated(c, member)), numel(member)), ...
                'baseline_sd_uv', median(baselineSdChan(c, member), 'omitnan'), ...
                'sme_uv', smeFor(averaged, c, bins(b).index));
        end
    end

    q.byWindowChannel = windowSME(epoched, windows, bins, labels, nChan);

    q.provenance = provenanceRows(epoched, nChan, nTrials, averaged);

    q.byTrial = struct('bin', {}, 'trial', {}, 'baseline_sd_uv', {}, 'baseline_z', {}, ...
        'rejected', {}, 'baseline_outlier', {});
    for b = 1:numel(bins)
        for t = bins(b).trials
            q.byTrial(end + 1) = struct( ... %#ok<AGROW>
                'bin', bins(b).label, ...
                'trial', t, ...
                'baseline_sd_uv', baselineSd(t), ...
                'baseline_z', baselineZ(t), ...
                'rejected', double(trialRejected(t)), ...
                'baseline_outlier', double(isOutlier(t)));
        end
    end

    [q.blinks, q.veog] = blinkRows(epoched, bins, labels);
end

% ======================================================================= %
function [blinks, veog] = blinkRows(EEG, bins, labels)
%BLINKROWS  Blinks by condition, the confound Zhang et al. (2024) check
%   first: in each bin, how many of the trials that were averaged hold a
%   blink, and the bin's average vertical EOG, whose shape shows when the
%   blinks fall. A blink rate, or a blink timing, that differs between
%   conditions puts a difference into the ERP that is not the brain's.
%
%   The vertical EOG is the bipolar one (verticalEog). A blink is a step
%   in it of more than 100 uV, by ArtefactDetect's step function with its
%   own defaults (a 200 ms window, moved 50 ms at a time), over the whole
%   epoch. A trial whose vertical EOG holds no samples is left out: a
%   rejected trial, which is NaN on every channel and which Average leaves
%   out, or one whose EOG was rejected on its own. N_ASSESSED says how many
%   remain.
%
%   WHAT THE EOG HOLDS. By default the corrections leave the EOG channels as
%   they were recorded, so the EOG of the averaged trials still holds every
%   blink: it says where blinks were, not how much of them the correction left
%   in the scalp channels, which Zhang et al. measure with an EOG channel
%   corrected along with the rest. AutoICA can include the EOG, though, and a
%   pair takes the channel above the eye from the scalp. Blinks are then
%   missing from the signal and the counts are too low, so .corrected names
%   the EOG's channels that a correction changed.
%
%   BLINKS has one row per bin: .bin, .source (the channel, or the pair
%   subtracted), .corrected, .n_trials, .n_assessed, .n_blinks, .pct_blinks.
%   VEOG has one row per bin and sample: .bin, .time_ms, .veog_uv. Both are
%   empty when the dataset has no vertical EOG this recognises.
    blinks = struct('bin', {}, 'source', {}, 'corrected', {}, 'n_trials', {}, 'n_assessed', {}, ...
        'n_blinks', {}, 'pct_blinks', {});
    veog = struct('bin', {}, 'time_ms', {}, 'veog_uv', {});
    [signal, source, used] = verticalEog(EEG.data, labels);
    if isempty(source)
        return;
    end
    corrected = strjoin(labels(used(ismember(labels(used), correctedChannels(EEG, labels)))), ', ');
    srate = double(EEG.srate);
    winN = max(2, round(200 / 1000 * srate));
    stepN = max(1, round(50 / 1000 * srate));
    nTrials = size(signal, 3);
    assessed = false(1, nTrials);
    blink = false(1, nTrials);
    for t = 1:nTrials
        s = signal(1, :, t);
        if ~any(isfinite(s))
            continue;
        end
        assessed(t) = true;
        blink(t) = TransTools.LargestWindowValue(TransTools.MovingWindows(s, winN, stepN), 'step') > 100;
    end
    nSamp = size(signal, 2);
    if isfield(EEG, 'times') && numel(EEG.times) == nSamp
        times = double(EEG.times(:)).';
    else
        times = (0:nSamp - 1) / srate * 1000;
    end
    for b = 1:numel(bins)
        member = bins(b).trials;
        used = member(assessed(member));
        blinks(end + 1) = struct('bin', bins(b).label, 'source', source, 'corrected', corrected, ... %#ok<AGROW>
            'n_trials', numel(member), 'n_assessed', numel(used), ...
            'n_blinks', sum(blink(used)), 'pct_blinks', pct(sum(blink(used)), numel(used)));
        if isempty(used)
            continue;
        end
        wave = mean(signal(1, :, used), 3, 'omitnan');
        veog = [veog, struct('bin', repmat({bins(b).label}, 1, nSamp), ...
            'time_ms', num2cell(times), 'veog_uv', num2cell(wave))]; %#ok<AGROW>
    end
end

function changed = correctedChannels(EEG, labels)
%CORRECTEDCHANNELS  The channels whose signal a correction for eye movements
%   changed: those AutoICA or ICA decomposed and removed a component from, and
%   those AutoGEDAI denoised.
    changed = {};
    alz = alzStruct(EEG);
    for field = {'eyeICA', 'manualICA'}
        record = fieldOrEmpty(alz, field{1});
        if ~isstruct(record) || ~isfield(record, 'nRemoved') || ~(record.nRemoved > 0)
            continue;
        end
        if isfield(record, 'channels')
            changed = [changed, labelList(record.channels)]; %#ok<AGROW>
        elseif isfield(record, 'decomposition') && isfield(record.decomposition, 'icachansind')
            % A step from before the record held names: its channel numbers.
            rows = record.decomposition.icachansind;
            changed = [changed, labels(rows(rows <= numel(labels)))]; %#ok<AGROW>
        end
    end
    gedai = fieldOrEmpty(fieldOrEmpty(EEG, 'etc'), 'GEDAI');
    if isstruct(gedai) && isfield(gedai, 'excludedChannels')
        changed = [changed, setdiff(labels, labelList(gedai.excludedChannels))];
    end
end

function [signal, source, used] = verticalEog(data, labels)
%VERTICALEOG  The bipolar vertical EOG, above the eye minus below it, a
%   description of where it came from ('' when there is none), and the numbers
%   of the channels it is made of.
%
%   A channel already named VEOG or VEOG-bipolar is taken as it is: Luck's
%   preprocessed recordings carry one (its sign is whatever that recording
%   chose, which the step function ignores). Otherwise a channel below an
%   eye is subtracted from the frontal-pole channel above it: VEOG-lower
%   (ERP CORE's, under the right eye) from FP2, IO1 from FP1, IO2 from FP2.
%   Labels are compared without case, spaces, hyphens or underscores.
    signal = [];
    source = '';
    used = [];
    norm = lower(regexprep(labels, '[\s_\-]', ''));
    k = find(ismember(norm, {'veogbipolar', 'veog'}), 1);
    if ~isempty(k)
        signal = data(k, :, :);
        source = labels{k};
        used = k;
        return;
    end
    pairs = {'veoglower', 'fp2'; 'io1', 'fp1'; 'io2', 'fp2'};
    for p = 1:size(pairs, 1)
        below = find(strcmp(norm, pairs{p, 1}), 1);
        above = find(strcmp(norm, pairs{p, 2}), 1);
        if ~isempty(below) && ~isempty(above)
            signal = data(above, :, :) - data(below, :, :);
            source = sprintf('%s - %s', labels{above}, labels{below});
            used = [above, below];
            return;
        end
    end
end

% ======================================================================= %
function rows = windowSME(EEG, windows, bins, labels, nChan)
%WINDOWSME  One row per (Measure window, bin, channel): the SME of that
%   window's own score, computed from the single trials belonging to that
%   bin (see erpScoreSME for the analytic-vs-bootstrap choice).
%
%   A "Peak" window yields TWO scores, amplitude and latency, and so two
%   rows: Measure reports both from one window, but their SMEs are
%   different numbers in different units and cannot share a row.
%
%   A window whose peak is found in a REFERENCE channel is skipped rather
%   than approximated: the score then depends on another channel and is not
%   a per-channel function of the waveform erpScoreSME sees, so scoring it
%   per-channel anyway would report an SME for a measurement nobody made.
%
%   A window restricted to a subset of CHANNELS emits rows for exactly those
%   channels, and a window measured on a pool emits a row for the pool, for
%   the same reason in miniature: the others were never measured, so an SME
%   for them describes nothing.
    rows = struct('window', {}, 'bin', {}, 'channel', {}, 'measure', {}, ...
        'method', {}, 'sme_uv', {}, 'score', {});
    if isempty(windows) || ~isfield(EEG, 'times') || isempty(EEG.times)
        return;
    end
    times = EEG.times;

    for w = 1:numel(windows)
        win = windows{w};
        if ~isempty(fieldOrEmpty(win, 'refChannel'))
            continue;
        end
        winLabel = char(string(fieldOrEmpty(win, 'label')));
        [virtual, names] = measuredChannels(EEG, win, labels);
        if isempty(names)
            continue;
        end
        for scored = scoreVariants(win)
            variant = scored{1};
            for b = 1:numel(bins)
                member = bins(b).trials;
                if isempty(member)
                    continue;
                end
                [sme, method, score] = erpScoreSME(virtual(:, :, member), times, variant);
                for c = 1:numel(names)
                    if isnan(sme(c))
                        continue;
                    end
                    rows(end + 1) = struct( ... %#ok<AGROW>
                        'window', winLabel, 'bin', bins(b).label, 'channel', names{c}, ...
                        'measure', char(string(variant.measure)), 'method', char(method), ...
                        'sme_uv', sme(c), 'score', score(c));
                end
            end
        end
    end
end

function [virtual, names] = measuredChannels(EEG, win, labels)
%MEASUREDCHANNELS  The waveforms this window was actually measured on, per
%   trial, as channels x samples x trials, and their names: its electrodes, and
%   its pools as the mean of their members, as Measure forms them. A computed
%   measurement carries .channels as the resolved list Measure produced (see
%   computeWindow's {specs.label}); a window with none is all channels, which
%   is what Measure itself does with a blank selection. A channel this dataset
%   does not have is one derived in Measure's own "let" block after averaging,
%   which has no single trials to score.
    wanted = fieldOrEmpty(win, 'channels');
    if isempty(wanted)
        wanted = labels;
    end
    wanted = cellstr(string(wanted));
    specs = struct('label', {}, 'members', {});
    for k = 1:numel(wanted)
        try
            specs = [specs, measureChannelSpecs(wanted{k}, string(labels), 'quality')]; %#ok<AGROW>
        catch err
            if ~strcmp(err.identifier, 'Alakazam:Measure')
                rethrow(err);
            end
        end
    end
    names = {specs.label};
    virtual = nan(numel(specs), size(EEG.data, 2), size(EEG.data, 3));
    for c = 1:numel(specs)
        virtual(c, :, :) = mean(EEG.data(specs(c).members, :, :), 1, 'omitnan');
    end
end

function variants = scoreVariants(win)
%SCOREVARIANTS  The window structs to score, one per number the window
%   actually produces: a "Peak" window produces an amplitude AND a latency
%   (mirroring measureRowTypes' own peak -> {peak_amplitude, peak_latency}
%   split), everything else produces one.
    variants = {win};
    if strcmpi(strtrim(char(string(fieldOrEmpty(win, 'measure')))), 'peak')
        latencyWin = win;
        latencyWin.measure = 'Peak Latency';
        variants = {win, latencyWin};
    end
end

function v = fieldOrEmpty(s, name)
    if isstruct(s) && isfield(s, name)
        v = s.(name);
    else
        v = '';
    end
end

% ======================================================================= %
function [idx, isPrestimulus] = baselineSamples(EEG)
%BASELINESAMPLES  The pre-stimulus sample indices (times < 0), or the first
%   fifth of the epoch, with ISPRESTIMULUS false, when the dataset has no
%   usable time axis or its epochs start at zero or later. That is still an
%   estimate of the noise, but the response is in it, and the report says so.
    isPrestimulus = true;
    nSamp = size(EEG.data, 2);
    if isfield(EEG, 'times') && numel(EEG.times) == nSamp
        idx = find(EEG.times < 0);
        if numel(idx) >= 2
            return;
        end
    end
    isPrestimulus = false;
    idx = 1:max(2, round(nSamp / 5));
end

function n = breakTrials(EEG, nTrials)
%BREAKTRIALS  How many trials DefineBins left empty because their epoch crosses
%   a break in the recording (etc.alz.epochSpansBreak), 0 without that record.
    spans = fieldOrEmpty(alzStruct(EEG), 'epochSpansBreak');
    n = 0;
    if numel(spans) == nTrials
        n = nnz(spans);
    end
end

function bins = binMemberships(EEG, nTrials)
%BINMEMBERSHIPS  One entry per ordinary (non-combination) bin, .label /
%   .index / .trials. Combination bins are skipped: they have no trials of
%   their own (Average.m computes them from the other bins' averages), so
%   a rejection rate for one would be meaningless. A dataset with no bins
%   at all reports a single implicit "all" bin over every trial.
    bins = struct('label', {}, 'index', {}, 'trials', {});
    if ~isfield(EEG, 'bindesc') || isempty(EEG.bindesc)
        bins(1) = struct('label', 'all', 'index', NaN, 'trials', 1:nTrials);
        return;
    end
    for b = 1:numel(EEG.bindesc)
        if TransTools.IsComboBin(EEG.bindesc(b))
            continue;
        end
        % The bin's trials as the rest of the app reads them
        % (TransTools.BinMembership), within this dataset's trials.
        members = TransTools.BinMembership.of(EEG, b);
        bins(end + 1) = struct('label', char(string(EEG.bindesc(b).label)), ... %#ok<AGROW>
            'index', b, 'trials', members(members >= 1 & members <= nTrials)); %#ok<AGROW>
    end
    if isempty(bins)
        bins(1) = struct('label', 'all', 'index', NaN, 'trials', 1:nTrials);
    end
end

function v = smeFor(averaged, c, binIndex)
%SMEFOR  Average.m's own analytic SME for channel C in bin BINDEX, or NaN
%   when there is no Average result to read it from. Average stores aSME as
%   channels x bins for a binned dataset and channels x 1 for an unbinned
%   one, so an unbinned dataset (binIndex NaN) reads the single column.
    v = NaN;
    if isempty(averaged) || ~isfield(averaged, 'aSME') || isempty(averaged.aSME)
        return;
    end
    aSME = averaged.aSME;
    if c > size(aSME, 1)
        return;
    end
    if isnan(binIndex)
        v = aSME(c, 1);
    elseif binIndex <= size(aSME, 2)
        v = aSME(c, binIndex);
    end
end

function groups = channelGroups(EEG, labels)
%CHANNELGROUPS  CHANNELGROUP for each of LABELS, from the recorded type
%   where there is one and the label otherwise. Built from LABELS rather
%   than handed EEG.chanlocs as it is, so a dataset with no chanlocs, or
%   fewer entries than channels, still gets a group for every channel.
    types = repmat({''}, size(labels));
    if isfield(EEG, 'chanlocs') && isfield(EEG.chanlocs, 'type') && numel(EEG.chanlocs) >= numel(labels)
        for c = 1:numel(labels)
            types{c} = strtrim(char(string(EEG.chanlocs(c).type)));
        end
    end
    groups = channelGroup(struct('labels', labels, 'type', types));
end

function rows = provenanceRows(EEG, nChan, nTrials, averaged)
%PROVENANCEROWS  What each cleaning step in this branch actually did, one
%   row per step per item. See blankProvenanceRow for the column list.
%
%   The report can already say how many trials were lost. What it could not
%   say is WHICH step lost them, or what the correction steps changed --
%   and those are the questions that decide what to adjust. Rejection and
%   correction are both recorded on the dataset as they happen
%   (etc.alz.artefactDetectors, etc.alz.eyeICA, etc.alz.manualICA,
%   etc.GEDAI) and, because EEG.etc travels down the chain, all of it is
%   still here on the epoched node this function receives.
%
%   ONE LONG SHAPE, one row per step per item, because every row is "one
%   step did this much of something". But the SOMETHING differs per step --
%   epochs for rejection, components for ICA, channels for GEDAI -- so each
%   step's own figures get their own named columns rather than being packed
%   into one prose blob. The report then draws a separate, properly headed
%   table per step: a single table over all three could only label its
%   count column "n", which no reader could interpret without a legend, and
%   a legend is a second copy of the truth that rots.
%
%   Every row carries every column, blank where the column does not apply
%   to that step. That is what keeps this one CSV and one struct array
%   rather than three of each, and it is why the columns are named for what
%   they hold (channel_epochs, sensai, enova_epoch_max) rather than
%   generically.
%
%   NOTHING THE REPORT PLOTS OR TABULATES IS LEFT INSIDE .detail, which is
%   prose for a human and nothing else. A figure that regex-parses its own
%   sentences breaks silently the day the wording changes; that already
%   happened once here with the unique-epoch count.
%
%   Read defensively and NOT through TransTools: EEG.etc is EEGLAB's
%   free-form field, may be absent or not a struct, and this is IO code that
%   must stay usable without the Transformations package on the path. A
%   record of the wrong shape is skipped rather than guessed at.
    rows = emptyProvenanceRows();
    alz = alzStruct(EEG);

    % The eye track is joined first in any chain, so it is reported first.
    eye = eyeTrackingRow(EEG, blankProvenanceRow('', '', NaN, NaN));
    if ~isempty(eye)
        rows(end + 1) = eye;
    end

    % Overlap-corrected trials come from a model fitted to the continuous
    % recording, and what that model left out is as much a part of these
    % trials' history as any rejection after them.
    rows = [rows, deconvolutionRows(EEG, blankProvenanceRow('', '', NaN, NaN), nChan)];

    % Rejection, then correction, then the automated cleaning steps.
    rows = [rows, detectorRows(alz), eyeIcaRow(alz), manualIcaRow(alz), gedaiRow(EEG, nChan, nTrials), ...
        automatedCleaningRows(alz, blankProvenanceRow('', '', NaN, NaN))];

    % Rectification is read from the AVERAGE when there is one: Rectify may
    % have run after averaging, and the record travels down the chain, so the
    % average carries it whichever side of Average the step ran on.
    if nargin < 4
        averaged = [];
    end
    rect = rectifyRow(averaged, blankProvenanceRow('', '', NaN, NaN));
    if isempty(rect)
        rect = rectifyRow(EEG, blankProvenanceRow('', '', NaN, NaN));
    end
    if ~isempty(rect)
        rows(end + 1) = rect;
    end
end

function rows = detectorRows(alz)
%DETECTORROWS  Which detector of ArtefactDetect cost which trials: a row per
%   detector and one for all of them together.
%
%   With a single detector its own count is the total and every trial was caught
%   by it alone, so there is one row and no count of unique trials: attribution
%   only where there is something to attribute.
    rows = emptyProvenanceRows();
    % Every field read below: a half-shaped record (an older release's, or a
    % hand-built one) costs this section, not the whole report.
    d = recordWith(alz, 'artefactDetectors', {'methods', 'epochs', 'onlyThis', ...
        'channelEpochs', 'nTrials', 'totalEpochs', 'scope', 'channelsTested'});
    if isempty(d)
        return;
    end
    several = numel(d.methods) > 1;
    for m = 1:numel(d.methods)
        row = blankProvenanceRow('ArtefactDetect', char(string(d.methods{m})), d.epochs(m), d.nTrials);
        if several
            row.n_unique = d.onlyThis(m);
        end
        row.channel_epochs = d.channelEpochs(m);
        rows(end + 1) = row; %#ok<AGROW>
    end
    if several
        rows(end + 1) = blankProvenanceRow('ArtefactDetect', 'any detector', d.totalEpochs, d.nTrials);
    end
    for r = 1:numel(rows)
        rows(r).scope           = char(string(d.scope));
        rows(r).channels_tested = d.channelsTested;
    end
end

function row = eyeIcaRow(alz)
%EYEICAROW  What automatic eye correction by ICA removed.
    row = emptyProvenanceRows();
    e = recordWith(alz, 'eyeICA', {'nRemoved', 'nComponents'});
    if ~isempty(e)
        row = blankProvenanceRow('AutoICA', 'automatically', e.nRemoved, e.nComponents);
        row.threshold  = fieldNumOrNaN(e, 'threshold');
        row.components = numberList(fieldOrEmpty(e, 'removed'));
        row.detail     = autoIcaDetail(e);
        row.method     = icaMethod(e);
    end
end

function row = manualIcaRow(alz)
%MANUALICAROW  The components removed by hand.
    row = emptyProvenanceRows();
    r = recordWith(alz, 'manualICA', {'nRemoved', 'nComponents'});
    if ~isempty(r)
        row = blankProvenanceRow('ICA', 'by hand', r.nRemoved, r.nComponents);
        row.components = numberList(fieldOrEmpty(r, 'removed'));
    end
end

function row = gedaiRow(EEG, nChan, nTrials)
%GEDAIROW  What GEDAI denoised, with its quality scores in columns of their
%   own. The samples it rejected are a column too, not a row: it corrects in
%   place, so there usually are none.
    row = emptyProvenanceRows();
    if ~isfield(EEG, 'etc')
        return;
    end
    g = recordWith(EEG.etc, 'GEDAI', {});
    if isempty(g)
        return;
    end
    row = blankProvenanceRow('AutoGEDAI', 'channels denoised', numel(fieldOrEmpty(g, 'channelIndices')), nChan);
    row.n_samples_rejected = max([0, double(fieldOrEmpty(g, 'nSamplesRejected'))]);
    row.n_samples          = nTrials * size(EEG.data, 2);
    row.sensai             = fieldNumOrNaN(g, 'SENSAI_score');
    row.enova_epoch_max    = vecMax(fieldOrEmpty(g, 'ENOVA_per_epoch'));
    row.enova_epoch_median = vecMedian(fieldOrEmpty(g, 'ENOVA_per_epoch'));
    row.enova_channel_max  = vecMax(fieldOrEmpty(g, 'ENOVA_per_channel'));
    row.n_excluded         = numel(fieldOrEmpty(g, 'excludedChannels'));
end

function record = recordWith(owner, name, needed)
%RECORDWITH  The struct OWNER.(NAME), or [] when it is not there, is no struct
%   or lacks one of the fields NEEDED.
    record = [];
    if isstruct(owner) && isfield(owner, name) && isstruct(owner.(name)) ...
            && (isempty(needed) || all(isfield(owner.(name), needed)))
        record = owner.(name);
    end
end

function row = rectifyRow(EEG, template)
%RECTIFYROW  What Rectify did, from its record on EEG (etc.alz.rectified,
%   rectifyMode, rectifiedBeforeAveraging), or [] when there is none.
%
%   A rectified channel is no longer a signed voltage, and nothing in the
%   numbers says so: which channels, which mode and which side of averaging
%   are exactly the facts a reader of the results needs and cannot recover.
%   The order has names for the squared mode (total power from squared
%   single trials, evoked power from a squared average), so it is spelled
%   out there, with the change of unit.
    row = [];
    if isempty(EEG) || ~isstruct(EEG)
        return;
    end
    alz = alzStruct(EEG);
    if ~isfield(alz, 'rectified') || ~islogical(alz.rectified) || ~any(alz.rectified(:))
        return;
    end
    mask = reshape(alz.rectified, 1, []);
    labels = TransTools.ChannelLabels(EEG, numel(mask));

    modes = struct('full', 'full wave (|x|)', 'half', 'half wave (negatives to zero)', ...
        'squared', 'squared (x^2)');
    mode = char(string(fieldOrEmpty(alz, 'rectifyMode')));
    if isfield(modes, mode)
        item = modes.(mode);
    else
        item = 'rectified';
    end

    row = template;
    row.step    = 'Rectify';
    row.item    = item;
    row.n       = nnz(mask);
    row.n_total = numel(mask);
    row.pct     = pct(row.n, row.n_total);
    before = fieldOrEmpty(alz, 'rectifiedBeforeAveraging');
    if isempty(before)
        row.scope = '';
    elseif logical(before)
        row.scope = 'single trials, before averaging';
    else
        row.scope = 'the average';
    end
    row.detail = strjoin(labels(mask), ', ');
    if strcmp(mode, 'squared')
        if isempty(before)
            power = '';
        elseif logical(before)
            power = ', total power';
        else
            power = ', evoked power';
        end
        row.detail = sprintf('%s; unit uV^2%s', row.detail, power);
    end
end

function rows = automatedCleaningRows(alz, template)
%AUTOMATEDCLEANINGROWS  What PREP, ASR and AutoReject did, one row each,
%   from the records they leave in etc.alz (prep, asr, autoreject).
%
%   Each is a method a methods section names in one word, which is exactly
%   why its cost has to be stated: "we used ASR" says nothing about how much
%   of a subject's recording it rewrote. So each row carries what it changed
%   against what it looked at, in the columns the other steps use:
%     PREP        channels interpolated of the scalp channels (n, n_total),
%                 which ones (components), the rest in detail;
%     ASR         the same for its channels, and the samples it repaired
%                 (channel_epochs is not it; see below) and rejected;
%     AutoReject  epochs rejected of those examined, channel-epochs
%                 interpolated (channel_epochs), channels tested, and the
%                 median learnt threshold in uV (threshold).
%   ASR's repaired-sample count has no column of its own, so it is the
%   second of its two rows, item 'samples repaired', with the rejected
%   count in n_samples_rejected and the burst criterion in threshold.
%
%   A record of the wrong shape is skipped, as everywhere in this function.
    rows = emptyProvenanceRows();

    if isfield(alz, 'prep') && isstruct(alz.prep)
        p = alz.prep;
        interpolated = labelList(fieldOrEmpty(p, 'interpolated'));
        reference = labelList(fieldOrEmpty(p, 'referenceChannels'));
        row = template;
        row = fillCounts(row, 'PREP', 'channels interpolated', numel(interpolated), numel(reference));
        row.components = strjoin(interpolated, ', ');
        noisy = labelList(fieldOrEmpty(p, 'stillNoisy'));
        if isempty(noisy)
            noisyText = 'none still noisy';
        else
            noisyText = ['still noisy: ' strjoin(noisy, ', ')];
        end
        mains = fieldOrEmpty(p, 'lineFrequencies');
        if isempty(mains)
            lineText = 'no line noise removed';
        else
            lineText = ['line noise removed at ' numberList(mains) ' Hz'];
        end
        row.detail = sprintf('%s; %s; %s', noisyText, lineText, char(string(fieldOrEmpty(p, 'version'))));
        rows(end + 1) = row;
    end

    if isfield(alz, 'asr') && isstruct(alz.asr) ...
            && all(isfield(alz.asr, {'channels', 'interpolated', 'samplesRepaired', 'nSamples'}))
        a = alz.asr;
        interpolated = labelList(a.interpolated);
        row = fillCounts(template, 'ASR', 'channels interpolated', numel(interpolated), ...
            numel(labelList(a.channels)));
        row.components = strjoin(interpolated, ', ');
        rows(end + 1) = row;

        row = fillCounts(template, 'ASR', 'samples repaired', double(a.samplesRepaired), double(a.nSamples));
        row.n_samples_rejected = double(fieldNumOrNaN(a, 'samplesRejected'));
        row.n_samples          = double(a.nSamples);
        row.threshold          = fieldNumOrNaN(a, 'burstCriterion');
        row.detail             = char(string(fieldOrEmpty(a, 'version')));
        rows(end + 1) = row;
    end

    if isfield(alz, 'autoreject') && isstruct(alz.autoreject) ...
            && all(isfield(alz.autoreject, {'rejected', 'examined', 'thresholds', 'consensus', 'nInterpolate'}))
        r = alz.autoreject;
        nChan = numel(r.thresholds);
        row = fillCounts(template, 'AutoReject', 'epochs rejected', nnz(r.rejected), nnz(r.examined));
        row.channel_epochs  = fieldNumOrNaN(r, 'nInterpolated');
        row.channels_tested = nChan;
        row.threshold       = median(double(r.thresholds));
        row.detail = sprintf(['an epoch is rejected with %d or more of %d channels bad ' ...
            '(consensus %.1f); up to %d interpolated; thresholds %.0f to %.0f uV'], ...
            ceil(r.consensus * nChan), nChan, r.consensus, r.nInterpolate, ...
            min(double(r.thresholds)), max(double(r.thresholds)));
        rows(end + 1) = row;
    end
end

function row = fillCounts(row, step, item, n, nTotal)
%FILLCOUNTS  STEP/ITEM/N/N_TOTAL/PCT on a copy of a blank row.
    row.step    = step;
    row.item    = item;
    row.n       = n;
    row.n_total = nTotal;
    row.pct     = pct(n, nTotal);
end

function labels = labelList(value)
%LABELLIST  A stored list of channel labels as a row cellstr, whatever
%   shape it came back in (a JSON round trip turns a one-element list into a
%   bare string, and an empty one into []).
    if isempty(value)
        labels = {};
    elseif ischar(value) || isstring(value)
        labels = cellstr(value);
    else
        labels = reshape(cellstr(string(value)), 1, []);
    end
    labels = reshape(labels, 1, []);
end

% ----------------------------------------------------------------------- %
function rows = emptyProvenanceRows()
%EMPTYPROVENANCEROWS  The 0x0 struct array with every provenance column, so
%   the field order is declared in exactly one place and a row built by
%   blankProvenanceRow can always be appended to it.
    rows = blankProvenanceRow('', '', NaN, NaN);
    rows(:) = [];
end

function row = blankProvenanceRow(step, item, n, nTotal)
%BLANKPROVENANCEROW  One row with STEP/ITEM/N/N_TOTAL/PCT filled and every
%   step-specific column blank, for the caller to set the few that apply to
%   it. Blank is NaN for a number and '' for text: both export as an empty
%   CSV field, which readr reads back as NA rather than coercing the column
%   to character.
    row = struct( ...
        'step', step, 'item', item, ...
        'n', n, 'n_total', nTotal, 'pct', pct(n, nTotal), ...
        'n_unique', NaN, ...
        'channel_epochs', NaN, 'channels_tested', NaN, 'scope', '', ...
        'threshold', NaN, 'components', '', ...
        'n_samples_rejected', NaN, 'n_samples', NaN, 'sensai', NaN, ...
        'enova_epoch_max', NaN, 'enova_epoch_median', NaN, ...
        'enova_channel_max', NaN, 'n_excluded', NaN, ...
        'pct_within_one', NaN, 'mean_offset_ms', NaN, ...
        'method', '', 'detail', '');
end

function v = fieldNumOrNaN(s, name)
%FIELDNUMORNAN  A scalar numeric field, or NaN when absent or empty.
    v = NaN;
    if isfield(s, name) && ~isempty(s.(name))
        v = double(s.(name)(1));
    end
end

function v = vecMax(x)
    v = NaN;
    if ~isempty(x)
        v = max(double(x(:)), [], 'omitnan');
    end
end

function v = vecMedian(x)
    v = NaN;
    if ~isempty(x)
        v = median(double(x(:)), 'omitnan');
    end
end

function s = alzStruct(EEG)
%ALZSTRUCT  EEG.etc.alz, or an empty struct when there is none.
    s = struct();
    if ~isfield(EEG, 'etc') || ~isstruct(EEG.etc) || isempty(EEG.etc)
        return;
    end
    if ~isfield(EEG.etc, 'alz') || ~isstruct(EEG.etc.alz) || isempty(EEG.etc.alz)
        return;
    end
    s = EEG.etc.alz;
end

function m = icaMethod(e)
%ICAMETHOD  The ICA algorithm AutoICA decomposed with ('fastica' or
%   'runica'), from the decomposition it keeps in its record, or '' for a
%   record from before it kept one. The report cites the algorithm by it.
    m = '';
    if isfield(e, 'decomposition') && isstruct(e.decomposition) ...
            && isfield(e.decomposition, 'icatype')
        m = char(string(e.decomposition.icatype));
    end
end

function d = autoIcaDetail(e)
%AUTOICADETAIL  How ICLabel judged each removed component, in the same order
%   as the .components list beside it: its class and that class's probability
%   (only the eye probability for a result from before other classes could be
%   removed).
%
%   ONLY the probabilities: the threshold and the component indices have
%   columns of their own, and a cell restating its neighbours makes the table
%   hard to read.
    d = '';
    if isfield(e, 'removedClass') && isfield(e, 'classProbabilities') && ~isempty(e.classProbabilities)
        % Since AutoICA removes other classes than Eye: each one's class too.
        cls = cellstr(e.removedClass);
        d = strjoin(cellfun(@(c, p) sprintf('%s %.2f', lower(c), p), cls(:)', ...
            num2cell(double(e.classProbabilities(:)')), 'UniformOutput', false), ', ');
    elseif isfield(e, 'eyeProbabilities') && ~isempty(e.eyeProbabilities)
        d = strjoin(compose('%.2f', double(e.eyeProbabilities(:)')), ', ');
    end
end

function s = numberList(v)
%NUMBERLIST  A short "1, 4, 9" list, elided past a handful so one pathological
%   decomposition cannot push a CSV cell to hundreds of characters.
    v = double(v(:)');
    if isempty(v)
        s = 'none'; return;
    end
    if numel(v) > 8
        s = sprintf('%s and %d more', strjoin(compose('%g', v(1:8)), ', '), numel(v) - 8);
    else
        s = strjoin(compose('%g', v), ', ');
    end
end

function mask = interpolatedMask(EEG, nChan, nTrials)
%INTERPOLATEDMASK  The nChan x nTrials logical written by whichever
%   transformation reconstructed data, or all-false when there is none.
%
%   Read defensively and deliberately NOT through TransTools: EEG.etc is
%   EEGLAB's free-form field and may be absent, empty or not a struct, and
%   this file is IO code that must stay usable without the Transformations
%   package on the path. The field name is the contract with
%   TransTools.InterpolateFlaggedCells; if it changes, it changes in both.
%
%   A mask of the wrong shape is discarded rather than misapplied: it was
%   written for a differently shaped dataset (a resample, a channel edit)
%   and there is no honest way to map it onto this one.
    mask = false(nChan, nTrials);
    if ~isfield(EEG, 'etc') || ~isstruct(EEG.etc) || isempty(EEG.etc)
        return;
    end
    if ~isfield(EEG.etc, 'alz') || ~isstruct(EEG.etc.alz) || isempty(EEG.etc.alz)
        return;
    end
    if ~isfield(EEG.etc.alz, 'interpolated')
        return;
    end
    stored = EEG.etc.alz.interpolated;
    if islogical(stored) && isequal(size(stored), [nChan, nTrials])
        mask = stored;
    end
end

function z = zScore(x)
    z = nan(size(x));
    mu = mean(x, 'omitnan');
    sd = std(x, 0, 'omitnan');
    if isnan(sd) || sd == 0
        z(~isnan(x)) = 0;
        return;
    end
    z = (x - mu) / sd;
end

function p = maxTruncation(truncatedSamples, trialTruncated, nSamples)
%MAXTRUNCATION  How much of an epoch was missing in the worst truncated
%   trial, as a percentage. One number is enough to tell a rounding-error
%   truncation (a sample or two off the end, harmless) from a trial that
%   lost half its window and should probably not be in the average at all.
    if ~any(trialTruncated) || nSamples == 0
        p = 0;
        return;
    end
    p = 100 * max(truncatedSamples(trialTruncated)) / nSamples;
end

function p = pct(numerator, denominator)
    if denominator == 0
        p = NaN;
    else
        p = 100 * numerator / denominator;
    end
end
