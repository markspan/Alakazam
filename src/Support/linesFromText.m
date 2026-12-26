function lines = linesFromText(text)
%LINESFROMTEXT  A char block (possibly '') to a cellstr for a uitextarea's
%   Value (one entry per line; {''} for empty, never {} which a uitextarea
%   rejects).
    if isempty(char(string(text)))
        lines = {''};
    else
        lines = cellstr(splitlines(string(text)));
    end
end
