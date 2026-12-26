classdef InfoDialogTest < matlab.unittest.TestCase
%INFODIALOGTEST  The application's own message, question and text windows
%   (infoDialog, chooseAction and confirmAction without a window to ask in,
%   askForText), and that nothing uses MATLAB's older ones instead.
%
%   infoDialog shows its message, a long one in a box that scrolls, returns at
%   once, and closes with OK, Return or Escape. A uifigure, so the guided
%   tour's arrow can be put on its OK. The other two wait for an answer, which
%   a timer gives here.
%
%   Run with: runtests('tests/InfoDialogTest.m').
%
%   See also INFODIALOG, CHOOSEACTION, ASKFORTEXT, MESSAGEWINDOW, TOURPOINTER.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', 'Support')));
            try
                probe = uifigure('Visible', 'off');
                delete(probe);
            catch err
                testCase.assumeFail(['A uifigure could not be created here: ' err.message]);
            end
        end
    end

    methods (Test)
        function itShowsTheMessageAndReturnsAtOnce(testCase)
            fig = infoDialog("201: 111" + newline + "111: 30", 'Events in "6_N400"');
            testCase.addTeardown(@() delete(fig(isvalid(fig))));

            testCase.verifyClass(fig, 'matlab.ui.Figure', 'A uifigure, which the tour can point into.');
            testCase.verifyEqual(fig.Name, 'Events in "6_N400"');
            label = findall(fig, 'Type', 'uilabel');
            testCase.assertNumElements(label, 1);
            testCase.verifyEqual(string(label.Text), ["201: 111"; "111: 30"]);
            testCase.verifyNumElements(findall(fig, 'Type', 'uibutton', 'Text', 'OK'), 1);
        end

        function aLongMessageScrolls(testCase)
            lines = compose("%d: %d", (1:40)', (1:40)');
            fig = infoDialog(strjoin(lines, newline), 'Events');
            testCase.addTeardown(@() delete(fig(isvalid(fig))));

            area = findall(fig, 'Type', 'uitextarea');
            testCase.assertNumElements(area, 1, 'Forty lines: a box that scrolls.');
            testCase.verifyEqual(string(area.Value), lines);
            testCase.verifyLessThan(fig.Position(4), 500, 'The window stays a sensible size.');
        end

        function okClosesIt(testCase)
            fig = infoDialog('Done.', 'Apply to All Raw Files complete');
            ok = findall(fig, 'Type', 'uibutton', 'Text', 'OK');
            ok.ButtonPushedFcn(ok, []);
            testCase.verifyFalse(isvalid(fig));
        end

        function returnAndEscapeCloseIt(testCase)
            for key = {'return', 'escape'}
                fig = infoDialog('Done.', 'Message');
                fig.KeyPressFcn(fig, struct('Key', key{1}));
                testCase.verifyFalse(isvalid(fig), key{1});
            end
        end

        function aLongLineGetsTheRoomItNeeds(testCase)
        %   An error message is often one line of several hundred characters.
            short = infoDialog('Done.', 'Message');
            long = infoDialog(repmat('A sentence of forty characters or nearly. ', 1, 9), 'Message');
            testCase.addTeardown(@() delete([short, long]));
            testCase.verifyGreaterThan(long.Position(4), short.Position(4) + 60);
        end

        function aWarningIsMarkedAsOne(testCase)
            plain = infoDialog('Done.', 'Message');
            warned = infoDialog('It went wrong.', 'Message', 'warning');
            testCase.addTeardown(@() delete([plain, warned]));
            testCase.verifyEmpty(findall(plain, 'Tag', 'icon'));
            testCase.verifyEqual(findall(warned, 'Tag', 'icon').Text, char(9888));
        end

        function aQuestionWithoutAWindowGetsItsOwn(testCase)
        %   Four answers, with nothing to open over: each button gives its own.
            options = {'One', 'Two', 'Three', 'None'};
            for pick = options
                testCase.whenOpen('Which?', @(fig) press(fig, pick{1}));
                testCase.verifyEqual(chooseAction([], 'Which one?', 'Which?', options, 'Two', 'None'), pick{1});
            end
        end

        function returnGivesTheDefaultAndEscapeTheCancel(testCase)
            ask = @() confirmAction([], 'Go on?', 'Which?', 'Yes', 'No');
            testCase.whenOpen('Which?', @(fig) strike(fig, 'return'));
            testCase.verifyTrue(ask());
            testCase.whenOpen('Which?', @(fig) strike(fig, 'escape'));
            testCase.verifyFalse(ask());
            testCase.whenOpen('Which?', @(fig) close(fig));
            testCase.verifyFalse(ask(), 'The close box is not a yes.');
        end

        function afterTabReturnIsTheButtonsOwn(testCase)
        %   With the focus moved to No, Return must not answer Yes.
            testCase.whenOpen('Which?', @tabReturnEscape);
            testCase.verifyFalse(confirmAction([], 'Go on?', 'Which?', 'Yes', 'No'));
        end

        function askForTextGivesWhatWasTyped(testCase)
            ask = @() askForText([], 'New name:', 'Rename node', 'old');
            testCase.whenOpen('Rename node', @(fig) press(fig, 'OK'));
            testCase.verifyEqual(ask(), 'old');
            testCase.whenOpen('Rename node', @(fig) typeAndReturn(fig, ' new name '));
            testCase.verifyEqual(ask(), 'new name', 'Return, while still in the field.');
            testCase.whenOpen('Rename node', @(fig) press(fig, 'Cancel'));
            testCase.verifyEqual(ask(), '');
            testCase.whenOpen('Rename node', @(fig) strike(fig, 'escape'));
            testCase.verifyEqual(ask(), '');
        end

        function noOlderDialogIsUsed(testCase)
        %   msgbox and its family open a window of the older kind beside the
        %   application's own.
            src = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'src');
            files = dir(fullfile(src, '**', '*.m'));
            found = strings(0, 1);
            for f = reshape(files, 1, [])
                lines = splitlines(string(fileread(fullfile(f.folder, f.name))));
                lines = lines(~startsWith(strip(lines), '%'));
                if any(~cellfun(@isempty, regexp(cellstr(lines), ...
                        '\<(msgbox|warndlg|errordlg|helpdlg|questdlg|inputdlg|listdlg)\(', 'once')))
                    found(end + 1) = string(f.name); %#ok<AGROW>
                end
            end
            testCase.verifyEmpty(found, 'infoDialog, confirmAction, chooseAction and askForText are there for this.');
        end
    end

    methods (Access = private)
        function whenOpen(testCase, name, act)
        %WHENOPEN  Call ACT with the window called NAME once it is there.
            t = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.2, 'StartDelay', 0.5, ...
                'TasksToExecute', 100, 'TimerFcn', @(t, ~) actOnce(t, name, act));
            testCase.addTeardown(@() delete(t));
            start(t);
        end
    end
end

function actOnce(t, name, act)
    fig = findall(groot, 'Type', 'figure', 'Name', name);
    if ~isempty(fig) && ~isempty(fig(1).KeyPressFcn)
        stop(t);
        act(fig(1));
    end
end

function press(fig, label)
    button = findall(fig, 'Type', 'uibutton', 'Text', label);
    button.ButtonPushedFcn(button, []);
end

function strike(fig, key)
    fig.KeyPressFcn(fig, struct('Key', key));
end

function tabReturnEscape(fig)
    strike(fig, 'tab');
    strike(fig, 'return');
    if isvalid(fig)
        strike(fig, 'escape');
    end
end

function typeAndReturn(fig, text)
    field = findall(fig, 'Type', 'uieditfield');
    field.ValueChangingFcn(field, struct('Value', text));
    strike(fig, 'return');
end
