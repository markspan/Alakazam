classdef InfoDialogTest < matlab.unittest.TestCase
%INFODIALOGTEST  infoDialog, the message window that took over from msgbox
%   and helpdlg where List events, DefineBins and Apply to All end: it shows
%   its message, a long one in a box that scrolls, returns at once, and
%   closes with OK, Return or Escape. A uifigure, so the guided tour's arrow
%   can be put on its OK.
%
%   Run with: runtests('tests/InfoDialogTest.m').
%
%   See also INFODIALOG, TOURPOINTER.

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
    end
end
