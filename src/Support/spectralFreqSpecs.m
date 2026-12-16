function [hz, funds, bands] = spectralFreqSpecs(exprList, fundamentalsText, peakFinder)
%SPECTRALFREQSPECS  Resolve a SpectralMeasure table's frequency column to Hz.
%
%   HZ = SPECTRALFREQSPECS(EXPRLIST, FUNDAMENTALSTEXT) evaluates each frequency
%   expression in the cellstr EXPRLIST to a number, using the named
%   fundamentals declared in FUNDAMENTALSTEXT. Fundamentals are one "let" per
%   line, e.g.
%       let f1 = 63
%       let f2 = 70
%   and a frequency expression is any elementwise arithmetic over them (and
%   plain numbers): f1, 2*f1, f1+f2, 2*f1-f2, (f1+f2)/2, ... -- so harmonics
%   and intermodulation terms are written directly. A later fundamental may
%   use an earlier one.
%
%   A FUNDAMENTAL MAY BE READ FROM THE DATA. Its right-hand side can instead be
%       let iaf = peak(7, 13, O1 O2 Oz)    the highest peak in 7-13 Hz above
%                                          the 1/f background
%       let iaf = peak(7, 13, Oz, above 2) the same, if 2x the background
%       let iaf = peak(7, 13, Oz, bins Rest) from the Rest bin's trials only
%       let iaf = cog(7, 13, O1 O2 Oz)     the centre of gravity of 7-13 Hz
%   over the named channels (blank: every channel; the same Channels syntax as
%   a row's). The two limits are expressions too, so peak(f1-1, f1+1, Oz)
%   works. Its value is found by PEAKFINDER, a handle
%       hz = PEAKFINDER(kind, lo, hi, channelsText, name, opts)   kind 'peak' or 'cog'
%   which SpectralMeasure builds over the dataset it is running on: so the
%   value is the subject's own, and replaying the node on another subject (Apply
%   to All, a template) finds that subject's (SpectralMeasure's own finder
%   falls back to the middle of the range when no peak is high enough; see its
%   findPeak). OPTS carries .above, peak()'s threshold ([] when not given), and
%   .bins, the bin labels whose trials to use ({} for all). A finder may
%   return NaN; the fundamental is then missing, and so is every frequency
%   computed from it (NaN, not an error). Without PEAKFINDER, as at
%   the dialog's OK where there is no data, each stands at the middle of its
%   range, which is enough to check that everything parses.
%
%   A ROW MAY BE A BAND: two expressions joined by "..", e.g. 8 .. 12 or
%   iaf-2 .. iaf+2. HZ is then the band's centre, and BANDS (N x 2) holds its
%   edges; a single-frequency row has [NaN NaN] there.
%
%   The grammar is deliberately small and is parsed, never eval-ed (the same
%   safety stance as TransTools.ApplyDerivations.m, since these definitions live in
%   shared preset files): names, numbers, + - * /, parentheses and unary
%   minus. Names are matched case-insensitively. A name that is not a declared
%   fundamental, a syntax error, or a non-finite result throws a friendly,
%   context-named error. FUNDS is returned as a containers.Map (name -> value)
%   for callers that want the fundamentals themselves.
%
%   Shared by SpectralMeasure.m (to compute) and SpectralMeasureDialog.m (to
%   validate at OK time), so the two can never disagree about what parses.
    if nargin < 3 || isempty(peakFinder)
        peakFinder = @(~, lo, hi, ~, ~, ~) (lo + hi) / 2;
    end
    [funds, missing] = parseFundamentals(fundamentalsText, peakFinder);
    if isempty(exprList)
        hz = [];
        bands = zeros(0, 2);
        return;
    end
    exprList = cellstr(exprList);
    hz = zeros(1, numel(exprList));
    bands = nan(numel(exprList), 2);
    for i = 1:numel(exprList)
        expr = strtrim(exprList{i});
        ctx = sprintf('frequency "%s"', expr);
        parts = strtrim(strsplit(expr, '..'));
        if isscalar(parts)
            hz(i) = evalChecked(expr, funds, missing, ctx);
            continue;
        end
        if numel(parts) ~= 2
            error('Alakazam:SpectralMeasure', ['I''m afraid the %s has more than one "..". ' ...
                'Would you write a band as two expressions, e.g. 8 .. 12 or iaf-2 .. iaf+2?'], ctx);
        end
        lo = evalChecked(parts{1}, funds, missing, sprintf('lower edge of the %s', ctx));
        hi = evalChecked(parts{2}, funds, missing, sprintf('upper edge of the %s', ctx));
        if lo >= hi   % false when either is a missing (NaN) peak
            error('Alakazam:SpectralMeasure', ['The %s runs from %.4g to %.4g Hz, I''m afraid: ' ...
                'its lower edge has to be below its upper edge.'], ctx, lo, hi);
        end
        bands(i, :) = [lo, hi];
        hz(i) = (lo + hi) / 2;
    end
end

function v = evalChecked(expr, funds, missing, ctx)
%EVALCHECKED  One expression's value. A non-finite result is an error,
%   unless the expression uses a fundamental whose peak was not found: then it
%   is NaN, missing like the peak it rests on.
    ast = parseExpression(expr, ctx);
    v = evalNode(ast, funds, ctx);
    if ~isfinite(v)
        if any(ismember(namesIn(ast), missing))
            v = NaN;
            return;
        end
        error('Alakazam:SpectralMeasure', 'I''m afraid the %s did not evaluate to a finite number.', ctx);
    end
end

function [funds, missing] = parseFundamentals(text, peakFinder)
%PARSEFUNDAMENTALS  A "let name = expr" block to a name->value map, each line
%   evaluated over the ones before it. Blank lines and text after '%' ignored.
%   MISSING lists the names whose value is NaN because a peak was not found
%   (directly, or through a fundamental computed from one).
    funds = containers.Map('KeyType', 'char', 'ValueType', 'double');
    missing = {};
    if isempty(text)
        return;
    end
    lines = splitlines(string(text));
    for li = 1:numel(lines)
        raw = char(lines(li));
        cut = find(raw == '%', 1);
        if ~isempty(cut); raw = raw(1:cut - 1); end
        ln = strtrim(raw);
        if isempty(ln); continue; end
        tok = regexp(ln, '^let\s+([A-Za-z]\w*)\s*=\s*(.+)$', 'tokens', 'once', 'ignorecase');
        if isempty(tok)
            error('Alakazam:SpectralMeasure', ['Fundamentals line %d doesn''t look valid, I''m afraid. ' ...
                'Would you write one "let <name> = <value>" per line, e.g. let f1 = 63, ' ...
                'or let iaf = peak(7, 13, O1 O2 Oz)?'], li);
        end
        name = char(tok{1});
        rhs = strtrim(char(tok{2}));
        ctx = sprintf('fundamental "%s"', name);
        call = regexp(rhs, '^(peak|cog)\s*\((.*)\)$', 'tokens', 'once', 'ignorecase');
        if ~isempty(call)
            v = dataFundamental(lower(char(call{1})), char(call{2}), name, funds, missing, peakFinder, ctx);
        else
            v = evalChecked(rhs, funds, missing, ctx);
        end
        if isnan(v)
            missing{end + 1} = lower(name); %#ok<AGROW>
        else
            missing = setdiff(missing, lower(name));   % a redefinition replaces a missing one
        end
        funds(lower(name)) = v;
    end
end

function v = dataFundamental(kind, args, name, funds, missing, peakFinder, ctx)
%DATAFUNDAMENTAL  The value of "peak(lo, hi, channels)" or "cog(...)": its
%   limits evaluated, its range checked, and the data asked through PEAKFINDER.
%   The channels are everything after the second comma, so they may be
%   separated by commas as a row's are. Options may follow, each after a comma
%   of its own and in any order:
%     above X       the height above the 1/f background a peak needs (peak only)
%     bins A B ...  the bins whose trials the spectrum is taken from; a label
%                   with a space in it goes in double quotes
    parts = strsplit(args, ',');
    popts = struct('above', [], 'bins', {{}});
    while numel(parts) >= 3
        part = strtrim(parts{end});
        aboveTok = regexp(part, '^above\s*=?\s*(.+)$', 'tokens', 'once', 'ignorecase');
        binsTok = regexp(part, '^bins\s+(.+)$', 'tokens', 'once', 'ignorecase');
        if ~isempty(aboveTok)
            if ~strcmp(kind, 'peak')
                error('Alakazam:SpectralMeasure', ['The %s has an "above" threshold, but only ' ...
                    'peak() has one, I''m afraid: cog() takes no peak, so it has nothing to hold to it.'], ctx);
            end
            popts.above = evalChecked(strtrim(char(aboveTok{1})), funds, missing, sprintf('threshold of the %s', ctx));
            if ~(popts.above > 0)
                error('Alakazam:SpectralMeasure', ['The %s asks for a peak above %.4g times the ' ...
                    'background, I''m afraid: that has to be a positive number (1 accepts any peak).'], ctx, popts.above);
            end
        elseif ~isempty(binsTok)
            labels = regexp(char(binsTok{1}), '"[^"]+"|[^\s"]+', 'match');
            popts.bins = cellfun(@(l) strip(l, '"'), labels, 'UniformOutput', false);
        else
            break;
        end
        parts = parts(1:end - 1);
    end
    usage = sprintf(['Would you write it as %s(<from Hz>, <to Hz>, <channels>), ' ...
        'e.g. %s(7, 13, O1 O2 Oz)?'], kind, kind);
    if numel(parts) < 2
        error('Alakazam:SpectralMeasure', 'The %s needs a frequency range, I''m afraid. %s', ctx, usage);
    end
    lo = evalChecked(strtrim(parts{1}), funds, missing, sprintf('lower limit of the %s', ctx));
    hi = evalChecked(strtrim(parts{2}), funds, missing, sprintf('upper limit of the %s', ctx));
    channels = strtrim(strjoin(parts(3:end), ','));
    if isnan(lo) || isnan(hi)
        v = NaN;
        return;
    end
    if lo <= 0 || lo >= hi
        error('Alakazam:SpectralMeasure', ['The %s searches %.4g to %.4g Hz, I''m afraid: ' ...
            'the range has to start above 0 and run upwards. %s'], ctx, lo, hi, usage);
    end
    v = double(peakFinder(kind, lo, hi, channels, name, popts));
    if ~isscalar(v)
        error('Alakazam:SpectralMeasure', 'The %s did not come out as one number.', ctx);
    end
    if ~isfinite(v)
        v = NaN;
    end
end

function names = namesIn(node)
%NAMESIN  Every (lower-case) name an expression tree refers to.
    switch node.type
        case 'name'
            names = {lower(node.name)};
        case 'neg'
            names = namesIn(node.child);
        case 'op'
            names = [namesIn(node.left), namesIn(node.right)];
        otherwise
            names = {};
    end
end

% ======================================================================= %
%  Expression grammar (recursive descent): expr -> term (+/-), term ->
%  factor (*/), factor -> (+/-)? primary, primary -> number | name | (expr)
% ======================================================================= %
function ast = parseExpression(expr, ctx)
    toks = lexExpression(expr, ctx);
    if isempty(toks)
        error('Alakazam:SpectralMeasure', 'Unfortunately, the %s is empty.', ctx);
    end
    [ast, k] = parseAddSub(toks, 1, ctx);
    if k <= numel(toks)
        error('Alakazam:SpectralMeasure', 'The %s has an unexpected "%s", I''m afraid.', ctx, toks(k).text);
    end
end

function [node, k] = parseAddSub(toks, k, ctx)
    [node, k] = parseMulDiv(toks, k, ctx);
    while k <= numel(toks) && strcmp(toks(k).kind, 'op') && any(toks(k).val == '+-')
        op = toks(k).val;
        [rhs, k] = parseMulDiv(toks, k + 1, ctx);
        node = struct('type', 'op', 'op', op, 'left', node, 'right', rhs);
    end
end

function [node, k] = parseMulDiv(toks, k, ctx)
    [node, k] = parseUnary(toks, k, ctx);
    while k <= numel(toks) && strcmp(toks(k).kind, 'op') && any(toks(k).val == '*/')
        op = toks(k).val;
        [rhs, k] = parseUnary(toks, k + 1, ctx);
        node = struct('type', 'op', 'op', op, 'left', node, 'right', rhs);
    end
end

function [node, k] = parseUnary(toks, k, ctx)
    if k <= numel(toks) && strcmp(toks(k).kind, 'op') && any(toks(k).val == '+-')
        op = toks(k).val;
        [child, k] = parseUnary(toks, k + 1, ctx);
        if op == '-'
            node = struct('type', 'neg', 'child', child);
        else
            node = child;
        end
    else
        [node, k] = parsePrimary(toks, k, ctx);
    end
end

function [node, k] = parsePrimary(toks, k, ctx)
    if k > numel(toks)
        error('Alakazam:SpectralMeasure', 'Unfortunately, the %s ends too early.', ctx);
    end
    t = toks(k);
    switch t.kind
        case 'num'
            node = struct('type', 'num', 'val', t.val); k = k + 1;
        case 'id'
            node = struct('type', 'name', 'name', t.val); k = k + 1;
        case 'lpar'
            [node, k] = parseAddSub(toks, k + 1, ctx);
            if k > numel(toks) || ~strcmp(toks(k).kind, 'rpar')
                error('Alakazam:SpectralMeasure', 'I''m afraid the %s has a "(" with no matching ")".', ctx);
            end
            k = k + 1;
        otherwise
            error('Alakazam:SpectralMeasure', 'The %s has an unexpected "%s", I''m afraid.', ctx, t.text);
    end
end

function toks = lexExpression(s, ctx)
    toks = struct('kind', {}, 'val', {}, 'text', {});
    i = 1; n = numel(s);
    while i <= n
        c = s(i);
        if isspace(c)
            i = i + 1;
        elseif any(c == '+-*/')
            toks(end + 1) = tok('op', c, c); i = i + 1; %#ok<AGROW>
        elseif c == '('
            toks(end + 1) = tok('lpar', [], '('); i = i + 1; %#ok<AGROW>
        elseif c == ')'
            toks(end + 1) = tok('rpar', [], ')'); i = i + 1; %#ok<AGROW>
        elseif isletter(c)
            j = i;
            while j <= n && (isletter(s(j)) || any(s(j) == '0123456789_')); j = j + 1; end
            toks(end + 1) = tok('id', s(i:j - 1), s(i:j - 1)); i = j; %#ok<AGROW>
        elseif any(c == '0123456789.')
            j = i;
            while j <= n && any(s(j) == '0123456789.'); j = j + 1; end
            txt = s(i:j - 1);
            v = str2double(txt);
            if isnan(v)
                error('Alakazam:SpectralMeasure', 'I''m sorry, but the %s has "%s", which is not a number.', ctx, txt);
            end
            toks(end + 1) = tok('num', v, txt); i = j; %#ok<AGROW>
        else
            error('Alakazam:SpectralMeasure', 'I''m sorry, but the %s has an unexpected character "%s".', ctx, c);
        end
    end
end

function t = tok(kind, val, text)
    t = struct('kind', kind, 'val', val, 'text', text);
end

function out = evalNode(node, funds, ctx)
    switch node.type
        case 'num'
            out = node.val;
        case 'name'
            key = lower(node.name);
            if ~isKey(funds, key)
                error('Alakazam:SpectralMeasure', ['The %s refers to "%s", which isn''t a declared ' ...
                    'fundamental, I''m afraid. Would you add it, e.g. let %s = 63?'], ctx, node.name, node.name);
            end
            out = funds(key);
        case 'neg'
            out = -evalNode(node.child, funds, ctx);
        case 'op'
            l = evalNode(node.left, funds, ctx);
            r = evalNode(node.right, funds, ctx);
            switch node.op
                case '+'; out = l + r;
                case '-'; out = l - r;
                case '*'; out = l * r;
                case '/'; out = l / r;
            end
    end
end
