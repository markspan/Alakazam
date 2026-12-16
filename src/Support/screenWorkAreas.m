function areas = screenWorkAreas(screens, monitors)
%SCREENWORKAREAS  Each monitor's USABLE area, in MATLAB figure coordinates.
%   AREAS = screenWorkAreas() returns an N-by-4 matrix of
%   [left bottom width height], one row per monitor, in the same
%   bottom-left-origin coordinates a figure's Position uses. The primary
%   monitor is the first row.
%
%   AREAS = screenWorkAreas(SCREENS, MONITORS) converts given measurements
%   instead of asking the system, for tests: SCREENS is a struct array with
%   .bounds and .work ([X Y W H], .NET's top-left-origin physical pixels)
%   and .primary, MONITORS groot's MonitorPositions. A monitor layout, and
%   a display scale, are the inputs that cannot be arranged on the machine
%   running the suite.
%
%   BOUNDS ARE NOT THE USABLE AREA. groot's MonitorPositions reports the
%   full extent of each display, taskbar included, and MATLAB exposes no
%   work area of its own. A window placed against the bottom of those
%   bounds opens underneath the taskbar. Windows itself knows the
%   difference: System.Windows.Forms.Screen reports Bounds and WorkingArea
%   separately, and the second excludes the taskbar wherever it is.
%
%   BUT .NET AND MATLAB COUNT DIFFERENT PIXELS. With a display scale set
%   (150% is the default on many laptops) .NET reports physical pixels and
%   MATLAB places figures in scaled ones: the same laptop screen is 1920 x
%   1200 to .NET and 1280 x 800 to MATLAB. Its work area taken as it came,
%   1920 x 1128, told fitOnScreen the screen was 1128 high where MATLAB had
%   800, and a window fitted to that opened with its title bar above the
%   top of the screen. So only what .NET knows and MATLAB does not is taken
%   from it: how far the taskbar reaches in from each edge of its own
%   screen. That is scaled by the monitor's own factor (its .NET width over
%   its MATLAB width, per monitor, since a laptop and an external display
%   usually differ) and taken off MATLAB's own rectangle for that monitor.
%   .NET's and MATLAB's monitors are paired by their order from left to
%   right and top to bottom, which scaling does not change.
%
%   FALLS BACK RATHER THAN FAILING. Where .NET is unavailable (a non-
%   Windows platform, or an installation without it), or its monitors
%   cannot be paired with MATLAB's, this returns MonitorPositions with a
%   strip reserved at the bottom of each monitor. That reserve is a guess:
%   it costs a little usable height on a display with no taskbar, where not
%   guessing would leave a window sitting under one.
%
%   See also FITONSCREEN, CENTREDON.
    if nargin < 2
        monitors = get(groot, 'MonitorPositions');
    end
    if nargin < 1 || isempty(screens)
        screens = dotNetScreens();
    end
    areas = scaledWorkAreas(screens, monitors);
    if isempty(areas)
        areas = fallbackWorkAreas(monitors);
    end
end

% ======================================================================= %
function screens = dotNetScreens()
%DOTNETSCREENS  .NET's bounds and work areas, or [] when .NET cannot answer.
    screens = [];
    try
        NET.addAssembly('System.Windows.Forms');
        all = System.Windows.Forms.Screen.AllScreens;
        for k = 1:double(all.Length)
            b = all(k).Bounds;
            w = all(k).WorkingArea;
            screens(k).bounds = double([b.X b.Y b.Width b.Height]); %#ok<AGROW>
            screens(k).work = double([w.X w.Y w.Width w.Height]); %#ok<AGROW>
            screens(k).primary = logical(all(k).Primary); %#ok<AGROW>
        end
    catch
        screens = [];
    end
end

function areas = scaledWorkAreas(screens, monitors)
%SCALEDWORKAREAS  MATLAB's monitors less the taskbar .NET reports on each,
%   in MATLAB's pixels, primary first; [] when the two cannot be paired.
    areas = [];
    if isempty(screens) || isempty(monitors) || numel(screens) ~= size(monitors, 1)
        return;
    end
    bounds = vertcat(screens.bounds);
    % Left to right, then top to bottom: .NET's y grows downwards, MATLAB's
    % upwards, so MATLAB's tops are sorted descending.
    [~, netOrder] = sortrows([bounds(:, 1), bounds(:, 2)]);
    [~, matOrder] = sortrows([monitors(:, 1), -(monitors(:, 2) + monitors(:, 4))]);
    rows = zeros(numel(screens), 4);
    primary = false(numel(screens), 1);
    for k = 1:numel(screens)
        sc = screens(netOrder(k));
        m = monitors(matOrder(k), :);
        b = sc.bounds;
        w = sc.work;
        sx = b(3) / m(3);
        sy = b(4) / m(4);
        left = (w(1) - b(1)) / sx;
        right = ((b(1) + b(3)) - (w(1) + w(3))) / sx;
        top = (w(2) - b(2)) / sy;
        bottom = ((b(2) + b(4)) - (w(2) + w(4))) / sy;
        rows(k, :) = [m(1) + left, m(2) + bottom, m(3) - left - right, m(4) - top - bottom];
        primary(k) = sc.primary;
    end
    if ~any(primary)
        primary(1) = true;
    end
    areas = [rows(primary, :); rows(~primary, :)];
end

% ======================================================================= %
function areas = fallbackWorkAreas(monitors)
%FALLBACKWORKAREAS  MonitorPositions, with a taskbar-sized strip reserved.
    areas = monitors;
    if isempty(areas)
        areas = get(groot, 'ScreenSize');
    end
    if isempty(areas)
        areas = [1 1 1280 800];     % nothing to go on; a usable default
        return;
    end

    % Primary first, identified the way MATLAB documents it: the display
    % whose position starts at (1,1). Done before the reserve below moves
    % the bottom edge and makes that test untrue.
    isPrimary = areas(:, 1) == 1 & areas(:, 2) == 1;
    if ~any(isPrimary)
        isPrimary = false(size(areas, 1), 1);
        isPrimary(1) = true;
    end
    areas = [areas(isPrimary, :); areas(~isPrimary, :)];

    reserve = min(48, floor(areas(:, 4) * 0.1));
    areas(:, 2) = areas(:, 2) + reserve;
    areas(:, 4) = areas(:, 4) - reserve;
end
