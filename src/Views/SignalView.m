classdef SignalView < AlakazamView
%SIGNALVIEW  Fast scrolling view of a continuous multichannel signal.
%
%   SignalView draws a continuous EEGLAB dataset into a scrollable, zoomable
%   axes with scroll / zoom / scale sliders and mouse-wheel scrolling
%   (channel stacking, fixed or dynamic y-limits, and event / area overlays
%   taken from the EEG structure), plus a vertical scrollbar that pages
%   through the channels once there are more than fit legibly at once,
%   driving the decimation from a precomputed
%   MinMaxPyramid, so each redraw costs O(pixels) instead of O(visible
%   samples). This is what lets long recordings scroll and zoom without lag.
%
%   Construction (name-value options via an arguments block):
%     SignalView(parent, times, eeg)
%     SignalView(parent, times, eeg, "YLimMode", "fixed", "MmPerSec", 25, ...)
%
%   The dataset is EEGLAB-oriented (channels x samples); times is the sample
%   time vector. Sampling is assumed uniform (as it is for EEGLAB continuous
%   data). Overlays are read from eeg.event when present.
%
%   Zoomed in until every sample has two pixels or more to itself (fewer
%   samples in view than half the axes' width), each sample is marked with
%   a small filled circle in its line's colour.
%
%   ANOTHER RECORDING CAN BE DRAWN UNDERNEATH (addDataset), to compare the
%   same stretch before and after a step: each of its channels in the lane
%   of the channel with the same name, at the same magnification, as a grey
%   "ghost" whose strength the Overlay opacity slider sets (the channels
%   themselves are already coloured). Its own time axis is used, so a
%   resampled recording lines up. Difference draws, in each lane, this
%   recording minus the other, from the raw samples of the visible window;
%   zoomed out too far to do that quickly, it asks to be zoomed in. One
%   recording is overlaid at a time; Remove overlay takes it off.
%
%   VIEW-ON-SCREEN BASELINE (graphics > signalPlot > viewBaseline, on by
%   default). Each stacked channel starts at its label on the left: its
%   value at the left edge of the view (the median of the raw samples the
%   first pixel covers, one sample when zoomed in) is taken off before it is
%   drawn, so slow drifts and DC offsets do not carry the traces across the
%   screen as the view is zoomed and scrolled. Off, a channel is centred on
%   its lane by its median over the whole recording. Either way the centre
%   is taken off before the magnification, which used to scale the signal
%   but not its offset and so moved a channel with a DC level off its lane.
%   The overlaid recording and the difference are centred the same way,
%   each from its own samples.
%
%   A CHANNEL CALLED PHOTODIODE (any case) KEEPS ITS OWN AXIS. Its signal
%   is in arbitrary units, often thousands of times an EEG channel's, and
%   the question it answers (is the flicker there, did the screen change)
%   does not change with the EEG's magnification. Its row spans
%   graphics > signalPlot > photodiodeRange of its own units, centred on
%   the middle of its range over the whole recording; 0 fits that range
%   (0.1st to 99.9th percentile) into 90% of the row. The mag slider and
%   the view-on-screen baseline leave it alone, so its axis is the same
%   wherever the view is. Drawn alone, unstacked, it is drawn in its own
%   units at a magnification of 1, and a range other than 0 sets the
%   y-limits. The overlaid recording's photodiode uses the same axis, so
%   the two line up; the difference keeps the scale, centred as any other.
%
%   Style follows the project standard: UpperCamelCase class and properties,
%   lowerCamelCase methods, double quotes except where a char array is required
%   by a graphics API (HG property names in some legacy calls, cursor/label).
%
%   See also MINMAXPYRAMID, ALAKAZAMPLOTTER.

    properties
    end

    properties (SetAccess = private)
        Parent          % figure or container the view is drawn into
        Grid            % 4x1 uigridlayout: axes | zoom row | pan row | mag row
        Axes            % axes the signal is drawn in
        Lines           % 1 x nchan array of line handles (one per channel)
        ScrollSlider    % uislider, horizontal position (pan)
        ZoomSlider      % uislider, time span shown (zoom)
        ScaleSlider     % uislider, amplitude gain (magnify y)
        ChannelSlider   % uislider (vertical), pages through channels when
                        % there are more than MaxVisibleChannels; empty otherwise
        PanLabel        % uilabel, "pan" label left of the scroll slider
        ZoomLabel       % uilabel, "zoom" label left of the zoom slider
        MagLabel        % uilabel, "mag" label left of the scale slider
        ScrollStep = 0.01 % wheel-scroll step, as a fraction of the slider's
                          % range (uislider has no SliderStep/major-step
                          % concept the way a classic uicontrol slider did;
                          % updateScrollStep keeps this sized to the visible
                          % window fraction instead)

        Pyramid         % MinMaxPyramid over the signal, the decimation engine
        Time            % NumSamples x 1 double, sample times
        Y               % NumSamples x nchan double, signal (columns are channels)
        NumSamples      % double
        Period          % double, sample period (seconds)

        Options         % struct of resolved name-value options
        StackOffset     % 1 x nchan, vertical offset per channel (stacking)
        StackTick       % 1 x nchan, y-tick position per channel
        RecordingCentre % 1 x nchan, each channel's median over the whole recording (0 unstacked)
        LaneSpacing = 0 % double, per-channel lane height in stacked mode
        ChannelScroll = false % logical, whether the channel scrollbar is active
        FixedYLim       % 1 x 2, y-limits used in "fixed" mode
        Overlay         % struct of parsed event / area overlay data

        AxWidthPx = 100 % axes width in pixels, refreshed every redraw
        AxWidthCm = 100 % axes width in centimetres, refreshed every redraw
        ScreenColumns = 0 % width of the widest monitor in pixels: the least
                          % resolution a redraw decimates to (see redraw)
        ZoomDecay       % double, maps the zoom slider to a visible sample count
        MmPerSecDone = false % whether the initial mmPerSec zoom has been applied

        OwnFile = ''            % EEG.File of the dataset drawn, when it has one
        ChannelLabels = {}      % 1 x nchan, its channel labels
        OverlaidDataset = []    % the recording drawn underneath (see addDataset), or []
        OverlayOpacity = 0.5    % how dark the overlaid recording is drawn, 0.1 to 1
        DifferenceOn = false    % drawing this recording minus the overlaid one?
        OverlayRow              % uigridlayout: the overlay's controls, row 5
        OverlayNameLabel        % uilabel, which recording is overlaid
        OpacitySlider           % uislider, OverlayOpacity
        DifferenceButton        % state uibutton
        RemoveButton            % uibutton
        DifferenceNote          % text in the axes: zoom in to see the difference
        ScaleAxes               % uiaxes left of the channel labels, holding the scale bar
        ScaleBar                % line: the scale bar, an I of ScaleMicrovolts
        ScaleText               % text above it: how many microvolts it stands for
        ScaleMicrovolts = NaN   % what the scale bar stands for, in microvolts
        PhotodiodeColumns       % 1 x nchan logical: the channels called Photodiode
        PhotodiodeSpan          % 2 x nchan: each photodiode's 0.1st and 99.9th
                                % percentile over the recording (NaN elsewhere)
    end

    properties (Access = private)
        Paths                   % containers.Map: dataset file -> its tree path (cellstr)
    end

    properties (Constant, Access = private)
        LabelWidthPx = 40  % slider row's label column width, pixels
        SliderRowPx  = 24  % each slider row's height, pixels
        MaxVisibleChannels = 80 % above this many channels a vertical scrollbar
                                % pages through them, showing this many at a time
        ChannelSliderPx = 18    % width of that scrollbar's column, pixels
        StepButtonPx = 16       % width of the pan step buttons, pixels
        ScaleColumnPx = 46      % width of the scale bar's column, left of the labels
        ScaleShareMax = 0.1     % the scale bar's longest, as a share of the plot's height
        % Above this many samples x channels in view, the difference is not
        % worked out (about 150 MB of doubles, and a second's work on every
        % slider move): the window has to be narrowed first.
        MaxDifferenceElements = 2e7
    end

    methods
        function this = SignalView(parent, times, eeg, opts)
        %SIGNALVIEW  Build the view for one continuous dataset.
            arguments
                parent
                times double
                eeg struct
                opts.LineSpec (1,:) char = '-'
                opts.ShowAxisTicks (1,1) logical = true
                opts.YLimMode (1,1) string = "fixed"
                opts.MmPerSec (1,1) double = 25
                opts.AutoStackSignals string = string.empty
                opts.MaxEvents (1,1) double = 100
                opts.MaxAreas (1,1) double = 20
                opts.EventStyleFcn = function_handle.empty
                opts.FitWholeRecording (1,1) logical = false
            end
            this.Parent  = parent;
            this.Options = opts;
            this.Paths   = containers.Map('KeyType', 'char', 'ValueType', 'any');
            if isfield(eeg, 'File') && ~isempty(eeg.File)
                this.OwnFile = char(string(eeg.File));
            end
            this.ChannelLabels = channelLabelsOf(eeg, opts.AutoStackSignals);

            % Orient the signal as samples x channels (EEG.data is channels x
            % samples) and keep the matching time vector.
            y = double(eeg.data);
            if size(y, 1) ~= numel(times)
                y = y.';
            end
            this.Y          = y;
            this.Time       = times(:);
            this.NumSamples = size(y, 1);
            this.Period     = median(diff(this.Time), "omitnan");
            this.ZoomDecay  = -log(this.NumSamples / 7); % zoom 0 -> N, zoom 1 -> ~7
            [this.PhotodiodeColumns, this.PhotodiodeSpan] = photodiodeSpans(this.ChannelLabels, y);

            % Decimation engine and overlay data.
            this.Pyramid = MinMaxPyramid(this.Y);
            this.ScreenColumns = widestScreen();
            this.Overlay = this.parseOverlays(eeg);

            this.buildGraphics(opts.LineSpec, eeg);

            % OPEN ON THE WHOLE RECORDING when asked. The zoom slider starts
            % at 0.5 and MmPerSec then sets a reading scale from it, which is
            % right for looking at an EEG and wrong for a preview whose job
            % is "is this detection sensible", where the first question is
            % always whether the marks are spread over the whole session or
            % bunched into one corner. MmPerSecDone is set alongside so the
            % deferred mmPerSec pass does not immediately zoom back in.
            if opts.FitWholeRecording
                this.ZoomSlider.Value = 0;
                this.MmPerSecDone = true;
            end

            this.computeStacking();
            this.redraw();
            % A first redraw happens before the grid has laid out the axes
            % to its real size (AxWidthPx/AxWidthCm read a placeholder), so
            % the initial mmPerSec zoom (applied inside redraw once a real
            % width is seen) is deferred to this second pass, after drawnow
            % lets layout settle.
            drawnow;
            this.redraw();
        end

        function stepTime(this, fraction)
        %STEPTIME  Move the window along by FRACTION of its own width.
        %   Negative goes back. Clamped at both ends, so pressing at the
        %   start of the recording does nothing rather than wrapping.
        %
        %   The arithmetic is the inverse of the window calculation in
        %   redraw: the scroll value runs 0 to 1 across (N - numPoints)
        %   samples, so moving by fraction*numPoints samples is that many
        %   over the same denominator.
            numPoints = max(2, round(this.NumSamples * exp(this.ZoomDecay * this.ZoomSlider.Value)));
            denominator = max(1, this.NumSamples - numPoints);

            wanted = this.ScrollSlider.Value + fraction * numPoints / denominator;
            this.ScrollSlider.Value = min(1, max(0, wanted));

            this.redraw();
        end

        function centreOnTime(this, t, maxSpanSeconds)
        %CENTREONTIME  Scroll so T sits in the middle, keeping the zoom.
        %   T is in the same unit as the time vector the view was given.
        %
        %   THE ZOOM IS THE READER'S, and jumping somewhere is not a reason
        %   to take it. Someone stepping through markers has usually just
        %   set the magnification they want to compare them at, and having
        %   it reset on every step makes the comparison impossible: the
        %   thing they were looking at changes size underneath them.
        %
        %   MAXSPANSECONDS, when given, is a ceiling and not a setting. It
        %   narrows the window only if it is currently WIDER than that,
        %   which is what makes the first jump useful: landing on one
        %   instant of an hour-long recording at full zoom shows a vertical
        %   line in a forest of them. Once the window is inside the ceiling
        %   this does nothing, so every later step keeps whatever the reader
        %   chose.
            if nargin >= 3 && isfinite(maxSpanSeconds) && maxSpanSeconds > 0
                current = max(2, round(this.NumSamples * exp(this.ZoomDecay * this.ZoomSlider.Value)));
                if current * this.Period > maxSpanSeconds
                    wanted = max(2, round(maxSpanSeconds / this.Period));
                    zoomValue = log(wanted / this.NumSamples) / this.ZoomDecay;
                    this.ZoomSlider.Value = min(1, max(0, zoomValue));
                    this.MmPerSecDone = true;   % do not let the initial zoom undo this
                end
            end

            numPoints = max(2, round(this.NumSamples * exp(this.ZoomDecay * this.ZoomSlider.Value)));

            % The time vector is uniform, so the index is arithmetic rather
            % than a search over a million samples.
            target = round((t - this.Time(1)) / this.Period) + 1;
            target = min(this.NumSamples, max(1, target));

            startIndex = target - floor(numPoints / 2);
            denominator = max(1, this.NumSamples - numPoints);
            this.ScrollSlider.Value = min(1, max(0, (startIndex - 1) / denominator));

            this.redraw();
        end

        function setOverlays(this, eeg)
        %SETOVERLAYS  Replace the event and area markers, keeping the view.
        %   The Photodiode dialog re-runs its detector on every keystroke,
        %   and only the marks change: the channel underneath is the same.
        %   Rebuilding the whole view each time would rebuild the min/max
        %   pyramid over the entire recording, and would throw away the
        %   user's scroll position and zoom in the middle of the very
        %   comparison they are making.
            this.Overlay = this.parseOverlays(eeg);
            this.redraw();
        end

        function redraw(this)
        %REDRAW  Redraw the visible window at the current scroll/zoom/scale.
        %   Reads about one min/max column per pixel from the pyramid (or the
        %   raw samples when the window already fits the axis), applies the
        %   amplitude gain and channel stacking, and refreshes the overlays.
            if isempty(this.Lines) || ~all(isgraphics(this.Lines))
                return;
            end

            % uiaxes.Position is always in pixels (no Units toggling needed,
            % unlike the classic axes/uipanel this replaced). Refreshed here
            % rather than from a SizeChangedFcn: a uigridlayout manages the
            % axes' size on its own, and this is cheap enough to redo on
            % every redraw (already called on every slider interaction).
            axPos = this.Axes.Position;
            this.AxWidthPx = max(1, round(axPos(3)));
            pxPerInch = get(0, "ScreenPixelsPerInch");
            this.AxWidthCm = this.AxWidthPx / pxPerInch * 2.54;

            % Apply the requested mmPerSec once, by converting it to a zoom
            % value -- but only once the grid has actually laid the axes out
            % to a real size (a first call, right after construction, still
            % sees the figure's placeholder pre-layout size).
            if ~this.MmPerSecDone && this.Options.MmPerSec > 0 && this.AxWidthPx > 1
                numPoints = this.AxWidthCm * 10 / (this.Options.MmPerSec * this.Period);
                zoomValue = log(numPoints / this.NumSamples) / this.ZoomDecay;
                this.ZoomSlider.Value = min(1, max(0, zoomValue));
                this.MmPerSecDone = true;
            end

            scrollValue = this.ScrollSlider.Value;
            zoomValue   = this.ZoomSlider.Value;
            scaleValue  = this.ScaleSlider.Value;

            % Visible sample window from scroll and zoom: zoom 0 shows all N,
            % zoom 1 shows about 7.
            numPoints  = max(2, round(this.NumSamples * exp(this.ZoomDecay * zoomValue)));
            startIndex = max(1, round((this.NumSamples - numPoints) * scrollValue + 1));
            endIndex   = min(this.NumSamples, startIndex + numPoints);

            % Decimate: raw samples when the window already fits the axis,
            % otherwise a min/max envelope of about one column per pixel.
            %
            % AT LEAST AS FINE AS THE WIDEST SCREEN, not only as the axes'
            % width as measured now. The measure can be stale: before the
            % grid has laid the axes out it is a placeholder, and a resized
            % window, a tab moved into the tile grid or undocked, changes the
            % width without a redraw. An envelope decimated for a narrower
            % axis than the one it is drawn in has buckets several pixels
            % wide, and a min/max line through such buckets is a sawtooth that
            % is not in the data; it went away at the next zoom, which
            % measured again. No axes is wider than the screen it is on.
            targetColumns = max([1, this.AxWidthPx, this.ScreenColumns]);
            if (endIndex - startIndex + 1) <= 2 * targetColumns
                idx  = (startIndex:endIndex)';
                xVis = this.Time(idx);
                yVis = this.Y(idx, :);
            else
                [sampleIdx, yEnv] = this.Pyramid.queryInterleaved(startIndex, endIndex, targetColumns);
                xVis = this.Time(sampleIdx);
                yVis = double(yEnv);
            end

            % Each channel about its centre, magnified, in its lane; a
            % photodiode on its own fixed axis (laneScale). Dynamic stacking
            % works out its offsets from what is in view already.
            if strcmp(this.Options.YLimMode, "dynamic") && ~isempty(this.Options.AutoStackSignals)
                yVis = yVis * scaleValue;
                [this.StackTick, this.StackOffset] = this.autoStack(yVis);
                this.applyStackTicks();
                yVis = yVis + this.StackOffset;
            else
                centre = this.channelCentres(this.Y, startIndex, endIndex, targetColumns, ...
                    this.RecordingCentre);
                [gain, centre] = this.laneScale(1:size(yVis, 2), scaleValue, centre, true);
                yVis = (yVis - centre) .* gain + this.StackTick;
            end

            % Push data into the existing line objects (no re-creation).
            set(this.Lines, "XData", xVis);
            for c = 1:size(yVis, 2)
                set(this.Lines(c), "YData", yVis(:, c));
            end
            % Zoomed in until every sample has two pixels or more to itself,
            % each sample is marked, so it shows where the signal was measured
            % and where the line only joins the dots.
            this.markSamples(this.Lines, (endIndex - startIndex + 1) < this.AxWidthPx / 2);

            startTime = xVis(1);
            endTime   = xVis(end);
            if endTime > startTime
                set(this.Axes, "XLim", [startTime, endTime]);
            end
            this.applyYLim(yVis);
            this.updateScaleBar();
            this.updateScrollStep(numPoints);
            this.drawOverlaid(startIndex, endIndex, targetColumns, scaleValue, xVis);
            this.drawOverlays(startTime, endTime);
        end

        function problem = addDataset(this, eeg, path)
        %ADDDATASET  Draw another continuous recording underneath this one.
        %   PROBLEM = addDataset(THIS, EEG, PATH) returns '' once EEG is drawn,
        %   or leaves the view as it is and returns why not: no channel or
        %   time in common (datasetOverlayProblem), or it is this recording or
        %   the one already overlaid. An earlier overlay is replaced. PATH,
        %   optional, is EEG's place in the tree (a cellstr of labels), which
        %   names it (see setDatasetPath).
            file = char(string(fieldOr(eeg, 'File', '')));
            if ~isempty(file) && strcmp(file, this.OwnFile)
                problem = 'It is this plot''s own dataset.';
                return;
            end
            if ~isempty(this.OverlaidDataset) && ~isempty(file) ...
                    && strcmp(file, this.OverlaidDataset.file)
                problem = 'It is already on this plot.';
                return;
            end
            labels = channelLabelsOf(eeg, string.empty);
            times = double(eeg.times(:));
            problem = datasetOverlayProblem(this.ChannelLabels, this.Time, labels, times, 's');
            if ~isempty(problem)
                return;
            end

            y = double(eeg.data);
            if size(y, 1) ~= numel(times)
                y = y.';
            end
            % Only the channels this plot has a lane for are kept.
            matched = zeros(1, 0);
            columns = zeros(1, 0);
            for c = 1:numel(this.ChannelLabels)
                k = find(strcmpi(strtrim(labels), strtrim(this.ChannelLabels{c})), 1);
                if ~isempty(k)
                    matched(end + 1) = c;   %#ok<AGROW>
                    columns(end + 1) = k;   %#ok<AGROW>
                end
            end
            y = y(:, columns);

            this.removeOverlayLines();
            lines = gobjects(1, numel(matched));
            for j = 1:numel(matched)
                lines(j) = line(this.Axes, nan, nan, "Color", this.ghostColour(), ...
                    "LineWidth", 0.5, "Tag", "OverlayLine", "UserData", matched(j), ...
                    "HitTest", "off", "PickableParts", "none");
            end
            uistack(lines, "bottom");   % underneath this recording's own lines
            this.OverlaidDataset = struct('file', file, ...
                'id', char(string(fieldOr(eeg, 'id', ''))), ...
                'time', times, 'Y', y, 'period', median(diff(times), "omitnan"), ...
                'pyramid', MinMaxPyramid(y), 'matched', matched, 'lines', lines, ...
                'n', size(y, 1));
            if nargin >= 3 && ~isempty(path) && ~isempty(file)
                this.Paths(file) = cellstr(string(path));
            end
            this.DifferenceOn = false;
            this.showOverlayRow();
            this.redraw();
        end

        function setDatasetPath(this, file, path)
        %SETDATASETPATH  Name FILE, this recording or the overlaid one, by
        %   PATH, its place in the tree.
            this.Paths(char(string(file))) = cellstr(string(path));
            this.updateOverlayName();
        end

        function removeOverlays(this)
        %REMOVEOVERLAYS  Take the overlaid recording off; this one is redrawn
        %   as it was.
            this.removeOverlayLines();
            this.OverlaidDataset = [];
            this.DifferenceOn = false;
            this.Grid.RowHeight{5} = 0;
            if ~isempty(this.OverlayRow) && isvalid(this.OverlayRow)
                delete(this.OverlayRow);
            end
            this.OverlayRow = [];
            this.notifyActivated();
            this.redraw();
        end

        function setOverlayOpacity(this, value)
        %SETOVERLAYOPACITY  How dark the overlaid recording is drawn (0.1 to 1).
            this.OverlayOpacity = min(1, max(0.1, value));
            if ~isempty(this.OverlaidDataset)
                lines = this.OverlaidDataset.lines;
                set(lines, "Color", this.ghostColour());
                marked = arrayfun(@(h) ~strcmp(h.Marker, 'none'), lines);
                set(lines(marked), "MarkerFaceColor", this.ghostColour());
            end
        end

        function setDifference(this, on)
        %SETDIFFERENCE  Draw this recording minus the overlaid one, or both.
            this.DifferenceOn = logical(on) && ~isempty(this.OverlaidDataset);
            if ~isempty(this.DifferenceButton) && isvalid(this.DifferenceButton)
                this.DifferenceButton.Value = this.DifferenceOn;
            end
            this.updateOverlayName();
            this.notifyActivated();
            this.redraw();
        end

        function onWheel(this, callbackData)
        %ONWHEEL  Scroll horizontally with the mouse wheel.
        %   Public (not the private helper it used to be): every open
        %   dataset is now a uitab on one shared uifigure, so wheel events
        %   are dispatched centrally by Alakazam.dispatchWheel, which looks
        %   up the SignalView for the currently selected tab and calls this
        %   directly, rather than each view wiring its own
        %   fig.WindowScrollWheelFcn (see buildGraphics).
            limits = this.ScrollSlider.Limits;
            val = this.ScrollSlider.Value + callbackData.VerticalScrollCount * this.ScrollStep;
            val = min(limits(2), max(limits(1), val));
            this.ScrollSlider.Value = val;
            this.redraw();
            this.notifyActivated();
        end

    end

    methods (Access = private)
        function buildGraphics(this, lineSpec, eeg)
        %BUILDGRAPHICS  Create the grid, axes, per-channel lines and sliders.
            % Wheel scrolling is wired by the shared Alakazam-level dispatcher
            % (Alakazam.dispatchWheel), not here: every open dataset is now a
            % uitab on one shared uifigure, so a per-view
            % fig.WindowScrollWheelFcn would be overwritten by whichever
            % SignalView was constructed last, breaking wheel-scroll on every
            % other open tab.

            % Row 1 (the axes) gets the remaining space; rows 2-4 are the
            % zoom/pan/mag slider rows, matching the old bottom-up ordering
            % (uipanel's own Position, normalized with y growing upward, put
            % zoom first, then pan, then mag, with the axes above them all).
            % Column 2 (row 1 only) holds the vertical channel scrollbar when
            % there are more channels than fit legibly at once; its width
            % collapses to 0 otherwise, so the layout is unchanged in the
            % common case.
            nchan = size(this.Y, 2);
            stacked = ~isempty(this.Options.AutoStackSignals) && strcmp(this.Options.YLimMode, "fixed");
            this.ChannelScroll = stacked && nchan > this.MaxVisibleChannels;
            channelSliderCol = 0;
            if this.ChannelScroll
                channelSliderCol = this.ChannelSliderPx;
            end
            % Row 5 holds an overlaid recording's controls, and has no height
            % until there is one (see addDataset).
            this.Grid = uigridlayout(this.Parent, [5 2], ...
                "RowHeight", {'1x', this.SliderRowPx, this.SliderRowPx, this.SliderRowPx, 0}, ...
                "ColumnWidth", {'1x', channelSliderCol}, ...
                "Padding", [2 2 2 2], "RowSpacing", 2, "ColumnSpacing", 2);
            % The plot and, left of its channel labels, the scale bar
            % (updateScaleBar), side by side in row 1.
            plotGrid = uigridlayout(this.Grid, [1 2], ...
                "ColumnWidth", {this.ScaleColumnPx, '1x'}, ...
                "Padding", [0 0 0 0], "ColumnSpacing", 0);
            plotGrid.Layout.Row = 1;
            plotGrid.Layout.Column = 1;
            this.ScaleAxes = uiaxes(plotGrid, "Visible", "off", "XLim", [0 1], "YLim", [0 1], ...
                "PickableParts", "none", "HitTest", "off");
            this.ScaleAxes.Layout.Column = 1;
            this.ScaleAxes.Toolbar.Visible = "off";
            disableDefaultInteractivity(this.ScaleAxes);
            this.ScaleBar = line(this.ScaleAxes, nan, nan, "Color", [0.15 0.15 0.15], ...
                "LineWidth", 1.2, "Clipping", "off", "Tag", "ScaleBar");
            this.ScaleText = text(this.ScaleAxes, 0.5, 0, "", "FontSize", 8, ...
                "HorizontalAlignment", "center", "VerticalAlignment", "bottom", ...
                "Clipping", "off", "Tag", "ScaleText");
            this.Axes = uiaxes(plotGrid, "TickLabelInterpreter", "none");
            this.Axes.Layout.Row = 1;
            this.Axes.Layout.Column = 2;
            % Custom wheel scrolling needs uiaxes' own built-in scroll/drag
            % interactions disabled so they do not fight it.
            disableDefaultInteractivity(this.Axes);
            this.Axes.ButtonDownFcn = @(~, ~) this.notifyActivated();

            % Vertical channel scrollbar (only when there are too many channels
            % to read at once). Value 1 = top of the stack, 0 = bottom; it just
            % pans the y-limit window over the fixed stack (see onChannelScroll
            % / channelWindowYLim), leaving the stacking itself untouched.
            if this.ChannelScroll
                this.ChannelSlider = uislider(this.Grid, "Orientation", "vertical", ...
                    "Limits", [0, 1], "Value", 1, "MajorTicks", [], "MinorTicks", [], ...
                    "Tooltip", "Scroll through channels", ...
                    "ValueChangingFcn", @(src, e) this.onChannelScrollChanging(src, e), ...
                    "ValueChangedFcn", @(~, ~) this.onChannelScroll());
                this.ChannelSlider.Layout.Row = 1;
                this.ChannelSlider.Layout.Column = 2;
            end

            nchan = size(this.Y, 2);
            this.Lines = gobjects(1, nchan);
            hold(this.Axes, "on");
            for c = 1:nchan
                this.Lines(c) = plot(this.Axes, nan, nan, lineSpec);
            end
            hold(this.Axes, "off");
            this.Axes.XAxis.Exponent = 0;
            this.Axes.YAxis.Exponent = 0;

            [this.ZoomLabel, this.ZoomSlider]   = this.makeSliderRow(2, 0, 1, 0.5, "Zoom the time axis");
            [this.PanLabel, this.ScrollSlider]  = this.makePanRow(3);
            [this.MagLabel, this.ScaleSlider]   = this.makeSliderRow(4, 0.001, 100, 1, "Magnify the y-axis");
            this.ZoomLabel.Text = "zoom";
            this.PanLabel.Text  = "pan";
            this.MagLabel.Text  = "mag";

            this.applyAxisLabels(eeg);
        end

        function [lbl, s] = makePanRow(this, row)
        %MAKEPANROW  The pan slider, with a step button either side.
        %
        %   A SLIDER ALONE CANNOT BE AIMED. Its whole travel is the whole
        %   recording, so on an hour of data one pixel of slider is several
        %   seconds and there is no way to nudge it: you overshoot, come
        %   back, overshoot again. The buttons give it the one thing it
        %   lacks, a repeatable step.
        %
        %   THE STEP IS A FRACTION OF THE VISIBLE WINDOW, not a fixed
        %   number of seconds, and that is what makes one pair of buttons
        %   enough for both jobs. Zoomed out they page through the
        %   recording; zoomed into a couple of hundred milliseconds the same
        %   press moves a couple of hundred milliseconds. Precision comes
        %   from the zoom the reader has already set, so there is no need
        %   for a coarse pair and a fine pair.
        %
        %   THREE QUARTERS RATHER THAN A WHOLE ONE, so a quarter of what was
        %   on screen is still there afterwards. Stepping by a full window
        %   leaves nothing in common between one view and the next, which is
        %   how you lose your place in a signal that looks alike everywhere.
            % No column spacing: the buttons sit tight against the slider
            % they drive, so they read as its ends rather than as separate
            % controls parked beside it.
            row2 = uigridlayout(this.Grid, [1 4], ...
                "ColumnWidth", {this.LabelWidthPx, this.StepButtonPx, '1x', this.StepButtonPx}, ...
                "Padding", [0 0 0 0], "ColumnSpacing", 0);
            row2.Layout.Row = row;
            row2.Layout.Column = [1, 2];

            lbl = uilabel(row2, "HorizontalAlignment", "right", "FontSize", 8);
            lbl.Layout.Column = 1;

            this.makeStepButton(row2, 2, "<", "Back three quarters of a window", -0.75);

            s = uislider(row2, "Limits", [0, 1], "Value", 0, ...
                "MajorTicks", [], "MinorTicks", [], ...
                "Tooltip", "Pan the signal in time", ...
                "ValueChangingFcn", @(src, e) this.onSliderChanging(src, e), ...
                "ValueChangedFcn", @(~, ~) this.redraw());
            s.Layout.Column = 3;

            this.makeStepButton(row2, 4, ">", "On three quarters of a window", +0.75);
        end

        function makeStepButton(this, parent, column, text, tip, fraction)
        %MAKESTEPBUTTON  One square step button, centred in its cell.
        %   A child of a uigridlayout is stretched to fill its cell, and the
        %   slider rows are taller than the button is wide, so a button put
        %   straight into one comes out as an upright rectangle. The spacer
        %   rows above and below hold it to its own width and centre it on
        %   the slider track beside it.
            holder = uigridlayout(parent, [3 1], ...
                "RowHeight", {'1x', this.StepButtonPx, '1x'}, ...
                "Padding", [0 0 0 0], "RowSpacing", 0);
            holder.Layout.Column = column;

            button = uibutton(holder, "Text", text, "FontSize", 8, ...
                "Tooltip", tip, ...
                "ButtonPushedFcn", @(~, ~) this.stepTime(fraction));
            button.Layout.Row = 2;
        end

        function [lbl, s] = makeSliderRow(this, row, lo, hi, val, tip)
        %MAKESLIDERROW  One grid row: a label plus a slider that redraws
        %   while dragging (ValueChangingFcn) and on release (ValueChangedFcn).
            % The same four columns the pan row uses, with the two button
            % cells left empty: the three slider tracks then start and end
            % at the same x, which they did not once one row had buttons in
            % it and the others did not.
            row2 = uigridlayout(this.Grid, [1 4], ...
                "ColumnWidth", {this.LabelWidthPx, this.StepButtonPx, '1x', this.StepButtonPx}, ...
                "Padding", [0 0 0 0], "ColumnSpacing", 0);
            row2.Layout.Row = row;
            row2.Layout.Column = [1, 2]; % full width, under both the axes and the channel scrollbar
            lbl = uilabel(row2, "HorizontalAlignment", "right", "FontSize", 8);
            lbl.Layout.Column = 1;
            s = uislider(row2, "Limits", [lo, hi], "Value", val, ...
                "MajorTicks", [], "MinorTicks", [], "Tooltip", tip, ...
                "ValueChangingFcn", @(src, e) this.onSliderChanging(src, e), ...
                "ValueChangedFcn", @(~, ~) this.redraw());
            s.Layout.Column = 3;
        end

        function onSliderChanging(this, src, event)
        %ONSLIDERCHANGING  Live-drag redraw: sync the slider's own Value to
        %   the in-progress value (uislider does not update it until the
        %   drag ends) before reusing the same redraw() the rest of the view
        %   already relies on.
            src.Value = event.Value;
            this.redraw();
            this.notifyActivated();
        end

        function onChannelScrollChanging(this, src, event)
        %ONCHANNELSCROLLCHANGING  Live-drag of the channel scrollbar. Only the
        %   y-limit window moves, so this repositions it directly rather than
        %   going through the full redraw() the time sliders use.
            src.Value = event.Value;
            this.onChannelScroll();
        end

        function onChannelScroll(this)
        %ONCHANNELSCROLL  Slide the visible y-window over the channel stack.
            yl = this.channelWindowYLim();
            if all(isfinite(yl)) && yl(2) > yl(1)
                set(this.Axes, "YLim", yl);
            end
            this.updateScaleBar();
            this.notifyActivated();
        end

        function yl = channelWindowYLim(this)
        %CHANNELWINDOWYLIM  Y-limits showing MaxVisibleChannels lanes, panned by
        %   the vertical scrollbar (Value 1 = top of the stack, 0 = bottom).
            tick = this.StackTick;
            spacing = this.LaneSpacing;
            fullHi = max(tick) + spacing / 2;
            fullLo = min(tick) - spacing / 2;
            windowHeight = this.MaxVisibleChannels * spacing;
            travel = max(0, (fullHi - fullLo) - windowHeight);
            s = this.ChannelSlider.Value;
            winHi = fullLo + windowHeight + s * travel;
            winLo = winHi - windowHeight;
            % A small margin, same idea as computeStacking's own FixedYLim
            % margin: without it, the window fits the visible lanes exactly,
            % so an event label anchored to the bottom (drawPointEvents) lands
            % right on top of the lowest visible channel's own trace instead
            % of in a clear gap below it -- easy to miss on a montage with
            % more than MaxVisibleChannels channels (this path is only taken
            % once channel scrolling kicks in).
            margin = windowHeight / 50;
            yl = [winLo - margin, winHi + margin];
        end

        function applyAxisLabels(this, eeg)
        %APPLYAXISLABELS  Set axis ticks and labels per the ShowAxisTicks option.
            if ~this.Options.ShowAxisTicks
                set(this.Axes, "XTick", [], "YTick", []);
                return;
            end
            this.Axes.XLabel.String = "Time in s";
            this.Axes.TickLength = [0.001, 0.001];
            this.Axes.XMinorGrid = "on";
            if isempty(this.Options.AutoStackSignals)
                if isfield(eeg, "YLabel") && (ischar(eeg.YLabel) || isstring(eeg.YLabel))
                    this.Axes.YLabel.String = eeg.YLabel;
                else
                    this.Axes.YLabel.String = "Voltage in mV";
                end
            else
                this.Axes.YLabel.String = "Channel";
            end
        end

        function computeStacking(this)
        %COMPUTESTACKING  Fixed-mode channel offsets and y-limits (computed once).
            nchan = size(this.Y, 2);
            if ~isempty(this.Options.AutoStackSignals) && strcmp(this.Options.YLimMode, "fixed")
                [this.StackTick, this.StackOffset, spacing] = this.autoStackNoOverlap(this.Y);
                this.RecordingCentre = this.StackTick - this.StackOffset;   % each channel's median
                this.LaneSpacing = spacing;
                this.applyStackTicks();
                % Y-limits span the evenly spaced channel lanes (each baseline
                % +/- half a lane), NOT the full excursion of the largest
                % channel: a channel far bigger than the rest overflows its own
                % lane and is clipped at the axis edge, instead of the axis
                % growing to contain its whole swing and squashing every other
                % channel into a near-flat line bunched in the middle (see
                % autoStackNoOverlap). The mag slider scales the traces against
                % these fixed lanes, so turning it up clips the big channels more.
                lo = min(this.StackTick) - spacing / 2;
                hi = max(this.StackTick) + spacing / 2;
                margin = (hi - lo) / 50;
                this.FixedYLim = [lo - margin, hi + margin];
            else
                this.StackTick   = zeros(1, nchan);
                this.StackOffset = zeros(1, nchan);
                this.RecordingCentre = zeros(1, nchan);
                % Non-stacked (single-channel) view: fixed y-limits from the
                % whole-signal range, with a small margin. Nothing is clipped.
                yPos = this.Y + this.StackOffset;
                lo = min(yPos(:));
                hi = max(yPos(:));
                margin = (hi - lo) / 50;
                this.FixedYLim = [lo - margin, hi + margin];
            end
        end

        function centre = channelCentres(this, Y, i0, i1, targetColumns, fallback)
        %CHANNELCENTRES  What to take off each column of Y before it is drawn
        %   in its lane, for the window of samples I0 to I1.
        %   With the view-on-screen baseline (stacked channels, graphics >
        %   signalPlot > viewBaseline), its value at the left edge of the
        %   view, so the trace starts at its label: the median of the raw
        %   samples the first pixel column covers, one sample when zoomed in
        %   far enough to draw them all. Where those are all rejected (NaN),
        %   its first sample in the window that is not; a channel with none
        %   in view takes FALLBACK. Otherwise FALLBACK, the whole recording's
        %   median, so it is centred on its lane as it used to be.
            centre = reshape(double(fallback), 1, []);
            if isempty(centre)
                centre = zeros(1, size(Y, 2));
            end
            if isempty(this.Options.AutoStackSignals) ...
                    || ~AlakazamSettings.get('graphics', 'signalPlot', 'viewBaseline')
                return;
            end
            span = max(1, ceil((i1 - i0 + 1) / max(1, targetColumns)));
            first = double(Y(i0:min(i1, i0 + span - 1), :));
            atEdge = median(first, 1, 'omitnan');
            for c = find(~isfinite(atEdge))
                k = find(isfinite(Y(i0:i1, c)), 1);
                if ~isempty(k)
                    atEdge(c) = double(Y(i0 + k - 1, c));
                end
            end
            known = isfinite(atEdge);
            centre(known) = atEdge(known);
        end

        function [gain, centre] = laneScale(this, columns, scaleValue, centre, fixCentre)
        %LANESCALE  The magnification of each of this recording's channels
        %   COLUMNS, and what to take off them before it, given the mag
        %   slider's SCALEVALUE and the CENTRE worked out for them.
        %   Every channel gets SCALEVALUE and keeps its centre, except one
        %   called Photodiode, which keeps its own axis (see the class
        %   help): stacked, its row spans the photodiodeRange setting, or
        %   90% of the row its own range when that is 0, and with FIXCENTRE
        %   it is centred on the middle of its range over the recording
        %   (the difference passes false, as it has a centre of its own).
        %   Unstacked, it is drawn in its own units, a gain of 1.
            gain = repmat(scaleValue, 1, numel(columns));
            if isempty(this.PhotodiodeColumns)
                return;
            end
            isDiode = this.PhotodiodeColumns(columns);
            if ~any(isDiode)
                return;
            end
            stacked = ~isempty(this.Options.AutoStackSignals) && strcmp(this.Options.YLimMode, "fixed");
            if ~stacked
                gain(isDiode) = 1;
                return;
            end
            span = this.PhotodiodeSpan(:, columns(isDiode));
            range = photodiodeRangeSetting();
            if range > 0
                gain(isDiode) = this.LaneSpacing / range;
            else
                gain(isDiode) = 0.9 * this.LaneSpacing ./ (span(2, :) - span(1, :));
            end
            if fixCentre
                centre(isDiode) = mean(span, 1);
            end
        end

        function applyStackTicks(this)
        %APPLYSTACKTICKS  Label the y-axis with the (flipped) channel names.
            this.Axes.YTick = flip(this.StackTick);
            this.Axes.YTickLabel = flip(cellstr(this.Options.AutoStackSignals(:)));
            this.Axes.TickLabelInterpreter = "none";
        end

        function applyYLim(this, yVis)
        %APPLYYLIM  Fixed y-limits, or a padded data range in dynamic mode.
            if strcmp(this.Options.YLimMode, "fixed")
                % With more channels than fit legibly, show only a window of
                % them, positioned by the vertical channel scrollbar.
                if this.ChannelScroll
                    yl = this.channelWindowYLim();
                    if all(isfinite(yl)) && yl(2) > yl(1)
                        set(this.Axes, "YLim", yl);
                    end
                    return;
                end
                yl = this.FixedYLim;
                % A photodiode drawn alone, in its own units: the range in
                % the settings is its axis, about the middle of its signal.
                range = photodiodeRangeSetting();
                if isempty(this.Options.AutoStackSignals) && all(this.PhotodiodeColumns) && range > 0
                    middle = mean(mean(this.PhotodiodeSpan, 1));
                    yl = middle + [-1, 1] * range / 2;
                end
                if all(isfinite(yl)) && yl(2) > yl(1)
                    set(this.Axes, "YLim", yl);
                end
                return;
            end
            lo = min(yVis(:));
            hi = max(yVis(:));
            margin = (hi - lo) / 50;
            lo = lo - margin;
            hi = hi + margin;
            if nnz(this.StackTick) > 1
                lo = min([lo; this.StackTick(:)]);
                hi = max([hi; this.StackTick(:)]);
            end
            if isfinite(lo) && isfinite(hi) && hi > lo
                set(this.Axes, "YLim", [lo, hi]);
            end
        end

        function updateScaleBar(this)
        %UPDATESCALEBAR  The scale bar left of the channel labels: an I as long
        %   on screen as ScaleMicrovolts microvolts are in the plot at the
        %   current magnification, labelled with that value. The value is the
        %   largest 1, 2 or 5 x 10^k microvolts whose bar is no more than a
        %   tenth of the plot's height (scaleMicrovolts), so it follows the
        %   magnification. Drawn in pixels in its own axes, from the plot's
        %   own y-limits and height, so the two need not share a layout.
            if isempty(this.ScaleAxes) || ~isgraphics(this.ScaleAxes)
                return;
            end
            yl = this.Axes.YLim;
            gain = this.ScaleSlider.Value;
            if ~isempty(this.PhotodiodeColumns) && all(this.PhotodiodeColumns)
                % Nothing on the plot follows the mag slider: the bar
                % measures the photodiode's own fixed axis.
                gains = this.laneScale(1, gain, 0, false);
                gain = gains(1);
            end
            plotPx = this.Axes.InnerPosition(4);
            barPx = this.ScaleAxes.InnerPosition(4);
            if ~(diff(yl) > 0) || ~(gain > 0) || plotPx <= 1 || barPx <= 1
                set(this.ScaleBar, "XData", nan, "YData", nan);
                this.ScaleText.String = "";
                this.ScaleMicrovolts = NaN;
                return;
            end
            microvolts = SignalView.scaleMicrovolts(diff(yl) / gain, this.ScaleShareMax);
            lengthPx = microvolts * gain / diff(yl) * plotPx;
            this.ScaleAxes.YLim = [0, barPx];
            % Its foot level with the bottom of the plot, a few pixels up.
            bottom = max(0, this.Axes.InnerPosition(2) - this.ScaleAxes.InnerPosition(2)) + 4;
            top = bottom + lengthPx;
            cap = 0.18;
            set(this.ScaleBar, ...
                "XData", [0.5 - cap, 0.5 + cap, NaN, 0.5, 0.5, NaN, 0.5 - cap, 0.5 + cap], ...
                "YData", [bottom, bottom, NaN, bottom, top, NaN, top, top]);
            set(this.ScaleText, "Position", [0.5, top + 2, 0], ...
                "String", SignalView.scaleLabel(microvolts));
            this.ScaleMicrovolts = microvolts;
        end

        function updateScrollStep(this, numPoints)
        %UPDATESCROLLSTEP  Size the wheel-scroll step to the visible fraction
        %   (uislider has no SliderStep/major-step of its own -- see
        %   ScrollStep).
            if this.NumSamples <= numPoints
                this.ScrollStep = 0.1;
            else
                this.ScrollStep = max(1e-6, numPoints / (this.NumSamples - numPoints));
            end
        end

        function overlay = parseOverlays(~, eeg)
        %PARSEOVERLAYS  Extract point events and area events from eeg.event.
        %   Point events are those with duration < 1 and area events those
        %   with a longer duration. Missing fields degrade gracefully to
        %   empty overlays.
            overlay = struct( ...
                "EventTime", [], "EventLabel", string.empty, ...
                "AreaTime", [], "AreaDur", [], "AreaLabel", string.empty);

            if ~isfield(eeg, "event") || isempty(eeg.event)
                return;
            end
            try
                latency = [eeg.event.latency];
                dur = zeros(1, numel(eeg.event));
                if isfield(eeg.event, "duration")
                    filled = ~cellfun(@isempty, {eeg.event.duration});
                    dur(filled) = [eeg.event.duration];
                end
                types = string({eeg.event.type});

                isPoint = dur < 1;
                overlay.EventLabel = types(isPoint);
                overlay.EventTime  = eeg.times(max(1, round(latency(isPoint))));

                % A DURATION IS IN SAMPLES AND HAS TO BE CONVERTED INTO THE
                % UNIT OF THE TIME VECTOR, which is not necessarily seconds.
                % AreaTime is read straight out of eeg.times, so it carries
                % whatever unit that is: milliseconds for an EEGLAB
                % recording, which is what the application passes. Dividing
                % by the sampling rate gives seconds, and a band a thousand
                % times too narrow to see against a millisecond axis. Scaling
                % by the time step instead is right in either unit, since
                % that step IS one sample expressed in the axis's own terms.
                perSample = median(diff(eeg.times), "omitnan");
                if ~isfinite(perSample) || perSample <= 0
                    perSample = 1 / eeg.srate;
                end

                isArea = dur > 0;
                overlay.AreaLabel = types(isArea);
                overlay.AreaTime  = eeg.times(max(1, floor(latency(isArea))));
                overlay.AreaDur   = dur(isArea) * perSample;
            catch
                % Leave overlays empty if the event structure is malformed.
            end
        end

        function drawOverlaid(this, startIndex, endIndex, targetColumns, scale, xVis)
        %DRAWOVERLAID  The overlaid recording underneath, or the difference in
        %   place of this recording's own lines; nothing without an overlay.
            if isempty(this.OverlaidDataset)
                return;
            end
            if this.DifferenceOn
                set(this.OverlaidDataset.lines, "Visible", "off");
                this.drawDifference(startIndex, endIndex, targetColumns, scale, xVis);
            else
                this.showDifferenceNote(false);
                this.drawOverlayLines(xVis(1), xVis(end), targetColumns, scale);
            end
        end

        function drawOverlayLines(this, startTime, endTime, targetColumns, scale)
        %DRAWOVERLAYLINES  The overlaid recording's samples in the window
        %   [STARTTIME, ENDTIME], decimated through its own pyramid the way
        %   redraw decimates this one's, in the lanes of the same channels.
            o = this.OverlaidDataset;
            set(o.lines, "Visible", "on");
            i0 = max(1, floor((startTime - o.time(1)) / o.period) + 1);
            i1 = min(o.n, ceil((endTime - o.time(1)) / o.period) + 1);
            if i1 <= i0
                set(o.lines, "XData", nan, "YData", nan);   % outside its recording
                return;
            end
            if (i1 - i0 + 1) <= 2 * targetColumns
                idx = (i0:i1)';
                x = o.time(idx);
                y = o.Y(idx, :);
            else
                [sampleIdx, env] = o.pyramid.queryInterleaved(i0, i1, targetColumns);
                x = o.time(sampleIdx);
                y = double(env);
            end
            centre = this.channelCentres(o.Y, i0, i1, targetColumns, this.RecordingCentre(o.matched));
            [gain, centre] = this.laneScale(o.matched, scale, centre, true);
            y = (y - centre) .* gain + this.StackTick(o.matched);
            for j = 1:numel(o.lines)
                set(o.lines(j), "XData", x, "YData", y(:, j));
            end
            % Its own samples, by the same rule as this recording's: a
            % resampled recording shows its sparser samples.
            this.markSamples(o.lines, (i1 - i0 + 1) < targetColumns / 2);
        end

        function drawDifference(this, startIndex, endIndex, targetColumns, scale, xVis)
        %DRAWDIFFERENCE  This recording minus the overlaid one, in each lane.
        %   From the raw samples of the window, since the difference of two
        %   min/max envelopes is not the envelope of the difference. The
        %   overlaid recording is taken at this one's sample times, directly
        %   when the two share a sampling grid and interpolated otherwise; a
        %   channel only this recording has is left empty.
            o = this.OverlaidDataset;
            idx = (startIndex:endIndex)';
            blank = nan(size(xVis));
            if numel(idx) * numel(o.matched) > this.MaxDifferenceElements
                set(this.Lines, "XData", xVis, "YData", blank);
                this.showDifferenceNote(true);
                return;
            end
            this.showDifferenceNote(false);
            t = this.Time(idx);
            other = this.overlaidAt(t);
            d = this.Y(idx, o.matched) - other;
            if numel(idx) <= 2 * targetColumns
                x = t;
                yd = d;
            else
                envelope = MinMaxPyramid(d);
                [sampleIdx, env] = envelope.queryInterleaved(1, numel(idx), targetColumns);
                x = t(sampleIdx);
                yd = double(env);
            end
            centre = this.channelCentres(d, 1, numel(idx), targetColumns, this.RecordingCentre(o.matched));
            gain = this.laneScale(o.matched, scale, centre, false);
            yd = (yd - centre) .* gain + this.StackTick(o.matched);
            set(this.Lines, "XData", xVis, "YData", blank);   % lanes without a partner
            for j = 1:numel(o.matched)
                set(this.Lines(o.matched(j)), "XData", x, "YData", yd(:, j));
            end
        end

        function values = overlaidAt(this, t)
        %OVERLAIDAT  The overlaid recording's matched channels at times T (a
        %   column), NaN outside its recording.
            o = this.OverlaidDataset;
            values = nan(numel(t), numel(o.matched));
            offset = (t(1) - o.time(1)) / o.period;
            sameGrid = abs(o.period - this.Period) <= 1e-9 * max(abs(this.Period), eps) ...
                && abs(offset - round(offset)) < 1e-6;
            if sameGrid
                k = round(offset) + (1:numel(t))';
                inside = k >= 1 & k <= o.n;
                values(inside, :) = o.Y(k(inside), :);
                return;
            end
            j0 = max(1, floor((t(1) - o.time(1)) / o.period));
            j1 = min(o.n, ceil((t(end) - o.time(1)) / o.period) + 2);
            if j1 > j0
                values = interp1(o.time(j0:j1), o.Y(j0:j1, :), t, 'linear', NaN);
            end
        end

        function showDifferenceNote(this, show)
        %SHOWDIFFERENCENOTE  Ask for a narrower window, in the middle of the axes.
            if show && (isempty(this.DifferenceNote) || ~isvalid(this.DifferenceNote))
                this.DifferenceNote = text(this.Axes, 0.5, 0.5, ...
                    'Zoom in to see the difference', 'Units', 'normalized', ...
                    'HorizontalAlignment', 'center', 'FontSize', 12, ...
                    'Tag', 'DifferenceNote', 'HitTest', 'off', 'PickableParts', 'none');
            end
            if ~isempty(this.DifferenceNote) && isvalid(this.DifferenceNote)
                this.DifferenceNote.Visible = matlab.lang.OnOffSwitchState(show);
            end
        end

        function colour = ghostColour(this)
        %GHOSTCOLOUR  Black at OverlayOpacity over the axes' background: a grey
        %   that reads as "the other recording" under channels that are
        %   already every colour. Mixed by hand, since MATLAB does not keep a
        %   line colour's alpha (see AverageView.paleColour).
            background = this.Axes.Color;
            if ~isnumeric(background) || numel(background) ~= 3
                background = [1 1 1];
            end
            colour = (1 - this.OverlayOpacity) * background;
        end

        function markSamples(~, lines, show)
        %MARKSAMPLES  A small filled circle on every sample of LINES, in each
        %   line's own colour, or none. The edge follows the line's colour by
        %   itself ('auto'); the fill is set from it.
            lines = lines(isgraphics(lines));
            if ~show
                set(lines, "Marker", "none");
                return;
            end
            for h = lines(:)'
                set(h, "Marker", "o", "MarkerSize", 3, "MarkerEdgeColor", "auto", ...
                    "MarkerFaceColor", h.Color);
            end
        end

        function removeOverlayLines(this)
            if ~isempty(this.OverlaidDataset)
                delete(this.OverlaidDataset.lines(isgraphics(this.OverlaidDataset.lines)));
            end
            this.showDifferenceNote(false);
        end

        function showOverlayRow(this)
        %SHOWOVERLAYROW  The overlay's controls, under the sliders: which
        %   recording it is, its opacity, Difference and Remove overlay.
            if ~isempty(this.OverlayRow) && isvalid(this.OverlayRow)
                delete(this.OverlayRow);
            end
            row = uigridlayout(this.Grid, [1 7], ...
                "ColumnWidth", {this.LabelWidthPx, this.StepButtonPx, 260, 50, '1x', 90, 110}, ...
                "Padding", [0 0 0 0], "ColumnSpacing", 4);
            row.Layout.Row = 5;
            row.Layout.Column = [1, 2];
            this.OverlayRow = row;

            caption = uilabel(row, "Text", "overlay", "HorizontalAlignment", "right", "FontSize", 8);
            caption.Layout.Column = 1;
            this.OverlayNameLabel = uilabel(row, "Text", "", "FontSize", 9, "Tag", "OverlayName");
            this.OverlayNameLabel.Layout.Column = 3;
            opacity = uilabel(row, "Text", "opacity", "HorizontalAlignment", "right", "FontSize", 8);
            opacity.Layout.Column = 4;
            this.OpacitySlider = uislider(row, "Limits", [0.1 1], "Value", this.OverlayOpacity, ...
                "MajorTicks", [], "MinorTicks", [], "Tag", "OverlayOpacity", ...
                "Tooltip", 'How dark the overlaid recording is drawn.', ...
                "ValueChangedFcn", @(src, ~) this.setOverlayOpacity(src.Value));
            this.OpacitySlider.Layout.Column = 5;
            this.DifferenceButton = uibutton(row, "state", "Text", "Difference", ...
                "Value", this.DifferenceOn, "Tag", "DifferenceButton", ...
                "Tooltip", 'Show this recording minus the overlaid one, in each channel''s lane.', ...
                "ValueChangedFcn", @(src, ~) this.setDifference(src.Value));
            this.DifferenceButton.Layout.Column = 6;
            this.RemoveButton = uibutton(row, "Text", "Remove overlay", "Tag", "RemoveOverlayButton", ...
                "Tooltip", 'Take the overlaid recording off this plot.', ...
                "ButtonPushedFcn", @(~, ~) this.removeOverlays());
            this.RemoveButton.Layout.Column = 7;
            this.Grid.RowHeight{5} = this.SliderRowPx;
            this.updateOverlayName();
        end

        function updateOverlayName(this)
        %UPDATEOVERLAYNAME  Say which recording is overlaid, or which minus
        %   which, named by what sets the two apart in the tree (overlayNames).
            if isempty(this.OverlaidDataset) || isempty(this.OverlayNameLabel) ...
                    || ~isvalid(this.OverlayNameLabel)
                return;
            end
            own = {'this recording'};
            if isKey(this.Paths, this.OwnFile)
                own = this.Paths(this.OwnFile);
            end
            other = {this.OverlaidDataset.id};
            if isKey(this.Paths, this.OverlaidDataset.file)
                other = this.Paths(this.OverlaidDataset.file);
            end
            [short, full] = overlayNames({own, other});
            if this.DifferenceOn
                this.OverlayNameLabel.Text = char(short(1) + " " + char(8722) + " " + short(2));
            else
                this.OverlayNameLabel.Text = char(short(2));
            end
            this.OverlayNameLabel.Tooltip = char(full(1) + " and " + full(2));
        end

        function drawOverlays(this, startTime, endTime)
        %DRAWOVERLAYS  Redraw the event / area markers within the window.
        %   Bounded by the Max* options so a dense window never floods the axes
        %   with cursors. Previous markers are cleared first.
            delete(findobj(this.Axes, "Tag", "event"));

            this.drawPointEvents(startTime, endTime);
            this.drawAreaEvents(startTime, endTime);
        end

        function drawPointEvents(this, startTime, endTime)
        %DRAWPOINTEVENTS  Blue cursors for zero-duration events in the window.
            visible = (this.Overlay.EventTime > startTime) & (this.Overlay.EventTime < endTime);
            times = this.Overlay.EventTime(visible);
            labels = this.Overlay.EventLabel(visible);
            if numel(times) >= this.Options.MaxEvents
                return;
            end
            for r = 1:numel(times)
                style = this.styleForEvent(labels(r));
                cursor(this.Axes, times(r), [], [], ...
                    'Color', style.Color, 'LineStyle', ':', ...
                    'Label', labels(r), ...
                    'Interpreter', 'none', ... % event codes are literal text, not TeX markup (a code with an underscore, e.g. "S_112", would otherwise render as a subscript, or vanish entirely for other TeX-special characters)
                    'LabelVerticalAlignment', style.LabelVerticalAlignment, ...
                    'LabelHorizontalAlignment', 'center', ...
                    'LabelOrientation', 'horizontal', 'FontSize', 12, ...
                    'Tag', 'event', 'UserData', r);
            end
        end

        function style = styleForEvent(this, label)
        %STYLEFOREVENT  How one point event should be drawn.
        %   Returns a struct with Color and LabelVerticalAlignment, filled
        %   from EventStyleFcn where it has an opinion and defaulted where
        %   it does not.
        %
        %   WHY A CALLER GETS A SAY AT ALL. Kinds of event that mean quite
        %   different things all arrive through the one eeg.event array and
        %   would otherwise be drawn identically. The Photodiode preview
        %   puts the recording's triggers and the onsets its own detector
        %   found on the same axes, and telling them apart is the entire
        %   point of looking at it (see photodiodePreview).
        %
        %   WHY ALIGNMENT AND NOT JUST COLOUR. Two events a few milliseconds
        %   apart put their labels in the same place, and the later one wins:
        %   a diode onset 20 ms after its trigger sits close enough to hide
        %   the trigger code, which is the value the user is checking. So
        %   a caller can lift one kind of label to the top of the axes and
        %   leave the other at the bottom, and both stay readable however
        %   close together the lines are.
        %
        %   A function rather than a table, because the caller knows how to
        %   decide and this does not: type names are arbitrary strings, and
        %   any mapping kept here would have to be told about them anyway.
        %   Returning empty, or a struct missing a field, means "no opinion"
        %   and falls through to the default.
            style = struct('Color', [.1 .3 .8 .5], 'LabelVerticalAlignment', 'bottom');
            if isempty(this.Options.EventStyleFcn)
                return;
            end

            given = this.Options.EventStyleFcn(label);
            if isempty(given) || ~isstruct(given)
                return;
            end
            if isfield(given, 'Color') && ~isempty(given.Color)
                style.Color = given.Color;
            end
            if isfield(given, 'LabelVerticalAlignment') && ~isempty(given.LabelVerticalAlignment)
                style.LabelVerticalAlignment = char(given.LabelVerticalAlignment);
            end
        end

        function drawAreaEvents(this, startTime, endTime)
        %DRAWAREAEVENTS  Shaded labelled areas whose start is in the window.
            visible = (this.Overlay.AreaTime > startTime) & (this.Overlay.AreaTime < endTime);
            times = this.Overlay.AreaTime(visible);
            durs = this.Overlay.AreaDur(visible);
            labels = this.Overlay.AreaLabel(visible);
            if numel(times) >= this.Options.MaxAreas
                return;
            end
            for r = 1:numel(times)
                label(this.Axes, times(r), durs(r), labels(r), [.1 .8 .7], [], [], ...
                    'EdgeColor', [.1 .8 .5], 'FaceAlpha', .15, 'EdgeAlpha', .25, ...
                    'Tag', 'event', 'UserData', r);
            end
        end
    end

    methods (Access = private, Static)
        function [tickPos, addVec, spacing] = autoStackNoOverlap(y)
        %AUTOSTACKNOOVERLAP  Evenly spaced channel lanes for fixed-mode stacking.
        %   Every channel gets an equal share of the y-axis, spaced by a single
        %   lane height derived from the TYPICAL (median-across-channels)
        %   channel scale, not the largest. A channel far bigger than the rest
        %   therefore overflows its lane and is clipped by the fixed y-limits
        %   (see computeStacking), rather than forcing the axis to grow to fit
        %   its full swing -- which used to squash every other channel into a
        %   near-flat line bunched in the middle (the whole signal made to "fit
        %   in the range"). Returns the per-channel tick positions, the offset
        %   added to each channel's samples (centred on its lane), and the lane
        %   height SPACING (used for the y-limits).
            n = size(y, 2);
            signalMed = median(y, 1, "omitnan");
            % Robust typical channel scale: the median across channels of each
            % channel's standard deviation, so one big channel does not move it.
            % std is base MATLAB (no Statistics Toolbox needed).
            sd = std(y, 0, 1, "omitnan");
            sd(~isfinite(sd)) = 0;
            scale = median(sd(sd > 0), "omitnan");
            if isempty(scale) || ~isfinite(scale) || scale <= 0
                scale = 1;
            end
            % One lane spans roughly +/-4 SD of a typical channel: typical
            % channels sit comfortably within their lane, while a channel
            % several times larger spills over and clips.
            spacing = 8 * scale;
            tickPos = -(0:n - 1) * spacing;   % evenly distributed baselines
            addVec  = tickPos - signalMed;    % centre each channel on its lane
        end

        function [tickPos, addVec] = autoStack(y)
        %AUTOSTACK  Compact vertical offsets per channel for dynamic mode.
            signalMed = median(y, 1, "omitnan");
            centred = y - signalMed;
            overlap = diff(centred, 1, 2);
            overlap(isnan(overlap)) = 0;
            overlapSorted = sort(overlap, 1, "descend");
            index = max(1, round(size(overlapSorted, 1) * 0.007));
            spacing = overlapSorted(index, :) * 1.1;
            stdd = std(centred, 1, 1);
            stdd = min(stdd(1:end-1), stdd(2:end));
            spacing = max(spacing, median(spacing, "omitnan") * 0.5);
            spacing = max(spacing, stdd * 4);
            spacing = max(spacing, max(spacing) / 1000 * ones(size(spacing)));
            spacing = max(eps, spacing);
            tickPos = -cumsum([0 spacing]);
            addVec = tickPos - signalMed;
        end
    end

    methods (Static)
        function microvolts = scaleMicrovolts(visibleMicrovolts, share)
        %SCALEMICROVOLTS  What the scale bar stands for: the largest 1, 2 or
        %   5 x 10^k microvolts that is no more than SHARE of the
        %   VISIBLEMICROVOLTS the plot's height spans.
            limit = share * visibleMicrovolts;
            k = floor(log10(limit));
            candidates = [1 2 5 10] * 10 ^ k;
            microvolts = max(candidates(candidates <= limit * (1 + 1e-9)));
        end

        function text = scaleLabel(microvolts)
        %SCALELABEL  MICROVOLTS as the scale bar's label: "50 uV", "0.5 uV",
        %   and from a thousand up in millivolts, "2 mV" (with the micro sign).
            if microvolts >= 1000
                text = sprintf('%g mV', microvolts / 1000);
            else
                text = sprintf('%g %sV', microvolts, char(181));
            end
        end
    end
end

% ======================================================================= %
function labels = channelLabelsOf(eeg, fallback)
%CHANNELLABELSOF  EEG's channel labels, as a 1 x nchan cellstr: from its
%   chanlocs, else FALLBACK (the stacking labels), else Ch1, Ch2, ...
    nchan = size(eeg.data, 1);
    if isfield(eeg, 'chanlocs') && numel(eeg.chanlocs) == nchan && isfield(eeg.chanlocs, 'labels')
        labels = cellstr(string({eeg.chanlocs.labels}));
    elseif numel(fallback) == nchan
        labels = cellstr(fallback(:)');
    else
        labels = arrayfun(@(c) sprintf('Ch%d', c), 1:nchan, 'UniformOutput', false);
    end
end

function value = fieldOr(s, name, default)
%FIELDOR  S.(NAME), or DEFAULT when the field is absent or empty.
    value = default;
    if isfield(s, name) && ~isempty(s.(name))
        value = s.(name);
    end
end

function px = widestScreen()
%WIDESTSCREEN  The width in pixels of the widest monitor, or 0 when MATLAB
%   reports none (a session without a display).
    px = 0;
    try
        monitors = get(groot, 'MonitorPositions');
        px = max(monitors(:, 3));
    catch
        % No display information: the axes' own width is used alone.
    end
end

function [isDiode, span] = photodiodeSpans(labels, y)
%PHOTODIODESPANS  Which of the channels LABELS are called Photodiode (any
%   case), and the 0.1st and 99.9th percentile of each over the recording Y
%   (samples x channels), as a 2 x nchan array, NaN for the other channels.
%   Percentiles rather than the extremes, so a spike at the start of the
%   recording does not squash the flicker; a flat channel gets one unit.
    isDiode = reshape(strcmpi(strtrim(string(labels)), "photodiode"), 1, []);
    span = nan(2, numel(labels));
    for c = find(isDiode)
        v = sort(y(isfinite(y(:, c)), c));
        if isempty(v)
            span(:, c) = [0; 1];
            continue;
        end
        n = numel(v);
        lo = v(max(1, ceil(0.001 * n)));
        hi = v(max(1, min(n, floor(0.999 * n))));
        if ~(hi > lo)
            lo = v(1);
            hi = v(end);
        end
        if ~(hi > lo)
            lo = lo - 0.5;
            hi = hi + 0.5;
        end
        span(:, c) = [lo; hi];
    end
end

function range = photodiodeRangeSetting()
%PHOTODIODERANGESETTING  The photodiode's axis range from the settings
%   (graphics > signalPlot > photodiodeRange), 0 meaning fit its own range.
%   Anything that is not a positive number, as from a hand-edited settings
%   file, counts as 0.
    value = AlakazamSettings.get('graphics', 'signalPlot', 'photodiodeRange');
    range = 0;
    if isnumeric(value) && isscalar(value) && isfinite(value) && value > 0
        range = double(value);
    end
end
