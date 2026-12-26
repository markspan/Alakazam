function note = leftOutNote(parts)
%LEFTOUTNOTE  What an export had to do without, for the message that closes
%   it. PARTS is a cellstr, each "what: why"; NOTE is '' without any.
%
%   A part that fails must not cost the rest of the export. But a part that is
%   missing without a word reads as if there had been nothing to show.
%
%   See also INFODIALOG, ALAKAZAM.ONEXPORTMEASUREMENTS,
%   ALAKAZAM.ONEXPORTSPECTRAL, ALAKAZAM.ONEXPORTDATAQUALITY.
    note = '';
    if ~isempty(parts)
        note = sprintf('\n\nI''m afraid this had to be left out:%s', sprintf('\n- %s', parts{:}));
    end
end
