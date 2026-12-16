classdef WindowPlacementTest < matlab.unittest.TestCase
%WINDOWPLACEMENTTEST  Windows open with their title bar on the screen: the
%   work areas in MATLAB's own (scaled) pixels (screenWorkAreas), and every
%   window Alakazam creates placed through fitOnScreen.
%
%   A display scale cannot be set on the machine running the suite, so the
%   work areas are given the measurements a scaled laptop reports.
%
%   Run with: runtests('tests/WindowPlacementTest.m').

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src', 'Support')));
        end
    end

    methods (Test)
        function aScaledLaptopIsMeasuredInMatlabsPixels(testCase)
            % 150%: .NET sees 1920 x 1200 with a 72-pixel taskbar, MATLAB 1280 x 800.
            screens = screen([0 0 1920 1200], [0 0 1920 1128], true);
            areas = screenWorkAreas(screens, [1 1 1280 800]);
            testCase.verifyEqual(areas, [1 49 1280 752]);
        end

        function eachMonitorHasItsOwnScale(testCase)
            % A laptop at 150% with an external display at 100% to its right,
            % their tops aligned; the taskbar on the laptop only.
            screens = [screen([0 0 1920 1200], [0 0 1920 1128], true), ...
                       screen([1920 0 2560 1440], [1920 0 2560 1440], false)];
            monitors = [1 1 1280 800; 1281 -639 2560 1440];
            areas = screenWorkAreas(screens, monitors);
            testCase.verifyEqual(areas, [1 49 1280 752; 1281 -639 2560 1440]);
        end

        function theMonitorsArePairedWhateverOrderTheyComeIn(testCase)
            screens = [screen([1920 0 2560 1440], [1920 0 2560 1440], false), ...
                       screen([0 0 1920 1200], [0 0 1920 1128], true)];
            monitors = [1281 -639 2560 1440; 1 1 1280 800];
            areas = screenWorkAreas(screens, monitors);
            testCase.verifyEqual(areas(1, :), [1 49 1280 752], 'The primary comes first.');
        end

        function aTaskbarOnTheLeftNarrowsTheArea(testCase)
            screens = screen([0 0 1920 1200], [72 0 1848 1200], true);
            areas = screenWorkAreas(screens, [1 1 1280 800]);
            testCase.verifyEqual(areas, [49 1 1232 800]);
        end

        function unpairableMonitorsFallBack(testCase)
            screens = screen([0 0 1920 1200], [0 0 1920 1128], true);
            areas = screenWorkAreas(screens, [1 1 1280 800; 1281 1 1280 800]);
            testCase.verifyEqual(size(areas), [2 4]);
            testCase.verifyLessThan(areas(1, 4), 800, 'A strip is kept for a taskbar.');
        end

        function aWindowFittedToALaptopKeepsItsTitleBar(testCase)
            areas = screenWorkAreas(screen([0 0 1920 1200], [0 0 1920 1128], true), [1 1 1280 800]);
            pos = fitOnScreen([100 100 1280 720], areas, 40);
            testCase.verifyLessThanOrEqual(pos(2) + pos(4) + 40, 49 + 752, ...
                'The window and its title bar end below the top of the work area.');
            testCase.verifyGreaterThanOrEqual(pos(2), 49, 'and above the taskbar.');
        end

        function everyWindowIsPlacedThroughFitOnScreen(testCase)
            % A window given a position of its own must have it through
            % fitOnScreen (or centredOn, which uses it), in the call or just
            % after it; otherwise a small or scaled screen can put its title
            % bar out of reach.
            root = fileparts(fileparts(mfilename('fullpath')));
            files = dir(fullfile(root, 'src', '**', '*.m'));
            offenders = {};
            for f = files'
                text = fileread(fullfile(f.folder, f.name));
                for start = strfind(text, 'uifigure(')
                    call = balancedCall(text, start + numel('uifigure'));
                    if ~contains(call, 'Position') || startsWith(strtrim(lineBefore(text, start)), '%')
                        continue;
                    end
                    after = text(start:min(end, start + numel(call) + 600));
                    if ~any(cellfun(@(h) contains(after, h), {'fitOnScreen(', 'centredOn(', 'anchoredPosition('}))
                        offenders{end + 1} = sprintf('%s (character %d)', f.name, start); %#ok<AGROW>
                    end
                end
            end
            testCase.verifyEmpty(offenders, ['These windows set a position without fitOnScreen: ' ...
                strjoin(offenders, ', ')]);
        end
    end
end

% ======================================================================= %
function s = screen(bounds, work, primary)
    s = struct('bounds', bounds, 'work', work, 'primary', primary);
end

function call = balancedCall(text, openIdx)
%BALANCEDCALL  The text from the '(' at OPENIDX to its matching ')'.
    depth = 0;
    for k = openIdx:numel(text)
        if text(k) == '('
            depth = depth + 1;
        elseif text(k) == ')'
            depth = depth - 1;
            if depth == 0
                call = text(openIdx:k);
                return;
            end
        end
    end
    call = text(openIdx:end);
end

function line = lineBefore(text, idx)
    lineStart = find(text(1:idx) == newline, 1, 'last');
    if isempty(lineStart), lineStart = 0; end
    line = text(lineStart + 1:idx);
end
