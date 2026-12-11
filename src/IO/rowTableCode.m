function lines = rowTableCode(target, rows, indent)
%ROWTABLECODE  Statements that set TARGET to the struct array ROWS, written
%   as what the rows have in common and then the rows that differ.
%
%   LINES = rowTableCode(TARGET, ROWS, INDENT) returns the statements as a
%   cellstr, each line starting at column INDENT (default 0), or {} when
%   writing ROWS this way would not be clearly shorter than writing every row
%   in full, as matlabLiteral does: fewer than three rows, rows that share
%   too little, or a matrix of rows rather than a list. TARGET is what the
%   statements assign to, such as 'opt_Filter.perChannelRows'.
%
%   WHY. A per-channel setting is stored as one row per channel, and most
%   channels are set alike: a per-channel Filter on 64 channels is 64 rows
%   of ten settings that differ in one or two. Written row by row, the one
%   channel that was set differently is lost among the 63 that were not.
%   Written as the settings every row shares, followed by the rows that
%   differ, the exception is what stands out, which is what a reader of the
%   script needs to see.
%
%   THE FORM, for a per-channel Filter where VEOG is low-passed at 15 Hz:
%
%       % One row each: what the rows share, then the rows that differ.
%       opt_Filter.perChannelRows = struct( ...
%           'label', {'Fp1', 'Fp2', 'F7', ..., 'VEOG'}, ...
%           'hpEnabled', true, ...
%           'hpFreq', 0.1, ...
%           'lpFreq', 0, ...
%           ...);
%       % VEOG
%       opt_Filter.perChannelRows(33).lpFreq = 15;
%
%   A field is written once, as what the rows share, when more than half
%   of them hold the same value; struct() then gives that value to every
%   element, since it repeats any value that is not a cell. Any other
%   field, such as the channel label, is listed with one value per row. A
%   row whose value differs from a shared one is set after, one statement
%   per value, under a comment naming the row by its label (or channel or
%   name; its number when it has none).
%
%   The statements evaluate to exactly ROWS: every value, the field order
%   and the shape (ExportAnalysisScriptTest evaluates them and compares).
%
%   See also MATLABLITERAL, EXPORTANALYSISSCRIPT.
    if nargin < 3
        indent = 0;
    end
    lines = {};
    if ~isstruct(rows) || numel(rows) < 3 || ~isvector(rows) || isempty(fieldnames(rows))
        return;
    end

    names = reshape(fieldnames(rows), 1, []);
    n = numel(rows);
    shared = false(1, numel(names));
    common = cell(1, numel(names));    % the shared value, per shared field
    differing = cell(1, numel(names)); % the rows that differ from it
    for f = 1:numel(names)
        [value, isCommon] = commonValue({rows.(names{f})});
        if nnz(isCommon) > n / 2
            shared(f) = true;
            common{f} = value;
            differing{f} = find(~isCommon);
        end
    end
    exceptions = sum(cellfun(@numel, differing(shared)));
    written = n * nnz(~shared) + nnz(shared) + exceptions;
    if ~any(shared) || written > 0.75 * n * numel(names)
        return;   % hardly shorter than every row in full
    end

    pad = repmat(' ', 1, indent);
    fieldPad = repmat(' ', 1, indent + 4);
    args = cell(1, numel(names));
    for f = 1:numel(names)
        if shared(f)
            args{f} = sprintf('''%s'', %s', names{f}, sharedLiteral(common{f}, indent + 4));
        else
            args{f} = sprintf('''%s'', %s', names{f}, ...
                listLiteral({rows.(names{f})}, indent + 4));
        end
    end
    call = ['struct( ...' newline fieldPad strjoin(args, [', ...' newline fieldPad]) ' ...' newline pad ')'];
    if all(shared)
        % Nothing to list, so nothing tells struct() how many rows: repeat
        % the one shared row instead.
        call = sprintf('repmat(%s, %d, %d)', call, size(rows, 1), size(rows, 2));
    elseif iscolumn(rows)
        call = [call ''''];   % struct() builds a row; the rows were a column
    end
    lines = [{[pad '% One row each: what the rows share, then the rows that differ.']}, ...
        strsplit(sprintf('%s%s = %s;', pad, target, call), newline)];

    % The exceptions, a row at a time, in row order.
    key = keyField(rows, names(~shared));
    for k = 1:n
        changed = find(shared & cellfun(@(d) any(d == k), differing));
        if isempty(changed)
            continue;
        end
        lines{end + 1} = [pad '% ' rowName(rows(k), key, k)]; %#ok<AGROW>
        for f = changed
            lines{end + 1} = sprintf('%s%s(%d).%s = %s;', pad, target, k, names{f}, ...
                matlabLiteral(rows(k).(names{f}), indent)); %#ok<AGROW>
        end
    end
end

% ======================================================================= %
function [value, isCommon] = commonValue(values)
%COMMONVALUE  The value most of VALUES hold (the first such, on a tie), and
%   which of them hold it. Compared with isequaln, so NaN equals NaN and a
%   value's class and shape count.
    isCommon = false(1, numel(values));
    value = [];
    best = 0;
    claimed = false(1, numel(values));
    for i = 1:numel(values)
        if claimed(i)
            continue;
        end
        same = cellfun(@(v) isequaln(v, values{i}), values);
        claimed = claimed | same;
        if nnz(same) > best
            best = nnz(same);
            value = values{i};
            isCommon = same;
        end
    end
end

function text = sharedLiteral(value, indent)
%SHAREDLITERAL  VALUE written so that struct() gives it to every element:
%   a cell is wrapped once more, as struct() would otherwise spread it.
    text = matlabLiteral(value, indent);
    if iscell(value)
        text = ['{' text '}'];
    end
end

function text = listLiteral(values, indent)
%LISTLITERAL  One value per row, as a 1-by-N cell, packed several to a line
%   where each fits on one: a list of 64 channel labels is eight lines, not
%   64. Every line break inside the braces is continued with "...", without
%   which MATLAB would read it as a new row of the cell.
    literals = cellfun(@(v) matlabLiteral(v, indent + 4), values, 'UniformOutput', false);
    if any(contains(literals, newline))
        text = matlabLiteral(values, indent);
        return;
    end
    width = 90;
    inner = repmat(' ', 1, indent + 4);
    text = '{';
    lineLength = indent + numel('''x'', {');
    for i = 1:numel(literals)
        piece = literals{i};
        if i < numel(literals)
            piece = [piece ', ']; %#ok<AGROW>
        end
        if i > 1 && lineLength + numel(piece) > width
            text = [text '...' newline inner]; %#ok<AGROW>
            lineLength = numel(inner);
        end
        text = [text piece]; %#ok<AGROW>
        lineLength = lineLength + numel(piece);
    end
    text = [text '}'];
end

function key = keyField(rows, listed)
%KEYFIELD  The listed field that names a row: label, channel or name when
%   one of them holds a different text in every row, else the first listed
%   field that does; '' when none does.
    key = '';
    names = [intersect({'label', 'channel', 'name'}, listed, 'stable'), listed];
    for i = 1:numel(names)
        values = {rows.(names{i})};
        isText = cellfun(@(v) (ischar(v) && isrow(v)) || (isstring(v) && isscalar(v)), values);
        if all(isText) && numel(unique(cellfun(@char, values, 'UniformOutput', false))) == numel(values)
            key = names{i};
            return;
        end
    end
end

function text = rowName(row, key, k)
%ROWNAME  What the comment above a row's exceptions calls it.
    if isempty(key)
        text = sprintf('row %d', k);
    else
        text = char(row.(key));
    end
end
