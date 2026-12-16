function out = matlabCodeApproval(action, code)
%MATLABCODEAPPROVAL  Which MATLAB Code functions this user has approved to run.
%
%   TF = matlabCodeApproval('isApproved', CODE)  true when CODE was approved
%   matlabCodeApproval('approve', CODE)          remember CODE as approved
%   FILE = matlabCodeApproval('file')            where approvals are kept
%   matlabCodeApproval('useFile', FILE)          keep them in FILE instead
%                                                (tests); '' restores the default
%
%   WHY THERE IS AN APPROVAL AT ALL. Everywhere else, what a workspace or a
%   template holds is data: formulas are parsed, never run (see
%   TransTools.ApplyDerivations), so opening someone else's template cannot do
%   anything but transform EEG. A MATLAB Code step is the one exception: its
%   function is code, and replaying the step runs it with everything MATLAB
%   can do. So a function runs unasked only when this user has seen it: typed
%   or confirmed in its dialog, or approved when a template, a workspace or a
%   dragged node first brought it here.
%
%   AN APPROVAL IS OF ONE EXACT TEXT. Line endings and trailing blanks are
%   ignored, nothing else: a function changed by a single character is a
%   different function and is asked about again.
%
%   The texts themselves are kept, not a hash of them, in a JSON file in
%   MATLAB's preferences folder beside AlakazamSettings.json, so what has been
%   approved can be read, and an approval withdrawn by editing the file.
%
%   See also MATLABCODE.
    persistent overrideFile
    switch action
        case 'file'
            out = approvalFile(overrideFile);
        case 'useFile'
            overrideFile = char(code);
            out = approvalFile(overrideFile);
        case 'isApproved'
            out = any(strcmp(readApproved(approvalFile(overrideFile)), normalise(code)));
        case 'approve'
            file = approvalFile(overrideFile);
            approved = readApproved(file);
            text = normalise(code);
            if ~any(strcmp(approved, text))
                approved{end + 1} = text;
                writeApproved(file, approved);
            end
            out = true;
        otherwise
            error('Alakazam:matlabCodeApproval', 'Unknown action "%s".', action);
    end
end

% ======================================================================= %
function file = approvalFile(overrideFile)
    if ~isempty(overrideFile)
        file = overrideFile;
    else
        file = fullfile(prefdir, 'AlakazamApprovedCode.json');
    end
end

function text = normalise(code)
%NORMALISE  The text an approval is of: \r\n and \r as \n, each line's
%   trailing blanks and the trailing empty lines removed.
    text = strrep(strrep(char(string(code)), sprintf('\r\n'), newline), sprintf('\r'), newline);
    lines = regexprep(strsplit(text, newline, 'CollapseDelimiters', false), '\s+$', '');
    while ~isempty(lines) && isempty(lines{end})
        lines(end) = [];
    end
    text = strjoin(lines, newline);
end

function approved = readApproved(file)
    approved = {};
    if exist(file, 'file') ~= 2
        return;
    end
    try
        raw = jsondecode(fileread(file));
        if isfield(raw, 'approved')
            approved = cellstr(raw.approved);
        end
    catch
        warning('Alakazam:matlabCodeApproval:unreadable', ...
            'The list of approved MATLAB Code functions (%s) could not be read, so none count as approved.', file);
    end
    approved = approved(:)';
end

function writeApproved(file, approved)
    fid = fopen(file, 'w', 'n', 'UTF-8');
    if fid < 0
        error('Alakazam:matlabCodeApproval', 'I could not write the list of approved functions to %s.', file);
    end
    closeIt = onCleanup(@() fclose(fid));
    fwrite(fid, jsonencode(struct('approved', {approved}), 'PrettyPrint', true), 'char');
end
