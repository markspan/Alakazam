function parts = uniqueChunkLabels(parts)
%UNIQUECHUNKLABELS  Make every '#| label:' in the document distinct.
%   PARTS = ReportDoc.uniqueChunkLabels(PARTS), for the report's sections as a
%   cell array of text, gives a repeated chunk label '-2', '-3' and so on,
%   which keeps the readable stem that makes these labels worth having.
%
%   ReportSections.labelPiece is lossy on purpose: it lowercases and collapses
%   every run of non-alphanumerics to a single hyphen, so two window labels can
%   become the same chunk label. 'N400 (a)' and 'N400 [a]' both give 'n400-a'.
%   knitr then refuses the document, and only at render time, because R's
%   parse() never looks at '#|' lines.
%
%   Done at assembly rather than in labelPiece, because uniqueness is a
%   property of the whole document and no section knows what the others chose.
%
%   See also REPORTSECTIONS.LABELPIECE, GENERATEQUARTOREPORT.
    seen = containers.Map('KeyType', 'char', 'ValueType', 'double');
    for i = 1:numel(parts)
        lines = strsplit(parts{i}, newline);
        changed = false;
        for k = 1:numel(lines)
            token = regexp(lines{k}, '^#\|\s*label:\s*(\S+)\s*$', 'tokens', 'once');
            if isempty(token)
                continue;
            end
            label = token{1};
            if isKey(seen, label)
                seen(label) = seen(label) + 1;
                lines{k} = sprintf('#| label: %s-%d', label, seen(label));
                changed = true;
            else
                seen(label) = 1;
            end
        end
        if changed
            parts{i} = strjoin(lines, newline);
        end
    end
end
