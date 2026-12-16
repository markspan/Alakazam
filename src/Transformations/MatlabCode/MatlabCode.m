function [EEG, options] = MatlabCode(input, varargin)
%% MatlabCode  Run a MATLAB function of your own on the dataset: it gets the
%   EEG struct and returns it changed.
%
%   The step holds one function, written in its dialog:
%
%       function EEG = addLogFields(EEG)
%           [folder, name] = fileparts(EEG.etc.alz.rawFile);
%           L = readtable(fullfile(folder, [name '.log']), 'FileType', 'text', 'CommentStyle', '%');
%           ...
%       end
%
%   with exactly one input and one output. Local functions may follow it in
%   the same text; the first function is the one called. It is a step like
%   any other: Recalculate, Apply to All Raw Files, a dragged node and a
%   template replay it on each dataset, and Export as Code writes it into the
%   script as a local function, so the exported analysis runs it too.
%
%   THE RECORDING IT CAME FROM. EEG.etc.alz.rawFile is the full path of the
%   raw file this dataset was read from (see recordRawFile), on every node
%   below it. That is how a function finds a file belonging to this
%   recording, a behavioural log for one, wherever the node is dragged:
%   build its path from this one, and the same function finds each
%   subject's own file.
%
%   HOW IT RUNS. The text is written to a .m file of the function's own name
%   in a new temporary folder, that folder is put first on the path, the
%   function is called with the dataset, and the folder is removed again. So
%   an error is reported at its line in your text, and nothing of it stays
%   on the path. The name of one of MATLAB's own functions (filter, mean) is
%   refused, since it would hide that function from your own code while it
%   runs; a file of your own with the same name is not, since it is usually
%   this function as it was written, and the step's text takes its place
%   while it runs.
%
%   ONLY CODE YOU HAVE SEEN RUNS. What the dialog's OK accepts is approved,
%   since it was written or read there. A function that reaches this step
%   any other way, in a template, a workspace or a node dragged in, runs only
%   after you have approved it: it is shown, and runs if you say so. An
%   approval is of the exact text (see matlabCodeApproval); where nobody can
%   be asked (MATLAB run with -batch) an unapproved function does not run.
%
%   WHAT IT CHECKS AFTERWARDS. The function must return a struct with .data.
%   nbchan, pnts and trials are set from the size of .data, as EEGLAB's
%   eeg_checkset sets them, and the channels and the time axis must still
%   match it: a function that drops a channel from .data must drop it from
%   .chanlocs too. Everything else is the function's to decide.
%
%   WHAT IT RECORDS, in EEG.etc.alz.matlabCode: the function's name and its
%   number of lines. The text itself is the step's options.
%
%   Signature (Alakazam transformation contract):
%     [EEG, options] = MatlabCode(input)        % interactive dialog
%     [EEG, options] = MatlabCode(input, opts)  % replay a stored options struct
%
%   OPTIONS carries .code, the function's text, and .name, its name.
%
%   See also MATLABCODEAPPROVAL, RECORDRAWFILE.
[opts, interactive] = TransTools.InitGuard(nargin, 'Alakazam:MatlabCode', varargin{:});

if interactive
    stored = TransformSettings.get('MatlabCode');
    if isempty(stored) || ~isstruct(stored)
        stored = struct();
    end
    options = TransformOptionsDialog( ...
        'title', 'MATLAB Code', ...
        'Description', sprintf(['One MATLAB function that gets this dataset''s EEG struct and ' ...
            'returns it changed: function EEG = name(EEG). Local functions may follow it. ' ...
            'EEG.etc.alz.rawFile is the recording the dataset came from, so a file beside it is ' ...
            'found from its path: [folder, name] = fileparts(EEG.etc.alz.rawFile).']), ...
        {'Function'; 'code'}, DialogFields.TextArea( ...
            TransTools.FieldOr(stored, 'code', exampleFunction()), 'Height', 360, ...
            'Validate', @(text) parseFunction(text)));
    if isempty(options)
        EEG = [];   % cancelled: no node, no compute
        return;
    end
    options.name = parseFunction(options.code);
    matlabCodeApproval('approve', options.code);   % written or read in the dialog
    TransformSettings.set('MatlabCode', options);
else
    options = opts;
end

code = char(string(TransTools.FieldOr(options, 'code', '')));
name = parseFunction(code);
options.name = name;
if ~matlabCodeApproval('isApproved', code)
    askToRun(code, name);
end

EEG = runFunction(code, name, input);
EEG = checkResult(EEG, name);
EEG.etc.alz.matlabCode = struct('name', name, 'lines', numel(strsplit(code, newline)));
fprintf('MATLAB Code: ran %s.\n', name);
end

% ======================================================================= %
function text = exampleFunction()
    text = strjoin({ ...
        'function EEG = myStep(EEG)' ...
        '% Gets this dataset''s EEG struct and returns it changed.' ...
        '% A file beside the recording, e.g. its log, is found from its path:' ...
        '%   [folder, name] = fileparts(EEG.etc.alz.rawFile);' ...
        '%   logFile = fullfile(folder, [name ''.log'']);' ...
        '' ...
        'end'}, newline);
end

function name = parseFunction(code)
%PARSEFUNCTION  The name of the function CODE defines, after checking that it
%   parses and that its first function takes one input and returns one
%   output. Throws, with a message for the dialog, otherwise.
    code = char(string(code));
    if isempty(strtrim(code))
        throw(MException('Alakazam:MatlabCode', 'There is no function yet: would you write one?'));
    end
    tree = mtree(code);
    if tree.count == 1 && strcmp(kinds(tree.root), 'ERR')
        throw(MException('Alakazam:MatlabCode', 'MATLAB cannot read this function: %s', string(tree.root)));
    end
    if ~any(strcmp(kinds(tree), 'FUNCTION'))
        throw(MException('Alakazam:MatlabCode', ['This is a script, not a function. Would you ' ...
            'put it inside one: function EEG = name(EEG) ... end?']));
    end
    lines = strsplit(strrep(code, sprintf('\r'), ''), newline);
    first = '';
    for k = 1:numel(lines)
        line = strtrim(regexprep(lines{k}, '%.*$', ''));
        if ~isempty(line)
            first = line;
            break;
        end
    end
    decl = regexp(first, '^function\s+(\w+)\s*=\s*([A-Za-z]\w*)\s*\(\s*(\w+)\s*\)', 'tokens', 'once');
    if isempty(decl)
        throw(MException('Alakazam:MatlabCode', ['The text has to start with the function, with ' ...
            'one input and one output: function EEG = name(EEG). It starts with "%s".'], first));
    end
    name = decl{2};
    if numel(name) > namelengthmax
        throw(MException('Alakazam:MatlabCode', 'The name %s is longer than MATLAB allows (%d characters).', ...
            name, namelengthmax));
    end
    % MATLAB's own functions only: a file of the user's with this name is
    % usually this very function, kept as a file while it was written, and
    % the step's text takes its place while it runs, which is what was meant.
    where = which(name);
    if contains(where, 'built-in') || startsWith(where, matlabroot, 'IgnoreCase', ispc)
        throw(MException('Alakazam:MatlabCode', ['MATLAB already has a function called %s, ' ...
            'which your function would hide while it runs. Would you give it another name?'], name));
    end
end

function askToRun(code, name)
%ASKTORUN  Show a function that has not been approved here and run it only if
%   the user says so; refuse where nobody can be asked.
    if batchStartupOptionUsed || ~feature('ShowFigureWindows')
        throw(MException('Alakazam:MatlabCode:notApproved', ['The MATLAB Code step holds a ' ...
            'function (%s) that has not been approved on this computer, and MATLAB is running ' ...
            'without a window to ask in, so it was not run. Open it in Alakazam once and approve ' ...
            'it, or approve it with matlabCodeApproval(''approve'', code).'], name));
    end
    fig = uifigure('Name', 'Run this MATLAB code?', 'Position', fitOnScreen([200 150 760 560]), ...
        'WindowStyle', 'modal');
    grid = uigridlayout(fig, [3 1], 'RowHeight', {'fit', '1x', 40});
    uilabel(grid, 'WordWrap', 'on', 'Text', sprintf(['This step runs a MATLAB function, %s, that ' ...
        'has not been run on this computer before: it came with a template, a workspace or a ' ...
        'dragged node. It can do anything MATLAB can do, so run it only if you know what it ' ...
        'does. Approving it once approves this exact text; a changed version is asked about again.'], name));
    uitextarea(grid, 'Value', strsplit(code, newline), 'Editable', 'off', 'FontName', 'Consolas');
    buttons = uigridlayout(grid, [1 3], 'ColumnWidth', {'1x', 120, 120}, 'Padding', [0 0 0 0]);
    uilabel(buttons, 'Text', '');
    uibutton(buttons, 'Text', 'Don''t run', 'ButtonPushedFcn', @(~, ~) answer(false));
    uibutton(buttons, 'Text', 'Run it', 'ButtonPushedFcn', @(~, ~) answer(true));
    approved = false;
    fig.CloseRequestFcn = @(~, ~) answer(false);
    uiwait(fig);
    if ~approved
        throw(MException('Alakazam:MatlabCode:notApproved', ...
            'The function %s was not approved, so the MATLAB Code step did not run.', name));
    end
    matlabCodeApproval('approve', code);

    function answer(yes)
        approved = yes;
        uiresume(fig);
        delete(fig);
    end
end

function EEG = runFunction(code, name, EEG)
%RUNFUNCTION  Write CODE as NAME.m in a new temporary folder, call it on EEG
%   with that folder first on the path, and take the folder away again. An
%   error inside it is reported at its line in the user's text.
    folder = tempname;
    mkdir(folder);
    file = fullfile(folder, [name '.m']);
    fid = fopen(file, 'w', 'n', 'UTF-8');
    fwrite(fid, code, 'char');
    fclose(fid);
    addpath(folder, '-begin');
    cleanup = onCleanup(@() removeFolder(folder, name));
    try
        EEG = feval(name, EEG);
    catch err
        line = [];
        for k = 1:numel(err.stack)
            if strcmpi(err.stack(k).file, file)
                line = err.stack(k).line;
                break;
            end
        end
        if isempty(line)
            message = sprintf('Your function %s stopped with an error: %s', name, err.message);
        else
            message = sprintf('Your function %s stopped at line %d: %s', name, line, err.message);
        end
        failure = MException('Alakazam:MatlabCode:failed', '%s', message);
        failure = addCause(failure, err);
        throw(failure);
    end
end

function removeFolder(folder, name)
    rmpath(folder);
    clear(name);
    rmdir(folder, 's');
end

function EEG = checkResult(EEG, name)
%CHECKRESULT  The function's result as a dataset: a struct with .data, its
%   shape fields set from .data, and its channels and time axis matching it.
    if ~isstruct(EEG) || ~isscalar(EEG) || ~isfield(EEG, 'data')
        throw(MException('Alakazam:MatlabCode:result', ['Your function %s has to return the EEG ' ...
            'struct it was given, changed; it returned something else.'], name));
    end
    [nChan, nPnts, nTrials] = size(EEG.data);
    EEG.nbchan = nChan;
    EEG.pnts = nPnts;
    EEG.trials = nTrials;
    if isfield(EEG, 'chanlocs') && ~isempty(EEG.chanlocs) && numel(EEG.chanlocs) ~= nChan
        throw(MException('Alakazam:MatlabCode:result', ['Your function %s left %d channels in ' ...
            '.data but %d in .chanlocs. Would you change both together?'], name, nChan, numel(EEG.chanlocs)));
    end
    if isfield(EEG, 'times') && ~isempty(EEG.times) && numel(EEG.times) ~= nPnts
        throw(MException('Alakazam:MatlabCode:result', ['Your function %s left %d samples in ' ...
            '.data but %d in .times. Would you change both together?'], name, nPnts, numel(EEG.times)));
    end
    if ~isfield(EEG, 'etc') || ~isstruct(EEG.etc)
        EEG.etc = struct();
    end
    if ~isfield(EEG.etc, 'alz') || ~isstruct(EEG.etc.alz)
        EEG.etc.alz = struct();
    end
end
