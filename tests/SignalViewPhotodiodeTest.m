classdef SignalViewPhotodiodeTest < matlab.unittest.TestCase
%SIGNALVIEWPHOTODIODETEST  A channel called Photodiode keeps its own axis in
%   the continuous view: the mag slider and the view-on-screen baseline
%   leave it alone, and graphics > signalPlot > photodiodeRange sets how
%   much of its signal fills its row (0: its own range fills 90% of it).
%
%   A photodiode's signal is in arbitrary units, here a square wave between
%   2000 and 5000 beside EEG channels of 10 microvolts, and magnifying the
%   EEG used to blow it up across every other row.
%
%   Run with: runtests('tests/SignalViewPhotodiodeTest.m').
%
%   See also SIGNALVIEW, SIGNALVIEWBASELINETEST.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src'), fullfile(root, 'src', 'Support'), ...
                     fullfile(root, 'src', 'Views'), fullfile(root, 'src', 'Transformations')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
        end
    end

    methods (Test)
        function theMagSliderLeavesThePhotodiodeAlone(testCase)
            testCase.pinSettings(0, true);
            eeg = recording({'Fz', 'Cz', 'Photodiode'});
            [view, fig] = testCase.stackedView(eeg);
            closeFig = onCleanup(@() delete(fig));

            show(view, 0.9, 0.5);
            diodeBefore = view.Lines(3).YData;
            eegBefore = view.Lines(1).YData;
            view.ScaleSlider.Value = 5;
            view.redraw();
            testCase.verifyEqual(view.Lines(3).YData, diodeBefore, 'AbsTol', 1e-9, ...
                'The photodiode followed the mag slider.');
            testCase.verifyNotEqual(view.Lines(1).YData, eegBefore, ...
                'An EEG channel did not follow the mag slider.');
        end

        function theRangeSettingFillsTheRow(testCase)
            testCase.pinSettings(6000, true);
            eeg = recording({'Fz', 'Cz', 'Photodiode'});
            [view, fig] = testCase.stackedView(eeg);
            closeFig = onCleanup(@() delete(fig));
            view.ScaleSlider.Value = 3;

            for position = [0.2, 0.7]
                show(view, 0.9, position);
                line = view.Lines(3);
                % Centred on the middle of its range, 3500, whatever is in view.
                expected = (diodeAt(line.XData) - 3500) * view.LaneSpacing / 6000 + view.StackTick(3);
                testCase.verifyEqual(line.YData, expected, 'AbsTol', 1e-9, ...
                    sprintf('The photodiode is not on its axis at scroll %.1f.', position));
            end
        end

        function zeroFitsItsOwnRange(testCase)
            testCase.pinSettings(0, false);
            eeg = recording({'Fz', 'Cz', 'Photodiode'});
            [view, fig] = testCase.stackedView(eeg);
            closeFig = onCleanup(@() delete(fig));
            show(view, 0, 0);

            y = view.Lines(3).YData;
            testCase.verifyEqual(max(y) - min(y), 0.9 * view.LaneSpacing, 'RelTol', 1e-9);
            testCase.verifyEqual((max(y) + min(y)) / 2, view.StackTick(3), 'AbsTol', 1e-9 * view.LaneSpacing);
        end

        function onlyAChannelCalledPhotodiode(testCase)
            testCase.pinSettings(0, true);
            eeg = recording({'Fz', 'photodiode', 'Photodiode2'});
            [view, fig] = testCase.stackedView(eeg);
            closeFig = onCleanup(@() delete(fig));
            testCase.verifyEqual(view.PhotodiodeColumns, [false, true, false]);
        end

        function aPhotodiodeAloneIsDrawnInItsOwnUnits(testCase)
            testCase.pinSettings(10000, true);
            eeg = recording({'Photodiode'});
            fig = uifigure('Visible', 'off', 'Position', [100 100 900 500]);
            closeFig = onCleanup(@() delete(fig));
            tab = uitab(uitabgroup(fig, 'Position', [0 0 900 500]));
            view = SignalView(tab, eeg.times, eeg, "LineSpec", 'b-', "MmPerSec", 25, ...
                "ShowAxisTicks", true, "YLimMode", "fixed");
            view.ScaleSlider.Value = 4;
            show(view, 0.9, 0.5);

            line = view.Lines(1);
            testCase.verifyEqual(line.YData, diodeAt(line.XData), 'AbsTol', 1e-9);
            testCase.verifyEqual(view.Axes.YLim, 3500 + [-5000, 5000], 'AbsTol', 1e-9);
        end

        function theOverlaidPhotodiodeLinesUp(testCase)
            testCase.pinSettings(6000, true);
            eeg = recording({'Fz', 'Cz', 'Photodiode'});
            [view, fig] = testCase.stackedView(eeg);
            closeFig = onCleanup(@() delete(fig));
            testCase.assertEmpty(view.addDataset(recording({'Fz', 'Cz', 'Photodiode'}, 'file', 'other')));
            view.ScaleSlider.Value = 2;
            show(view, 0.9, 0.4);

            ghosts = findobj(view.Axes, 'Tag', 'OverlayLine');
            ghost = ghosts([ghosts.UserData] == 3);
            testCase.assertNumElements(ghost, 1);
            % Its window is rounded outward, a sample more than this one's,
            % so both are held to the same axis rather than to each other.
            onAxis = @(t) (diodeAt(t) - 3500) * view.LaneSpacing / 6000 + view.StackTick(3);
            testCase.verifyEqual(ghost.YData, onAxis(ghost.XData), 'AbsTol', 1e-9);
            testCase.verifyEqual(view.Lines(3).YData, onAxis(view.Lines(3).XData), 'AbsTol', 1e-9);
        end
    end

    methods (Access = private)
        function pinSettings(testCase, range, viewBaseline)
        %PINSETTINGS  The settings these cases assume, in memory only, and
        %   put back afterwards.
            wasRange = AlakazamSettings.get('graphics', 'signalPlot', 'photodiodeRange');
            wasBaseline = AlakazamSettings.get('graphics', 'signalPlot', 'viewBaseline');
            testCase.addTeardown(@() AlakazamSettings.set('graphics', 'signalPlot', 'photodiodeRange', wasRange));
            testCase.addTeardown(@() AlakazamSettings.set('graphics', 'signalPlot', 'viewBaseline', wasBaseline));
            AlakazamSettings.set('graphics', 'signalPlot', 'photodiodeRange', range);
            AlakazamSettings.set('graphics', 'signalPlot', 'viewBaseline', viewBaseline);
        end

        function [view, fig] = stackedView(testCase, eeg)
        %STACKEDVIEW  A SignalView as AlakazamPlotter.plotContinuous builds one.
            fig = uifigure('Visible', 'off', 'Position', [100 100 900 500]);
            tab = uitab(uitabgroup(fig, 'Position', [0 0 900 500]));
            view = SignalView(tab, eeg.times, eeg, ...
                "ShowAxisTicks", true, "YLimMode", "fixed", "MmPerSec", 25, ...
                "AutoStackSignals", string({eeg.chanlocs.labels}));
            testCase.assertNotEmpty(view);
        end
    end
end

% ======================================================================= %
function eeg = recording(labels, varargin)
%RECORDING  8 s at 250 Hz: a 10 microvolt sine at the EEG channels, a
%   square wave between 2000 and 5000 at any channel whose name starts with
%   photodiode.
    p = inputParser;
    p.addParameter('file', 'fixture');
    p.parse(varargin{:});

    srate = 250;
    t = (0:8 * srate - 1) / srate;
    eeg = struct('srate', srate, 'nbchan', numel(labels), 'trials', 1, ...
        'pnts', numel(t), 'times', t, 'DataFormat', 'CONTINUOUS', 'DataType', 'TimeDomain', ...
        'chanlocs', struct('labels', labels), 'event', [], 'File', p.Results.file, 'id', 'Filter');
    eeg.data = zeros(numel(labels), numel(t));
    for c = 1:numel(labels)
        if startsWith(labels{c}, 'photodiode', 'IgnoreCase', true)
            eeg.data(c, :) = diodeAt(t);
        else
            eeg.data(c, :) = 10 * sin(2 * pi * 3 * t + c);
        end
    end
end

function v = diodeAt(t)
%DIODEAT  The photodiode at times T: 2000 dark, 5000 lit, 2 flashes a second.
    v = 2000 + 3000 * (mod(t, 0.5) < 0.25);
end

function show(view, zoom, position)
%SHOW  The view at ZOOM (0 the whole recording, 0.9 close enough to draw raw
%   samples) and scrolled to POSITION (0 the start, 1 the end).
    view.ZoomSlider.Value = zoom;
    view.ScrollSlider.Value = position;
    view.redraw();
end
