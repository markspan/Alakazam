function labels = ChannelLabels(EEG, nChan)
%CHANNELLABELS  The names of the first NCHAN channels of EEG (default: all
%   rows of its data) as a 1 x NCHAN cell of char. A channel without a name is
%   called Ch1, Ch2, ... after its row.
    if nargin < 2
        nChan = size(EEG.data, 1);
    end
    labels = arrayfun(@(c) sprintf('Ch%d', c), 1:nChan, 'UniformOutput', false);
    if ~isfield(EEG, 'chanlocs') || ~isfield(EEG.chanlocs, 'labels')
        return;
    end
    for c = 1:min(nChan, numel(EEG.chanlocs))
        name = strtrim(char(string(EEG.chanlocs(c).labels)));
        if ~isempty(name)
            labels{c} = name;
        end
    end
end
