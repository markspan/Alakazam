classdef TourPointer < handle
%TOURPOINTER  The tour's "click here": an animated arrow over a control.
%
%   P = TourPointer(TARGET) lays an arrow that glides in, taps and sends out
%   a ring, over and over (TourPointer.svg), over the control TARGET in its
%   window, with the arrow's tip on the control's middle. The animation is
%   in the SVG itself, which a uiimage plays, so nothing here has to keep
%   it going. A control too near the bottom of its window for the arrow to
%   fit below its tip gets the arrow from above (TourPointerUp.svg).
%
%   IT FOLLOWS ITS CONTROL. A control in a grid layout gets its place a
%   moment after its window appears: until then it reports where it was
%   made, [100 100 100 22], and an arrow put there points at nothing (it
%   did, in the Filter dialog, whose OK lies at the far right). So the
%   arrow starts hidden, measures its control again every FollowSeconds,
%   and shows once the control has stayed put; after that it moves with
%   it, as when its window is resized.
%
%   A CLICK ON THE ARROW IS PASSED ON. The arrow lies over part of the
%   control, and would otherwise take the click meant for it. On a button,
%   a click on the arrow presses the button; on anything else the arrow
%   goes, and the next click reaches the control. The arrow also goes with
%   its control, and with delete(P).
%
%   TARGET = TourPointer.find(SCOPE, LABEL) is the control LABEL names in
%   SCOPE, a window or a container: a button whose text is LABEL, or else a
%   drop-down with an item that starts with LABEL (a bin menu lists N400 as
%   "N400" or "N400 (n=42-37)"). [] when there is none.
%
%   W = TourPointer.watch(LABEL, EXCLUDE) is a running timer that waits for
%   a window with a button LABEL to open, other than the windows EXCLUDE,
%   and points at the button when it has been there for a moment (the first
%   sight can be while the window is still laying itself out). This is how
%   the tour points at a dialog's OK: the dialog is opened inside the step
%   and waits there, so the tour cannot point after it. Timers run while a
%   dialog waits. Stop and delete W when the step is over; an arrow goes
%   with its dialog. W.UserData is true once it has pointed.
%
%   See also ALAKAZAMTOUR, DEMOTOURS.

    properties (SetAccess = private)
        Target      % the control pointed at
        Image       % the uiimage that plays the arrow
    end

    properties (Access = private)
        TargetListener  % deletes the arrow with its control
        Follower        % the timer that measures the control again (see the header)
        Placed          % the arrow's last position, to tell whether its control has moved
    end

    properties (Constant, Access = private)
        Size = 48               % the arrow's image, in pixels
        Tip = [8 40]            % the tip in TourPointer.svg, from its left and its bottom
        FollowSeconds = 0.3     % how often the control is measured again
    end

    methods
        function this = TourPointer(target)
            this.Target = target;
            [file, pos] = this.placement();
            this.Image = uiimage(ancestor(target, 'figure'), 'ImageSource', file, ...
                'Position', pos, 'Visible', 'off', 'ScaleMethod', 'none', ...
                'Tooltip', 'Click here', 'ImageClickedFcn', @(~, ~) this.clicked());
            this.Placed = pos;
            this.TargetListener = listener(target, 'ObjectBeingDestroyed', @(~, ~) delete(this));
            this.Follower = timer('ExecutionMode', 'fixedSpacing', 'Period', this.FollowSeconds, ...
                'TimerFcn', @(~, ~) this.follow());
            start(this.Follower);
        end

        function delete(this)
            if ~isempty(this.Follower) && isvalid(this.Follower)
                stop(this.Follower);
                delete(this.Follower);
            end
            if ~isempty(this.Image) && isvalid(this.Image)
                delete(this.Image);
            end
            delete(this.TargetListener);
        end
    end

    methods (Static)
        function tf = laidOut(control)
        %LAIDOUT  False while CONTROL, or a container it is in, still sits
        %   in a grid layout at the place it was made, [100 100]: its grid
        %   has not placed it yet, and it cannot be pointed at. A control
        %   that stays there is no evidence of anything, which is why
        %   waiting for it to stay put was not enough.
            tf = true;
            item = control;
            while ~isempty(item) && ~isa(item, 'matlab.ui.Figure')
                parent = item.Parent;
                if isa(parent, 'matlab.ui.container.GridLayout') && isprop(item, 'Position') ...
                        && isequal(item.Position(1:2), [100 100])
                    tf = false;
                    return;
                end
                item = parent;
            end
        end

        function target = find(scope, label)
        %FIND  The control LABEL names in SCOPE (see the class header).
            target = [];
            label = char(label);
            for b = reshape(findall(scope, 'Type', 'uibutton'), 1, [])
                if strcmp(strtrim(char(b.Text)), label)
                    target = b;
                    return;
                end
            end
            for d = reshape(findall(scope, 'Type', 'uidropdown'), 1, [])
                if any(startsWith(cellstr(d.Items), label))
                    target = d;
                    return;
                end
            end
        end

        function w = watch(label, exclude)
        %WATCH  A timer that points at button LABEL in the next window to
        %   open with one (see the class header).
            seen = [];   % a window seen once, to be pointed at the next time
            w = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.3, ...
                'UserData', false, 'TimerFcn', @(src, ~) look(src));
            start(w);

            function look(src)
                for f = reshape(findall(groot, 'Type', 'figure'), 1, [])
                    if any(f == exclude) || isappdata(f, 'TourPointer')
                        continue;
                    end
                    target = TourPointer.find(f, label);
                    if isempty(target) || ~isa(target, 'matlab.ui.control.Button')
                        continue;
                    end
                    if ~isequal(seen, f)
                        seen = f;
                        return;
                    end
                    setappdata(f, 'TourPointer', TourPointer(target));
                    src.UserData = true;
                    return;
                end
            end
        end
    end

    methods (Access = private)
        function [file, pos] = placement(this)
        %PLACEMENT  Where the arrow goes for its control as it is now: its
        %   tip on the control's middle, below it or, without room, above.
            drawnow;
            p = getpixelposition(this.Target, true);
            tip = [p(1) + p(3) / 2, p(2) + p(4) / 2];
            name = 'TourPointer.svg';
            bottom = tip(2) - this.Tip(2);
            if bottom < 0
                name = 'TourPointerUp.svg';    % tip 8 px from its bottom
                bottom = tip(2) - (this.Size - this.Tip(2));
            end
            file = fullfile(fileparts(mfilename('fullpath')), name);
            pos = [tip(1) - this.Tip(1), bottom, this.Size, this.Size];
        end

        function follow(this)
        %FOLLOW  Measure the control again: show the arrow once it has
        %   stayed put, move it when it has moved (see the class header).
            try
                if ~isvalid(this.Target) || ~isvalid(this.Image) ...
                        || ~TourPointer.laidOut(this.Target)
                    return;
                end
                [file, pos] = this.placement();
                if max(abs(pos - this.Placed)) < 0.5
                    this.Image.Visible = 'on';
                    return;
                end
                this.Placed = pos;
                this.Image.Position = pos;
                if ~strcmp(this.Image.ImageSource, file)
                    this.Image.ImageSource = file;
                end
            catch
                % The window is closing: the arrow goes with it.
            end
        end

        function clicked(this)
        %CLICKED  The arrow was clicked: it goes, and a button is pressed.
            target = this.Target;
            delete(this);
            if isa(target, 'matlab.ui.control.Button') && isvalid(target) ...
                    && strcmp(char(target.Enable), 'on') && ~isempty(target.ButtonPushedFcn)
                callback = target.ButtonPushedFcn;
                event = struct('Source', target, 'EventName', 'ButtonPushed');
                if iscell(callback)
                    feval(callback{1}, target, event, callback{2:end});
                else
                    feval(callback, target, event);
                end
            end
        end
    end
end
