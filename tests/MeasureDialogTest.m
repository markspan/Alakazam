classdef MeasureDialogTest < matlab.unittest.TestCase
%MEASUREDIALOGTEST  Which windows the Measure dialog accepts, and what it
%   returns for them.
%
%   The dialog is modal, so a timer edits the table and presses OK. A window
%   that is refused leaves the dialog open, and the timer then cancels it.
%   Tagged Slow, and skipped where a uifigure cannot be made.
%
%   Run with: runtests('tests/MeasureDialogTest.m').
%
%   See also MEASUREDIALOG, MEASURE.

    properties (TestParameter)
        % One window that can be measured, made impossible by these cells:
        % {column, value; ...}.
        Refused = struct( ...
            'noLabel',            {{1, ' '}}, ...
            'noStart',            {{2, NaN}}, ...
            'startAfterStop',     {{2, 900}}, ...
            'negativeLocalPts',   {{7, -1}}, ...
            'halfALocalPt',       {{7, 1.5}}, ...
            'fractionOfOne',      {{4, 'Fractional Area Latency'; 8, 1}}, ...
            'oneBaselineNumber',  {{10, '-100'}}, ...
            'unknownReference',   {{11, 'Nowhere'}}, ...
            'unknownChannel',     {{12, 'Pz Nowhere'}})
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {'', 'Support', 'Dialogs', 'Transformations', fullfile('Transformations', 'Measure')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', p{1})));
            end
        end
    end

    methods (Test, TestTags = {'Slow'})
        function windowsComeBackAsTheyWereStored(testCase)
            peak = window('N2', 200, 350, 'Peak');
            [peak.polarity, peak.localPoints, peak.refChannel] = deal('Negative', 3, 'Cz');
            onset = window('Onset', 300, 800, 'Fractional Peak Latency');
            [onset.fraction, onset.baseline, onset.channels] = deal(0.2, '-100 0', '{Pz Cz}, Fz');
            stored = {window('P3', 300, 500, 'Mean Amplitude'), peak, onset};

            [windows, derivations] = testCase.runDialog(stored, {}, 'let D = Cz - Pz');

            testCase.verifyEqual(windows, stored);
            testCase.verifyEqual(derivations, 'let D = Cz - Pz');
        end

        function aBlankCellTheMeasureDoesNotUseGetsItsDefault(testCase)
            stored = window('P3', 300, 500, 'Mean Amplitude');

            windows = testCase.runDialog({stored}, {6, NaN; 7, NaN; 8, NaN}, '');

            testCase.verifyEqual(windows, {stored});
        end

        function aDerivedChannelMayBeMeasured(testCase)
            windows = testCase.runDialog({window('LRP', 300, 500, 'Mean Amplitude')}, {12, 'D'}, 'let D = Cz - Pz');

            testCase.assertNumElements(windows, 1);
            testCase.verifyEqual(windows{1}.channels, 'D');
        end

        function aWindowThatCannotBeMeasuredIsRefused(testCase, Refused)
            windows = testCase.runDialog({window('P3', 300, 500, 'Mean Amplitude')}, Refused, '');

            testCase.verifyEmpty(windows);
        end
    end

    methods (Access = private)
        function [windows, derivations] = runDialog(testCase, stored, cells, let)
        %RUNDIALOG  The dialog with STORED windows, CELLS of its first row
        %   changed, and OK pressed. Empty when it refused them.
            try
                delete(uifigure('Visible', 'off'));
            catch ME
                testCase.assumeFail(['A uifigure could not be created here: ' ME.message]);
            end
            hand = timer('StartDelay', 1, 'Period', 1, 'ExecutionMode', 'fixedSpacing', ...
                'TasksToExecute', 60, 'UserData', false, 'TimerFcn', @(t, ~) fillIn(t, cells));
            testCase.addTeardown(@() delete(hand));
            start(hand);
            [windows, derivations] = MeasureDialog(struct('labels', {'Fz', 'Cz', 'Pz'}), stored, let);
            stop(hand);
            testCase.assertTrue(hand.UserData, 'OK was never pressed.');
        end
    end
end

function w = window(label, startMs, stopMs, measure)
    w = struct('label', label, 'start', startMs, 'stop', stopMs, 'measure', measure, ...
        'polarity', 'Positive', 'width', 0, 'localPoints', 0, 'fraction', 0.5, ...
        'areaMode', 'Signed', 'baseline', '', 'refChannel', '', 'channels', '');
end

function fillIn(hand, cells)
%FILLIN  Change the CELLS of the dialog's first row and press OK; at the next
%   tick, if the dialog is still there, press Cancel. A tick can come while the
%   dialog is being built: OK is the last button it makes.
    fig = findall(groot, 'Type', 'figure', 'Name', 'Measure');
    if isempty(findall(fig, 'Type', 'uibutton', 'Text', 'OK'))
        return;
    end
    if hand.UserData
        press(fig, 'Cancel');
        return;
    end
    table = findall(fig, 'Type', 'uitable');
    for k = 1:size(cells, 1)
        table.Data{1, cells{k, 1}} = cells{k, 2};
    end
    hand.UserData = true;
    press(fig, 'OK');
end

function press(fig, label)
    button = findall(fig, 'Type', 'uibutton', 'Text', label);
    button(1).ButtonPushedFcn(button(1), []);
end
