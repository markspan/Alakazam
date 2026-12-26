classdef MatlabCodeTest < matlab.unittest.TestCase
%MATLABCODETEST  The MATLAB Code step: it runs one function of the user's on
%   the dataset, finds a file beside the recording through
%   EEG.etc.alz.rawFile, reports errors at their line, refuses what it cannot
%   run, runs only approved code, and is written natively by Export as Code.
%
%   Approvals go to a temporary file (matlabCodeApproval('useFile', ...)), so
%   nothing is written to the user's own preferences.
%
%   Run with: runtests('tests/MatlabCodeTest.m').

    properties
        Folder
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src'), 'IncludingSubfolders', true));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tests', 'fixtures')));
        end
    end

    methods (TestMethodSetup)
        function useScratchApprovals(testCase)
            testCase.Folder = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            matlabCodeApproval('useFile', fullfile(testCase.Folder, 'approved.json'));
            testCase.addTeardown(@() matlabCodeApproval('useFile', ''));
        end
    end

    methods (Test)
        function theFunctionRunsOnTheDataset(testCase)
            code = approved(sprintf('function EEG = doubleIt(EEG)\nEEG.data = 2 * EEG.data;\nend'));
            EEG = makeTestEEG();
            [out, options] = MatlabCode(EEG, struct('code', code));
            testCase.verifyEqual(out.data, 2 * EEG.data);
            testCase.verifyEqual(options.name, 'doubleIt');
            testCase.verifyEqual(out.etc.alz.matlabCode.name, 'doubleIt');
            testCase.verifyEqual(exist('doubleIt'), 0, 'The function must not stay on the path.'); %#ok<EXIST>
        end

        function aFileBesideTheRecordingIsFoundFromItsPath(testCase)
            % The log has the recording's name with .log, as in the manual's example.
            raw = fullfile(testCase.Folder, 'record-[2026.11.17-16.50.24].vhdr');
            writeText(raw, '');
            writeText(fullfile(testCase.Folder, 'record-[2026.11.17-16.50.24].log'), ...
                sprintf('%% a comment\ntrial,outcome\n1,CE\n2,CC\n'));
            code = approved(strjoin({ ...
                'function EEG = addLog(EEG)' ...
                '[folder, name] = fileparts(EEG.etc.alz.rawFile);' ...
                'L = readtable(fullfile(folder, [name ''.log'']), ''FileType'', ''text'', ''CommentStyle'', ''%'', ''TextType'', ''char'');' ...
                'for k = 1:height(L)' ...
                '    EEG.event(k).isCE = double(strcmp(L.outcome{k}, ''CE''));' ...
                'end' ...
                'end'}, newline));
            EEG = makeTestEEG();
            EEG.event = struct('type', {'S 11', 'S 12'}, 'latency', {10, 60});
            EEG.etc.alz.rawFile = raw;
            out = MatlabCode(EEG, struct('code', code));
            testCase.verifyEqual([out.event.isCE], [1 0]);
        end

        function localFunctionsMayFollow(testCase)
            code = approved(sprintf(['function EEG = withHelper(EEG)\nEEG.data = plusOne(EEG.data);\nend\n\n' ...
                'function x = plusOne(x)\nx = x + 1;\nend']));
            EEG = makeTestEEG();
            out = MatlabCode(EEG, struct('code', code));
            testCase.verifyEqual(out.data, EEG.data + 1);
        end

        function anErrorIsReportedAtItsLine(testCase)
            code = approved(sprintf('function EEG = broken(EEG)\nx = 1;\nerror(''my message'');\nend'));
            err = [];
            try
                MatlabCode(makeTestEEG(), struct('code', code));
            catch err
            end
            testCase.assertNotEmpty(err, 'The function''s error must stop the step.');
            testCase.verifyEqual(err.identifier, 'Alakazam:MatlabCode:failed');
            testCase.verifySubstring(err.message, 'line 3');
            testCase.verifySubstring(err.message, 'my message');
            testCase.verifyEqual(exist('broken'), 0, 'An error must not leave it on the path either.'); %#ok<EXIST>
        end

        function whatCannotRunIsRefused(testCase)
            EEG = makeTestEEG();
            for code = {sprintf('x = 1;'), ...                                    % a script
                    sprintf('function [a, b] = two(EEG)\na = EEG; b = 1;\nend'), ... % two outputs
                    sprintf('function EEG = bad(EEG)\nif true\n'), ...            % does not parse
                    sprintf('function EEG = filter(EEG)\nend')}                   % hides a MATLAB function
                testCase.verifyError(@() MatlabCode(EEG, struct('code', approved(code{1}))), ...
                    'Alakazam:MatlabCode');
            end
        end

        function theResultMustStillBeADataset(testCase)
            EEG = makeTestEEG();
            code = approved(sprintf('function EEG = dropData(EEG)\nEEG.data = EEG.data(1:2, :, :);\nend'));
            testCase.verifyError(@() MatlabCode(EEG, struct('code', code)), 'Alakazam:MatlabCode:result');
            code = approved(sprintf('function EEG = dropBoth(EEG)\nEEG.data = EEG.data(1:2, :, :);\nEEG.chanlocs = EEG.chanlocs(1:2);\nend'));
            out = MatlabCode(EEG, struct('code', code));
            testCase.verifyEqual(out.nbchan, 2, 'nbchan follows .data, as eeg_checkset sets it.');
            code = approved(sprintf('function out = nothing(EEG)\nout = 5;\nend'));
            testCase.verifyError(@() MatlabCode(EEG, struct('code', code)), 'Alakazam:MatlabCode:result');
        end

        function unapprovedCodeDoesNotRunWithoutAsking(testCase)
            % -batch has no window to ask in, so an unapproved function stops.
            code = sprintf('function EEG = notSeen(EEG)\nEEG.data = 0 * EEG.data;\nend');
            testCase.assumeTrue(batchStartupOptionUsed, 'Only checkable where nobody can be asked.');
            testCase.verifyError(@() MatlabCode(makeTestEEG(), struct('code', code)), ...
                'Alakazam:MatlabCode:notApproved');
        end

        function anApprovalIsOfTheExactText(testCase)
            code = sprintf('function EEG = same(EEG)\nEEG.data = EEG.data;\nend');
            matlabCodeApproval('approve', code);
            testCase.verifyTrue(matlabCodeApproval('isApproved', ...
                strrep([code '   ' newline newline], newline, sprintf('\r\n'))), ...
                'Line endings and trailing blanks are not a change.');
            testCase.verifyFalse(matlabCodeApproval('isApproved', strrep(code, 'EEG.data;', 'EEG.data*2;')));
            testCase.verifyTrue(contains(fileread(matlabCodeApproval('file')), 'function EEG = same(EEG)'), ...
                'The approved texts are kept readable.');
        end

        function exportWritesTheFunctionIntoTheScript(testCase)
            codeA = sprintf('function EEG = addLog(EEG)\nEEG.data = EEG.data + 1;\nend');
            codeB = sprintf('function EEG = addLog(EEG)\nEEG.data = EEG.data + 2;\nend');
            subjects = struct('name', {'s1', 's2'}, 'rawFile', {'s1.set', 's2.set'}, 'loader', 'set', ...
                'steps', {struct('transformId', 'MatlabCode', 'params', struct('code', codeA, 'name', 'addLog'), 'parent', -1), ...
                          struct('transformId', 'MatlabCode', 'params', struct('code', codeB, 'name', 'addLog'), 'parent', -1)});
            code = exportAnalysisScript(subjects, [], struct());
            testCase.verifySubstring(code, '= addLog(EEG);');
            testCase.verifySubstring(code, '= addLog_2(EEG);');
            testCase.verifySubstring(code, sprintf('function EEG = addLog(EEG)\nEEG.data = EEG.data + 1;'));
            testCase.verifySubstring(code, sprintf('function EEG = addLog_2(EEG)\nEEG.data = EEG.data + 2;'));
            testCase.verifyFalse(contains(code, 'MatlabCode('), 'The step is the function, not the transformation.');
        end

        function helpersOfTheSameNameStayApart(testCase)
        %HELPERSOFTHESAMENAMESTAYAPART  Two steps whose own local functions share
        %   a name, with different bodies. A script can define a name once, so
        %   one is renamed, with its calls, and with nothing else that is
        %   spelled the same: a field, a text, a comment.
            body = @(k) sprintf(['function EEG = step%d(EEG)\n%% shift, in \x00B5V\n' ...
                'EEG.data = shift(EEG.data);\nEEG.shift = ''shift'';\nEEG.data = feval(@shift, EEG.data);\n' ...
                'end\n\nfunction x = shift(x)\nx = x + %d;\nend'], k, k);
            code = exportedScript({body(1), body(2)});
            tree = mtree(code);
            names = cellstr(strings(Fname(mtfind(tree, 'Kind', 'FUNCTION'))));
            testCase.verifyEqual(numel(unique(names)), numel(names), strjoin(names, ', '));
            testCase.verifySubstring(code, 'EEG.data = shift_2(EEG.data);');
            testCase.verifySubstring(code, 'EEG.data = feval(@shift_2, EEG.data);');
            testCase.verifySubstring(code, sprintf('function x = shift_2(x)\nx = x + 2;'));
            testCase.verifyEqual(count(code, 'EEG.shift = ''shift'';'), 2);
        end

        function aFunctionWithoutItsEndGetsOneInTheScript(testCase)
        %   A file may leave out the end of its functions, a script may not.
            code = exportedScript({sprintf(['function EEG = plain(EEG)\nEEG.data = twice(EEG.data);\n\n' ...
                'function x = twice(x)\nx = 2 * x;'])});
            tree = mtree(code);
            testCase.verifyFalse(tree.count == 1, 'The script has to parse.');
            testCase.verifyTrue(endsWith(strtrim(code), sprintf('x = 2 * x;\nend')));
        end

        function oneFunctionInThreeRecordingsIsWrittenOnce(testCase)
            codeA = sprintf('function EEG = addLog(EEG)\nEEG.data = EEG.data + 1;\nend');
            codeB = strrep(codeA, '+ 1', '+ 2');
            code = exportedScript({codeA, codeB, codeB});
            testCase.verifyEqual(count(code, 'function EEG = addLog'), 2);
            testCase.verifyFalse(contains(code, 'addLog_3'));
        end

        function aHelperNamedAsATransformationDoesNotHideIt(testCase)
            code = exportedScript({sprintf(['function EEG = mine(EEG)\nEEG.data = Baseline(EEG.data);\nend\n' ...
                'function x = Baseline(x)\nx = x - 1;\nend'])}, ...
                struct('transformId', 'Baseline', 'params', struct('Window', [-200 0]), 'parent', -1));
            testCase.verifySubstring(code, 'function x = Baseline_2(x)');
            testCase.verifySubstring(code, 'EEG.data = Baseline_2(EEG.data);');
        end
    end
end

% ======================================================================= %
function script = exportedScript(codes, laterStep)
%EXPORTEDSCRIPT  The script exported for one recording per element of CODES,
%   each with that text as its MATLAB Code step, and LATERSTEP after it.
    subjects = struct('name', {}, 'rawFile', {}, 'loader', {}, 'steps', {});
    for k = 1:numel(codes)
        name = regexp(codes{k}, '=\s*(\w+)\(', 'tokens', 'once');
        steps = struct('transformId', 'MatlabCode', ...
            'params', struct('code', codes{k}, 'name', name{1}), 'parent', -1);
        if nargin > 1
            steps(2) = laterStep;
        end
        subjects(k) = struct('name', sprintf('s%d', k), 'rawFile', sprintf('s%d.set', k), ...
            'loader', 'set', 'steps', steps);
    end
    script = exportAnalysisScript(subjects, [], struct());
end

% ======================================================================= %
function code = approved(code)
%APPROVED  CODE, approved in the test's own approval file.
    matlabCodeApproval('approve', code);
end

function writeText(file, text)
    fid = fopen(file, 'w');
    fwrite(fid, text, 'char');
    fclose(fid);
end
