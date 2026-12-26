function tf = IsBoundary(events)
%ISBOUNDARY  Which of EVENTS mark a break in the recording.
%
%   TF = TransTools.IsBoundary(EVENTS) is a logical row, one value per event
%   of an EEG.event (or EEG.urevent) structure. EEGLAB writes such an event
%   where data on its two sides were not recorded next to each other: a pause,
%   a new segment, a stretch cut out. It has two spellings of it, the text
%   'boundary' and the code -99, which is what a recording whose events are
%   all numbers has (option_boundary99).
%
%   See also DEFINEBINS, WELCH, TRANSTOOLS.ALIGNUREVENTS.
    if isempty(events) || ~isfield(events, 'type')
        tf = false(1, 0);
        return;
    end
    types = arrayfun(@(e) strtrim(char(string(e.type))), reshape(events, 1, []), 'UniformOutput', false);
    tf = strcmpi(types, 'boundary') | strcmp(types, '-99');
end
