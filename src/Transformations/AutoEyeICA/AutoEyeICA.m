function [EEG, opts] = AutoEyeICA(input, varargin)
%% AutoEyeICA  ICA-decompose, classify with ICLabel, and prune artefact components.
%
%   Runs ICA decomposition (pop_runica), classifies the resulting components
%   with ICLabel, and removes every component whose probability for a class
%   exceeds that class's threshold (pop_subcomp) -- fully automatically, with
%   no manual component picking. By default only the Eye class is removed;
%   Muscle, Heart, Line Noise, Channel Noise and Other each have a threshold
%   of their own, 1 (none removed) unless set. Brain is never removed.
%   Replaces the old two-step Decompose ICA + RemoveComp pipeline.
%
%   EOG CHANNELS. By default only scalp channels are decomposed, and EOG
%   channels (typed by label: LO1, IO1, VEOG, ...) are put back unchanged.
%   With IncludeEOG they are decomposed with the scalp channels, as is common
%   for ocular correction: they record the eyes most directly, which helps
%   ICA separate blinks and saccades, and ICLabel recognise them. An EOG
%   channel the 10-5 template has no position for gets one from EEGLAB's
%   standard-10-5-cap385.elp (LO1, LO2, IO1, IO2, ...). It is then cleaned
%   with the rest.
%
%   RANK. The data's rank is worked out from the eigenvalues of the channels'
%   covariance (those above 1e-5 of the largest), and the decomposition
%   given that many components: average-referenced data, for one, has one
%   dimension fewer than it has channels, and an ICA asked for more
%   components than the data has dimensions returns meaningless ones. It is
%   recorded with the result (etc.alz.eyeICA.rank).
%
%   ICA decomposition and ICLabel classification both need a real X/Y/Z
%   scalp position for every included channel (dipfit's standard 10-5
%   template, see Template1005File). A channel the template does not
%   recognise -- most commonly an EOG or ECG channel, which has no scalp
%   position at all -- is excluded from decomposition entirely and spliced
%   back into its original slot, unmodified, once pruning is done: the same
%   pattern AutoGEDAI uses for its own leadfield-based channel eligibility.
%   Throws if *no* channel has a usable position.
%
%   Inputs:
%       input - EEG dataset to decompose and clean.
%       opts  - Struct with EyeThreshold (0-1) and, optionally,
%               MuscleThreshold, HeartThreshold, LineNoiseThreshold,
%               ChannelNoiseThreshold, OtherThreshold (absent = 1, none
%               removed) and IncludeEOG (absent = false). Settings saved
%               before these existed therefore run as they always did. If
%               not provided, a settings dialog prompts for them once.
%
%   Outputs:
%       EEG   - Dataset with eye components subtracted. ICA weights and the
%               ICLabel classifications (EEG.etc.ic_classification) are kept,
%               scoped to the positioned channels that were actually
%               decomposed (see EEG.icachansind).
%       opts  - The settings used.

[opts, interactive] = TransTools.InitGuard(nargin, 'Alakazam:AutoEyeICA', varargin{:});

if interactive
    stored = TransformSettings.get('AutoEyeICA');
    if isempty(stored) || ~isstruct(stored)
        stored = struct('EyeThreshold', 0.8);
    end
    s = icaSettings(stored);
    prob = @(v) DialogFields.Number(v, 'Limits', [0 1]);
    opts = TransformOptionsDialog( ...
        'Description', ['ICA, then ICLabel: a component whose probability for a class is above ' ...
            'that class''s threshold is removed. 1 removes none of a class.'], ...
        'title', 'AutoICA options', ...
        'separator', 'Remove components above:', ...
        {'Eye'; 'EyeThreshold'}, prob(s.EyeThreshold), ...
        {'Muscle'; 'MuscleThreshold'}, prob(s.MuscleThreshold), ...
        {'Heart'; 'HeartThreshold'}, prob(s.HeartThreshold), ...
        {'Line noise'; 'LineNoiseThreshold'}, prob(s.LineNoiseThreshold), ...
        {'Channel noise'; 'ChannelNoiseThreshold'}, prob(s.ChannelNoiseThreshold), ...
        {'Other'; 'OtherThreshold'}, prob(s.OtherThreshold), ...
        'separator', 'Channels:', ...
        {'Include EOG channels'; 'IncludeEOG'}, logical(s.IncludeEOG));
    if isempty(opts)
        % Cancelled: nothing to persist (leave the remembered settings
        % untouched) and nothing to run -- Alakazam.onTransformation
        % treats an empty EEG as "cancelled", not an error.
        EEG = [];
        opts = [];   % the contract is two outputs; both must be assigned
        % (named for THIS function's own second output: assigning a
        % variable called "options" here left opts holding the Init
        % sentinel, which is what the caller then tried to store)
        return;
    end
    TransformSettings.set('AutoEyeICA', opts);
end

settings = icaSettings(opts);
EEG = input;
[~, name, ~] = fileparts(TransTools.FieldOr(EEG, 'File', ''));
EEG.id = name;

%% ICA and ICLabel need a real X/Y/Z scalp position for every included
%  channel, from dipfit's standard 10-5 (343-electrode) template. A
%  channel the template does not recognise (e.g. EOG, ECG) is excluded
%  from decomposition entirely and spliced back into its original slot,
%  unmodified, once pruning is done -- see AutoGEDAI for the same pattern.
EEG = TransTools.FillChanlocs(EEG, 'Alakazam:AutoEyeICA', ...
    TransTools.Template1005File('Alakazam:AutoEyeICA'));
% Eligible = has a scalp position AND is not a peripheral (EOG/ECG/...). EOG
% electrodes often carry real coordinates beside the eyes, so they pass hasPos
% and, if decomposed, dominate the ICA and plot outside the head; exclude them
% by type (guessed from the label, so pre-positioned untyped data works too).
EEG.chanlocs = guessChannelTypes(EEG.chanlocs);
isEog = strcmpi({EEG.chanlocs.type}, 'EOG');
if settings.IncludeEOG && any(isEog)
    % The EOG positions are in EEGLAB's cap385 template, not in the 10-5 one.
    EEG = TransTools.FillChanlocs(EEG, 'Alakazam:AutoEyeICA', cap385File());
    EEG.chanlocs = guessChannelTypes(EEG.chanlocs);
end
hasPos   = arrayfun(@(c) ~isempty(c.X) && ~isnan(c.X), EEG.chanlocs);
eligible = hasPos & (eegChannelMask(EEG.chanlocs) | (settings.IncludeEOG & isEog));
eegIdx   = find(eligible);
otherIdx = find(~eligible);

if isempty(eegIdx)
    throw(MException('Alakazam:AutoEyeICA', ...
        ['I''m afraid none of this dataset''s channels are scalp EEG with a standard 10-5 ' ...
         'position, so there is nothing for ICA to decompose. Please rename ' ...
         'channels to match 10-5 nomenclature, or set their locations ' ...
         'manually (Edit > Channel locations) first.']));
end
if ~isempty(otherIdx)
    fprintf('AutoEyeICA: excluding %d non-scalp channel(s) (peripheral or unpositioned; not decomposed): %s\n', ...
        numel(otherIdx), strjoin({EEG.chanlocs(otherIdx).labels}, ', '));
end

%% Decompose just the positioned channels.
%  Use FastICA when it is installed, as it normally is (EEGLabEnvironment
%  installs it at startup), and extended Infomax (runica) when its download
%  failed. Either way pop_runica is given its algorithm, as RemoveComponents
%  does: called with no options it opens EEGLAB's own ICA dialog in the
%  middle of the step, and blocks a batch run.
%
%  A decomposition already computed for exactly this data is reused (see
%  TransTools.IcaCache), so changing the threshold below re-prunes rather
%  than re-decomposing, and a recalculation gives the components of the run
%  before it: nothing seeds ICA, so a fresh run would not. The decomposition
%  and ICLabel's classification do not depend on the threshold, which is why
%  they can be kept apart from it. Redecompose = true forces a fresh one.
eegOnly = pop_select(EEG, 'channel', eegIdx);
if ~isempty(which('fastica'))
    icaType = 'fastica';
else
    icaType = 'runica';
end
nDims = dataRank(eegOnly.data);
nChan = numel(eegIdx);
if nDims < nChan
    fprintf('AutoEyeICA: the data have rank %d with %d channels, so %d components are sought.\n', ...
        nDims, nChan, nDims);
    keyType = sprintf('%s-rank%d', icaType, nDims);
else
    keyType = icaType;   % as before ranks were recorded, so earlier decompositions are reused
end
key = DataKey(eegOnly.data, {EEG.chanlocs(eegIdx).labels}, keyType);
decomposition = [];
if ~logical(TransTools.FieldOr(opts, 'Redecompose', false))
    decomposition = TransTools.IcaCache('get', key);
end

if isempty(decomposition)
    if strcmp(icaType, 'fastica')
        % See TransTools.WithRestoredRng: runica leaves the session's random
        % number generator in legacy mode, where rng() is an error.
        dims = {};
        if nDims < nChan
            dims = {'lastEig', nDims};
        end
        eegOnly = TransTools.WithRestoredRng(@() pop_runica(eegOnly, 'icatype', 'fastica', dims{:}));
    else
        fprintf(['AutoEyeICA: FastICA is not installed, so extended Infomax (runica) ' ...
            'decomposes instead. Alakazam installs FastICA when it starts with a network ' ...
            'connection.\n']);
        dims = {};
        if nDims < nChan
            dims = {'pca', nDims};
        end
        eegOnly = TransTools.WithRestoredRng(@() ...
            pop_runica(eegOnly, 'icatype', 'runica', 'extended', 1, dims{:}));
    end

    %% Classify, with ICLabel's recommended network (TransTools.IclabelNetwork)
    eegOnly = iclabel(eegOnly, TransTools.IclabelNetwork());

    decomposition = struct('key', key, 'icatype', icaType, ...
        'icaweights', eegOnly.icaweights, 'icasphere', eegOnly.icasphere, ...
        'icawinv', eegOnly.icawinv, 'icachansind', eegOnly.icachansind, ...
        'etc', pickIcaEtc(eegOnly.etc));
    TransTools.IcaCache('put', key, decomposition);
else
    fprintf('AutoEyeICA: reusing the decomposition already computed for this data.\n');
    eegOnly = restoreDecomposition(eegOnly, decomposition);
    if ~TransTools.ClassifiedBy(eegOnly.etc, TransTools.IclabelNetwork())
        % Classified by another ICLabel network: a node made when Alakazam
        % still called 'beta'. The decomposition is kept, since ICA is not
        % seeded and a new one would give other components; only the
        % classification is made again, as a fresh run would make it.
        fprintf('AutoEyeICA: classifying the reused decomposition with ICLabel''s %s network.\n', ...
            TransTools.IclabelNetwork());
        eegOnly = iclabel(eeg_checkset(eegOnly), TransTools.IclabelNetwork());
        decomposition.etc = pickIcaEtc(eegOnly.etc);
        TransTools.IcaCache('put', key, decomposition);
    end
end

%% Prune every component ICLabel puts in a class above that class's threshold
classes = eegOnly.etc.ic_classification.ICLabel.classes;
probs   = eegOnly.etc.ic_classification.ICLabel.classifications;
eyeCol  = find(strcmpi(classes, 'Eye'), 1);
if isempty(eyeCol)
    throw(MException('Alakazam:AutoEyeICA', ...
        'I''m sorry, ICLabel did not return an ''Eye'' category, so there is nothing I can prune.'));
end
removedClass = strings(size(probs, 1), 1);
classProb = nan(size(probs, 1), 1);
for c = 1:numel(settings.Classes)
    col = find(strcmpi(classes, settings.Classes{c}), 1);
    threshold = settings.Thresholds(c);
    if isempty(col) || threshold >= 1
        continue;
    end
    hit = probs(:, col) > threshold & removedClass == "";
    removedClass(hit) = settings.Classes{c};
    classProb(hit) = probs(hit, col);
end
eyeComps = find(removedClass ~= "");     % every component removed, whatever its class
parts = {};
for c = 1:numel(settings.Classes)
    n = nnz(removedClass == settings.Classes{c});
    if n > 0 || (strcmp(settings.Classes{c}, 'Eye') && settings.Thresholds(c) < 1)
        parts{end + 1} = sprintf('%d %s (above %.2f)', n, lower(settings.Classes{c}), settings.Thresholds(c)); %#ok<AGROW>
    end
end
fprintf('AutoEyeICA: pruned %d of %d component(s): %s.\n', numel(eyeComps), size(probs, 1), ...
    strjoin(parts, ', '));

% WHICH COMPONENTS WENT, recorded before they go. The node's own options
% carry only the thresholds, and etc.ic_classification is rewritten by
% pop_subcomp below to describe the components that SURVIVE -- so once this
% has run there is no way to recover which ones were removed, or how
% confident ICLabel was about them. The data-quality report reads this field
% to say what the correction actually did, the same way it reads
% etc.alz.artefactDetectors to say what rejection did.
%
% The whole decomposition (weights, sphere, ICLabel's classification: a few
% kilobytes) is kept here too, before pruning, because the node holds only
% the pruned one. It is what lets a recalculation in a later session change
% the thresholds without decomposing again (see TransTools.IcaCache).
eyeRecord = struct( ...
    'threshold',          settings.EyeThreshold, ...
    'removed',            eyeComps(:)', ...
    'nRemoved',           numel(eyeComps), ...
    'nComponents',        size(probs, 1), ...
    'eyeProbabilities',   probs(eyeComps, eyeCol)', ...
    'removedClass',       {cellstr(removedClass(eyeComps))'}, ...
    'classProbabilities', classProb(eyeComps)', ...
    'thresholds',         thresholdStruct(settings), ...
    'includedEOG',        settings.IncludeEOG, ...
    'rank',               nDims, ...
    'channels',           {{EEG.chanlocs(eegIdx).labels}}, ...
    'decomposition',      decomposition);

if ~isempty(eyeComps)
    eegOnly = pop_subcomp(eegOnly, eyeComps, 0);
end

%% Re-insert the excluded (unpositioned) channels at their original slots,
%  unmodified -- they were excluded from decomposition entirely, so
%  pruning never touched their data and no realignment is needed (ICA
%  does not change the sample/trial count). icachansind is remapped from
%  eegOnly's own local 1..N indices back to indices into the full channel
%  list, so it still correctly identifies which channels the kept ICA
%  weights/classifications belong to.
merged = EEG;
merged.data(eegIdx, :, :) = eegOnly.data;
merged.icaweights  = eegOnly.icaweights;
merged.icasphere   = eegOnly.icasphere;
merged.icawinv     = eegOnly.icawinv;
merged.icaact      = eegOnly.icaact;
merged.icachansind = eegIdx(eegOnly.icachansind);
merged.etc.ic_classification = eegOnly.etc.ic_classification;
merged.etc.alz.eyeICA = eyeRecord;
EEG = merged;
EEG.id = name;

% ======================================================================= %
function etc = pickIcaEtc(fullEtc)
%PICKICAETC  The parts of EEG.etc that the decomposition and its
%   classification wrote, and nothing of what was already there.
    etc = struct();
    for name = {'ic_classification', 'icaweights_beforerms', 'icasphere_beforerms'}
        if isfield(fullEtc, name{1})
            etc.(name{1}) = fullEtc.(name{1});
        end
    end

function eegOnly = restoreDecomposition(eegOnly, decomposition)
%RESTOREDECOMPOSITION  Put a stored decomposition and its classification back
%   on EEGONLY, as pop_runica and iclabel would have left them, so pop_subcomp
%   can prune it. The activations are not restored: they are weights x sphere x
%   data, and pop_subcomp computes what it needs from those.
    eegOnly.icaweights  = decomposition.icaweights;
    eegOnly.icasphere   = decomposition.icasphere;
    eegOnly.icawinv     = decomposition.icawinv;
    eegOnly.icachansind = decomposition.icachansind;
    eegOnly.icaact      = [];
    for name = fieldnames(decomposition.etc)'
        eegOnly.etc.(name{1}) = decomposition.etc.(name{1});
    end

function s = icaSettings(opts)
%ICASETTINGS  The thresholds and the EOG choice, from options that may predate
%   them: a class without a threshold is not removed (1), and EOG channels are
%   left out, so settings saved before these existed run as they always did.
    s.Classes = {'Eye', 'Muscle', 'Heart', 'Line Noise', 'Channel Noise', 'Other'};
    fields = {'EyeThreshold', 'MuscleThreshold', 'HeartThreshold', 'LineNoiseThreshold', ...
        'ChannelNoiseThreshold', 'OtherThreshold'};
    defaults = [0.8 1 1 1 1 1];
    s.Thresholds = defaults;
    for k = 1:numel(fields)
        v = TransTools.FieldOr(opts, fields{k}, defaults(k));
        if isempty(v) || ~isnumeric(v) || ~isscalar(v) || ~isfinite(v)
            v = defaults(k);
        end
        s.Thresholds(k) = double(v);
        s.(fields{k}) = double(v);
    end
    s.IncludeEOG = logical(TransTools.FieldOr(opts, 'IncludeEOG', false));

function t = thresholdStruct(settings)
%THRESHOLDSTRUCT  The thresholds as a struct of class -> threshold, the
%   classes that were removed only.
    t = struct();
    for k = 1:numel(settings.Classes)
        if settings.Thresholds(k) < 1
            t.(matlab.lang.makeValidName(settings.Classes{k})) = settings.Thresholds(k);
        end
    end

function r = dataRank(data)
%DATARANK  The number of dimensions the channels span: the eigenvalues of
%   their covariance above 1e-5 of the largest. A referenced-away dimension
%   is not exactly zero in recorded data: on average-referenced recordings
%   (22 channels, OpenViBE) it was 2e-7 to 5e-7 of the largest after a 1-Hz
%   high-pass, which removes the slow drift that dominates the largest, while
%   the smallest real dimension was 3e-4 to 1e-3. 1e-5 lies between the two,
%   a factor of 20 or more from each. At most 200,000 samples, evenly spread,
%   are used.
    x = double(reshape(data, size(data, 1), []));
    x = x(:, all(isfinite(x), 1));
    step = max(1, floor(size(x, 2) / 200000));
    x = x(:, 1:step:end);
    x = x - mean(x, 2);
    ev = eig((x * x') / max(1, size(x, 2) - 1));
    r = sum(ev > max(ev) * 1e-5);

function file = cap385File()
%CAP385FILE  EEGLAB's standard-10-5-cap385.elp, which has the EOG positions
%   (LO1, LO2, IO1, IO2, ...) the 10-5 template does not.
    file = '';
    root = fileparts(which('eeglab'));
    if ~isempty(root)
        hit = dir(fullfile(root, 'plugins', '*', 'standard_BESA', 'standard-10-5-cap385.elp'));
        if isempty(hit)
            hit = dir(fullfile(root, '**', 'standard-10-5-cap385.elp'));
        end
        if ~isempty(hit)
            file = fullfile(hit(1).folder, hit(1).name);
        end
    end
    if isempty(file)
        throw(MException('Alakazam:AutoEyeICA', ['To include the EOG channels I need EEGLAB''s ' ...
            'standard-10-5-cap385.elp for their positions, which I could not find. Is EEGLAB ' ...
            'installed with its dipfit plugin?']));
    end

