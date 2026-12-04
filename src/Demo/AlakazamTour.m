classdef AlakazamTour < handle
%ALAKAZAMTOUR  A guided tour of Alakazam: a small window beside the main one
%   that takes the user through an analysis a step at a time.
%
%   AlakazamTour(APP, TOUR) opens the window for TOUR (one element of
%   demoTours) on the running application APP, at its first step. The
%   application has opened the tour's own workspace first
%   (prepareDemoWorkspace), so nothing the tour does reaches the user's
%   data. Alakazam.startTour is how the app opens one; Alakazam.onTour, the
%   Tour button, and startAlakazamTour, from the command line, both end
%   there.
%
%   NEXT DOES THE STEP. Next moves to the next step and does it in the main
%   window, through the same calls a click makes: selecting a node is the
%   tree's own selection callback, a step is its ribbon button, Apply
%   Template and Apply to All are the context menu's. A step's dialog opens
%   with the settings of the tour's template, and the user checks them and
%   presses OK, which is what the step is there to teach. The step's text
%   is shown first, so it can be read while the dialog is open. Each step
%   also outlines the ribbon button it is about (AlakazamRibbon.highlight).
%
%   A STEP ALREADY DONE IS SHOWN, NOT DONE AGAIN. A user may do a step by
%   hand before pressing Next, or come back to it with Back and Next. When
%   what a step makes is already there (isDone), Next selects it rather
%   than making a second one. Nodes are looked up by their labels below
%   the recording (findNode), so this works on whatever the user made.
%   Back only moves back: it does nothing in the main window.
%
%   When a step cannot be done, because what it works on is not there (a
%   dialog before it was cancelled, say), the window says so and how to go
%   on; the tour does not end.
%
%   It stays above the main window (WindowStyle 'alwaysontop', where this
%   MATLAB has it), at its right edge, and closes with it.
%
%   See also DEMOTOURS, PREPAREDEMOWORKSPACE, ALAKAZAM.STARTTOUR.

    properties (SetAccess = private)
        Tour        % the tour shown, one element of demoTours
        Index = 1   % the step shown
        Figure      % the tour window, a uifigure
    end

    properties (Access = private)
        App             % the Alakazam it guides
        TitleLabel      % the step's title
        CounterLabel    % "Step 3 of 13"
        TextLabel       % the step's text
        StatusLabel     % what the step could not do, or that it was done already
        BackButton
        NextButton
        EndButton
        AppListener     % deletes this window with the main one
    end

    properties (Constant, Access = private)
        Size = [400 520]                % the window, in pixels
        StatusColour = [0.62 0.36 0.02] % amber, as the ribbon's outline
    end

    methods
        function this = AlakazamTour(app, tour)
            this.App = app;
            this.Tour = tour;
            this.build();
            this.AppListener = listener(app.MainFigure, 'ObjectBeingDestroyed', ...
                @(~, ~) delete(this));
            this.goTo(1);
            this.doStep();
        end

        function delete(this)
        %DELETE  Close the window and take the outline off the ribbon.
            if ~isempty(this.App) && isvalid(this.App) && ~isempty(this.App.Ribbon) ...
                    && isvalid(this.App.Ribbon)
                this.App.Ribbon.highlight('');
            end
            if ~isempty(this.Figure) && isvalid(this.Figure)
                delete(this.Figure);
            end
            delete(this.AppListener);
        end

        function next(this)
        %NEXT  The next step, done in the main window; Finish, on the last,
        %   ends the tour.
            if this.Index >= numel(this.Tour.steps)
                delete(this);
                return;
            end
            this.goTo(this.Index + 1);
            this.doStep();
        end

        function back(this)
        %BACK  The step before, to read again. Nothing is done.
            this.goTo(this.Index - 1);
        end
    end

    methods (Static)
        function node = findNode(tree, path)
        %FINDNODE  The node PATH below the tour's recording in TREE, or []
        %   when there is none. PATH is a cell of node labels, {} for the
        %   recording itself (see demoTours). The tour's recording is the
        %   first root in natural order (2 before 10), so a tour on ten
        %   recordings works on subject 1. Where a step was done twice the
        %   newest is taken.
            node = [];
            [nodes, recordings] = AlakazamTour.recordingsIn(tree);
            if ~isempty(recordings)
                node = AlakazamTour.below(tree, nodes, recordings(1).Name, path);
            end
        end

        function tf = onEveryRecording(tree, path)
        %ONEVERYRECORDING  Whether every recording in TREE has PATH below it:
        %   what Apply to All on that path leaves behind.
            [nodes, recordings] = AlakazamTour.recordingsIn(tree);
            tf = ~isempty(recordings);
            for r = 1:numel(recordings)
                tf = tf && ~isempty(AlakazamTour.below(tree, nodes, recordings(r).Name, path));
            end
        end

        function node = newest(nodes)
        %NEWEST  The most recently added of NODES. WorkSpaceTree numbers its
        %   ids as it adds nodes (n1, n2, ...) but lists them in text order,
        %   n10 before n2, so the number decides. Ids without one (none in
        %   WorkSpaceTree) leave the last listed.
            numbers = cellfun(@(id) str2double(regexp(id, '\d+$', 'match', 'once')), {nodes.Id});
            if all(isnan(numbers))
                node = nodes(end);
            else
                [~, k] = max(numbers);
                node = nodes(k);
            end
        end

        function order = naturalOrder(names)
        %NATURALORDER  The order that sorts NAMES by their leading number,
        %   then by name: '2_N400' before '10_N400', as a person counts.
        %   A name without one comes after those that have one.
            names = cellstr(names);
            [~, byName] = sort(names);
            leading = cellfun(@(n) str2double(regexp(n, '^\d+', 'match', 'once')), names(byName));
            leading(isnan(leading)) = Inf;
            [~, byNumber] = sort(leading);   % stable: ties keep the name order
            order = byName(byNumber);
        end

        function text = describePath(path)
        %DESCRIBEPATH  PATH as the user reads it: "the recording > Filter".
            text = strjoin([{'the recording'}, reshape(cellstr(path), 1, [])], ' > ');
        end
    end

    methods (Static, Access = private)
        function [nodes, recordings] = recordingsIn(tree)
        %RECORDINGSIN  TREE's nodes, and its roots in natural order.
            nodes = tree.allNodes();
            recordings = [];
            if isempty(nodes)
                return;
            end
            recordings = nodes([nodes.IsRoot]);
            if ~isempty(recordings)
                recordings = recordings(AlakazamTour.naturalOrder({recordings.Name}));
            end
        end

        function node = below(tree, nodes, recordingName, path)
        %BELOW  The newest of NODES whose labels are RECORDINGNAME then PATH.
            node = [];
            matches = false(1, numel(nodes));
            for k = 1:numel(nodes)
                labels = tree.pathOf(nodes(k).Id);
                matches(k) = numel(labels) == numel(path) + 1 && strcmp(labels{1}, recordingName) ...
                    && isequal(reshape(labels(2:end), 1, []), reshape(path, 1, []));
            end
            if any(matches)
                node = AlakazamTour.newest(nodes(matches));
            end
        end
    end

    methods (Access = private)
        function build(this)
        %BUILD  The window: title, counter, text, a status line and the
        %   buttons, at the main window's right edge.
            main = this.App.MainFigure.Position;
            left = main(1) + main(3) - this.Size(1) - 24;
            bottom = main(2) + main(4) - this.Size(2) - 160;   % below the ribbon
            this.Figure = uifigure('Name', ['Alakazam tour: ' this.Tour.title], ...
                'Position', [left, max(bottom, 40), this.Size], ...
                'CloseRequestFcn', @(~, ~) delete(this));
            try
                this.Figure.WindowStyle = 'alwaysontop';
            catch
                % Older MATLAB: an ordinary window, brought forward after
                % each step instead (doStep).
            end
            grid = uigridlayout(this.Figure, [5 1], ...
                'RowHeight', {28, 18, '1x', 'fit', 32}, 'Padding', [16 14 16 14], 'RowSpacing', 8);
            this.TitleLabel = uilabel(grid, 'FontSize', 16, 'FontWeight', 'bold', 'WordWrap', 'on');
            this.CounterLabel = uilabel(grid, 'FontSize', 11, 'FontColor', [0.4 0.4 0.4]);
            this.TextLabel = uilabel(grid, 'FontSize', 13, 'WordWrap', 'on', ...
                'VerticalAlignment', 'top');
            this.StatusLabel = uilabel(grid, 'FontSize', 12, 'WordWrap', 'on', ...
                'FontColor', this.StatusColour, 'Text', '');
            buttons = uigridlayout(grid, [1 3], 'ColumnWidth', {'1x', 80, 80}, ...
                'Padding', [0 0 0 0], 'ColumnSpacing', 6);
            this.EndButton = uibutton(buttons, 'Text', 'End tour', ...
                'Tooltip', 'Close the tour; the workspace stays open', ...
                'ButtonPushedFcn', @(~, ~) delete(this));
            this.BackButton = uibutton(buttons, 'Text', 'Back', ...
                'Tooltip', 'The step before, to read again', ...
                'ButtonPushedFcn', @(~, ~) this.back());
            this.NextButton = uibutton(buttons, 'Text', 'Next', 'FontWeight', 'bold', ...
                'Tooltip', 'The next step, done in the main window', ...
                'ButtonPushedFcn', @(~, ~) this.next());
        end

        function goTo(this, index)
        %GOTO  Show step INDEX, clamped to the tour, and outline its button.
        %   Only the window changes: doStep does the step.
            steps = this.Tour.steps;
            this.Index = min(max(round(index), 1), numel(steps));
            s = steps(this.Index);
            this.TitleLabel.Text = s.title;
            this.CounterLabel.Text = sprintf('Step %d of %d', this.Index, numel(steps));
            this.TextLabel.Text = s.text;
            this.StatusLabel.Text = '';
            this.BackButton.Enable = this.Index > 1;
            if this.Index == numel(steps)
                this.NextButton.Text = 'Finish';
            else
                this.NextButton.Text = 'Next';
            end
            this.App.Ribbon.highlight(s.highlight);
        end

        function doStep(this)
        %DOSTEP  Do the shown step in the main window, or show it when it is
        %   done already (see the class header). Whatever stops it is said in
        %   the window rather than thrown: the user may have done things
        %   differently, and the tour should then say what is missing, not
        %   end.
            d = this.Tour.steps(this.Index).does;
            if isempty(d)
                return;
            end
            this.setEnabled(false);
            restore = onCleanup(@() this.setEnabled(true));
            drawnow;   % the step's text shows before its dialog opens
            try
                if this.isDone(d)
                    this.showResult(d);
                    this.StatusLabel.Text = ['You have done this step already, so the tour ' ...
                        'shows it rather than doing it again.'];
                else
                    this.perform(d);
                end
            catch err
                this.StatusLabel.Text = sprintf('That did not work: %s', err.message);
            end
            if isvalid(this.Figure)
                figure(this.Figure);   % back in front, for the next step
            end
        end

        function setEnabled(this, on)
        %SETENABLED  The buttons on or off while a step runs, so that a second
        %   press cannot start one while a dialog is open. Back returns to
        %   what the step allows.
            if ~isvalid(this.Figure)
                return;
            end
            this.EndButton.Enable = on;
            this.NextButton.Enable = on;
            this.BackButton.Enable = on && this.Index > 1;
        end

        function tf = isDone(this, d)
        %ISDONE  Whether what step action D makes is already there. Steps
        %   that only show something (a node, a channel, the events) are
        %   never done: showing again does no harm.
            app = this.App;
            tree = app.Workspace.Tree;
            switch d.kind
                case 'transform'
                    tf = ~isempty(AlakazamTour.findNode(tree, this.resultPath(d)));
                case 'template'
                    tf = ~isempty(AlakazamTour.findNode(tree, this.resultPath(d)));
                case 'applyToAll'
                    tf = AlakazamTour.onEveryRecording(tree, d.node);
                case 'ribbon'
                    switch d.button
                        case 'defineGrandAverage'
                            tf = ~isempty(app.Workspace.GrandAveragesTree.allNodes());
                        case 'exportMeasurements'
                            tf = ~isempty(app.Workspace.ReportsTree.allNodes());
                        otherwise
                            tf = false;
                    end
                otherwise
                    tf = false;
            end
        end

        function showResult(this, d)
        %SHOWRESULT  Select what step action D made, as if it had just made it.
            app = this.App;
            switch d.kind
                case {'transform', 'template'}
                    this.select(app.Workspace.Tree, ...
                        AlakazamTour.findNode(app.Workspace.Tree, this.resultPath(d)));
                case 'ribbon'
                    if strcmp(d.button, 'defineGrandAverage')
                        tree = app.Workspace.GrandAveragesTree;
                    else
                        tree = app.Workspace.ReportsTree;
                    end
                    this.select(tree, AlakazamTour.newest(tree.allNodes()));
            end
        end

        function path = resultPath(this, d)
        %RESULTPATH  The node a step makes: its transformation's label below
        %   the node it works on, or a template's first step.
            if strcmp(d.kind, 'template')
                nodes = readTemplateFile(fullfile(this.App.RepoRoot, d.template));
                label = nodes(find([nodes.parent] < 1, 1)).transformId;
            else
                [~, label] = fileparts(d.entry);
            end
            path = [reshape(d.node, 1, []), {label}];
        end

        function perform(this, d)
        %PERFORM  Carry out step action D (see demoTours).
            app = this.App;
            if strcmp(d.kind, 'grandAverage')
                tree = app.Workspace.GrandAveragesTree;
                nodes = tree.allNodes();
                if isempty(nodes)
                    this.StatusLabel.Text = ['There is no grand average yet. Go Back and ' ...
                        'press Next to define one, or define it on the Grand Average tab.'];
                    return;
                end
                this.select(tree, AlakazamTour.newest(nodes));
                return;
            end

            if iscell(d.node)
                node = AlakazamTour.findNode(app.Workspace.Tree, d.node);
                if isempty(node)
                    this.StatusLabel.Text = sprintf(['This step works on %s, which is not in ' ...
                        'the tree: a step before it was cancelled or not done. Go Back to ' ...
                        'that step and press Next to do it again, or do it by hand.'], ...
                        AlakazamTour.describePath(d.node));
                    return;
                end
                this.select(app.Workspace.Tree, node);
            end

            switch d.kind
                case 'open'
                    % Selecting it has drawn it.
                case 'transform'
                    this.seedSettings(d);
                    app.onRibbonAction(['transform:' d.entry]);
                case 'ribbon'
                    app.onRibbonAction(d.button);
                case 'template'
                    app.onApplyTemplate(fullfile(app.RepoRoot, d.template));
                case 'applyToAll'
                    app.onApplyToAllRawFiles();
                case 'channel'
                    view = this.shownView();
                    if ~isempty(view)
                        view.applyFocus(struct('Channel', d.channel));
                    end
                case 'listEvents'
                    app.onListEvents();
                otherwise
                    error('AlakazamTour:kind', 'Unknown step action "%s".', d.kind);
            end
        end

        function select(this, tree, node)
        %SELECT  Select NODE in TREE as a click does, which draws it.
            tree.SelectedNodes = node;
            this.App.onSelectionChanged(node, tree);
            drawnow;
        end

        function seedSettings(this, d)
        %SEEDSETTINGS  Give the step's dialog the settings of the tour's
        %   template node, by storing them as that transformation's last
        %   settings, which is where every dialog opens from (the manual's
        %   screenshot tool does the same). Nothing when the step names none.
            if isempty(d.template) || d.templateNode < 1
                return;
            end
            nodes = readTemplateFile(fullfile(this.App.RepoRoot, d.template));
            [~, transformId] = fileparts(d.entry);
            TransformSettings.set(transformId, nodes(d.templateNode).params);
        end

        function view = shownView(this)
        %SHOWNVIEW  The plot view on the selected tab, or [] when none.
            view = [];
            tab = this.App.PlotsTabGroup.SelectedTab;
            if isempty(tab)
                return;
            end
            stored = getappdata(tab);
            for name = reshape(fieldnames(stored), 1, [])
                candidate = stored.(name{1});
                if isa(candidate, 'AlakazamView') && isscalar(candidate) && isvalid(candidate)
                    view = candidate;
                    return;
                end
            end
        end
    end
end
