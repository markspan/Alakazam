function [code, names] = asLocalFunctions(code, taken)
%ASLOCALFUNCTIONS  The functions of a MATLAB Code step, fit to stand at the end
%   of a script beside others.
%
%   [CODE, NAMES] = ASLOCALFUNCTIONS(CODE, TAKEN) returns the text with
%     * an 'end' after every function, which a script needs and a file does
%       not;
%     * every function whose name is in TAKEN renamed name_2, name_3, ...,
%       in its declaration and wherever the text uses it. MATLAB's own parser
%       finds those places, so a field, a text or a comment spelled the same
%       stays as it is. A function called through its name as a text
%       (feval('helper')) is not followed.
%   NAMES are the functions' names afterwards, the step's own first. Text that
%   MATLAB cannot parse comes back unchanged, with no names.
%
%   See also EXPORTANALYSISSCRIPT, NATIVETRANSFORMCALL, MATLABCODE.
    code = strrep(char(string(code)), sprintf('\r'), '');
    names = {};
    if ~parses(code)
        return;
    end
    code = withEnds(code);

    tree = mtree(code);
    names = reshape(cellstr(strings(Fname(mtfind(tree, 'Kind', 'FUNCTION')))), 1, []);
    identifiers = mtfind(tree, 'Kind', {'ID', 'ANONID'});
    used = [cellstr(taken), reshape(cellstr(strings(identifiers)), 1, [])];
    places = struct('at', {}, 'old', {}, 'new', {});
    for k = 1:numel(names)
        old = names{k};
        if ~any(strcmp(old, taken))
            continue;
        end
        n = 2;
        while any(strcmp(sprintf('%s_%d', old, n), used))
            n = n + 1;
        end
        names{k} = sprintf('%s_%d', old, n);
        used{end + 1} = names{k}; %#ok<AGROW>
        for at = reshape(position(mtfind(identifiers, 'String', old)), 1, [])
            places(end + 1) = struct('at', at, 'old', old, 'new', names{k}); %#ok<AGROW>
        end
    end

    % From the back, so the places still to come do not move.
    [~, order] = sort([places.at], 'descend');
    for p = places(order)
        code = [code(1:p.at - 1), p.new, code(p.at + numel(p.old):end)];
    end
end

function code = withEnds(code)
%WITHENDS  CODE with its functions closed. MATLAB wants an 'end' after all of a
%   file's functions or after none, so the text with one more after each parses
%   only where they had none.
    starts = sort(reshape(lefttreepos(mtfind(mtree(code), 'Kind', 'FUNCTION')), 1, []));
    closed = [code newline 'end'];
    for at = fliplr(starts(2:end))
        closed = [closed(1:at - 1), 'end', newline, newline, closed(at:end)];
    end
    if parses(closed)
        code = closed;
    end
end

function tf = parses(code)
    tree = mtree(code);
    tf = ~(tree.count == 1 && strcmp(kinds(tree.root), 'ERR')) && ~isnull(mtfind(tree, 'Kind', 'FUNCTION'));
end
