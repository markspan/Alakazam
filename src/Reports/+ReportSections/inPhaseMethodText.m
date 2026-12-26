function text = inPhaseMethodText(entries)
%INPHASEMETHODTEXT  One paragraph saying how the report's in-phase amplitudes
%   were computed, and where each channel's lag came from, or '' when no entry
%   has one.
%
%   The CSV carries the value, not the bins the lag was read from (its twelve
%   columns are a contract the report and the exporter both pin), and two
%   recordings whose lags came from different bins measured slightly different
%   things. The bins are read from each SpectralMeasure node's own settings
%   (EEG.params.inPhaseLagBins); a node with a reference channel but no
%   .inPhaseAmplitude was made before the measure existed and has none.
%   The taper is named too (EEG.params.method): over a long epoch a Hann
%   taper hardly counts the epoch's ends, and that can change a contrast.
%   So is how the lag was read (EEG.etc.alz.spectralMeasure.inPhaseLagFrom):
%   a node without that record read one lag from all the trials together,
%   which reads a weak response a little high, and the paragraph says so.
%
%   See also SPECTRALMEASURE, COHERENCEMETHODTEXT, GENERATEQUARTOREPORT.
    text = '';
    sources = {};
    tapers = {};
    sharedLag = {};
    for i = 1:numel(entries)
        EEG = entries(i).EEG;
        if ~isfield(EEG, 'spectralMeasures') || isempty(EEG.spectralMeasures)
            continue;
        end
        hasInPhase = false;
        for w = 1:numel(EEG.spectralMeasures)
            m = EEG.spectralMeasures{w};
            hasInPhase = hasInPhase || (isfield(m, 'inPhaseAmplitude') && isfield(m, 'refChannel') ...
                && ~isempty(strtrim(char(string(m.refChannel)))));
        end
        if ~hasInPhase
            continue;
        end
        params = TransTools.FieldOr(EEG, 'params', struct());
        if ~isstruct(params)
            params = struct();
        end
        source = lagSource(TransTools.FieldOr(params, 'inPhaseLagBins', ''));
        if ~any(strcmp(sources, source))
            sources{end + 1} = source; %#ok<AGROW>
        end
        taper = lower(strtrim(char(string(TransTools.FieldOr(params, 'method', 'Hann')))));
        if ~any(strcmp(tapers, taper))
            tapers{end + 1} = taper; %#ok<AGROW>
        end
        if ~lagFromOthers(EEG)
            sharedLag{end + 1} = char(string(entries(i).subject)); %#ok<AGROW>
        end
    end
    if isempty(sources)
        return;
    end

    text = ['**How the in-phase amplitude was computed.** Each trial''s Fourier coefficient at the ' ...
        'row''s frequency was turned by the reference channel''s phase in that trial, which takes out ' ...
        'where in its cycle the reference happened to be, and projected onto the channel''s own lag ' ...
        'behind the reference; the in-phase amplitude is the mean of that projection over a bin''s ' ...
        'trials, scaled as the amplitude is. A pool of channels is the mean of its members'' in-phase ' ...
        'amplitudes, each projected onto its own lag. Activity that does not follow the reference has ' ...
        'no preferred phase and averages to zero instead of adding to the value, so, unlike coherence, ' ...
        'phase locking or evoked power, it does not rise as a bin''s trials fall, and bins with ' ...
        'different numbers of trials can be compared on it. For that, the lag a trial was projected ' ...
        'onto was read from the other trials only, without that trial or any epoch overlapping it: ' ...
        'a lag that a trial''s own noise helped to set would turn that noise into a response. A ' ...
        'response too weak for its lag to be known reads low, never high. '];
    if ~isempty(sharedLag)
        text = [text 'This does not hold for ' strjoin(unique(sharedLag, 'stable'), ', ') ': the values were ' ...
            'made by an earlier version of Alakazam, which projected every trial onto the one lag ' ...
            'all of them gave, and read a weak response high, by more the fewer the trials. ' ...
            'Recalculate those Spectral Measure steps to compare them with the others. '];
    end
    if isscalar(sources)
        text = [text 'Each channel''s lag was read from ' sources{1} ', whichever bin was measured.'];
    else
        text = [text 'The recordings did not read the lag from the same trials, so compare their values ' ...
            'with care: ' strjoin(sources, '; ') '.'];
    end
    if isscalar(tapers)
        text = [text ' The coefficients were taken ' taperWords(tapers{1}, true) '.'];
    else
        text = [text ' The recordings did not use the same taper (' ...
            strjoin(cellfun(@(t) taperWords(t, false), tapers, 'UniformOutput', false), ', ') ...
            '), so compare their values with care.'];
    end
end

function tf = lagFromOthers(EEG)
%LAGFROMOTHERS  Whether a node read each trial's lag from the other trials.
    record = TransTools.FieldOr(EEG, 'etc', struct());
    for name = {'alz', 'spectralMeasure'}
        record = TransTools.FieldOr(record, name{1}, struct());
    end
    tf = ~isempty(TransTools.FieldOr(record, 'inPhaseLagFrom', ''));
end

function s = taperWords(method, sentence)
%TAPERWORDS  A taper in words: a phrase for one sentence, or a short name for a list.
    switch method
        case 'boxcar'
            s = 'without a taper (boxcar)';
            if sentence, s = [s ', every sample of the epoch counting the same']; end
        case 'multitaper'
            s = 'with the first Slepian (DPSS) taper';
        otherwise
            s = 'with a Hann taper';
            if sentence, s = [s ', which counts the middle of the epoch most and its ends hardly at all']; end
    end
end

function s = lagSource(value)
%LAGSOURCE  Where a node read its lag, in words.
    if iscell(value)
        labels = cellfun(@(v) strtrim(char(string(v))), value(:)', 'UniformOutput', false);
    else
        labels = strtrim(strsplit(char(string(value)), ','));
    end
    labels = labels(~cellfun(@isempty, labels));
    if isempty(labels)
        s = 'every trial of the recording';
    elseif isscalar(labels)
        s = sprintf('the trials of bin "%s"', labels{1});
    else
        s = sprintf('the trials of bins %s', strjoin(cellfun(@(l) ['"' l '"'], labels, ...
            'UniformOutput', false), ', '));
    end
end
