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
%   on; the tour does not end. Since Next does the step after the one
%   shown, a step is done again from the step before it, and that is the
%   step the window names (howToRedo). A step whose dialog was closed
%   without OK says so at once: Back, then Next.
%
%   THE WINDOW IS A PAGE, AlakazamTour.html, drawn as the HTML manual is
%   (its type, colours, section numbers and callouts), so the tour reads as
%   a page of the manual beside the application. A step's text may mark a
%   button **bold**, a book *italic* and a file `code` (see demoTours); the
%   page does the rest. This class keeps the state (the step, its status,
%   whether a step is running) and sends it to the page as its Data; the
%   page sends back next, back, end and guide. While a step runs, the page's
%   buttons are off, and next, back and End tour refuse here as well: a
%   dialog's wait still runs callbacks, so a click could otherwise start a
%   second step inside the first.
%
%   The page has a guide, a small electrode in a wizard's hat that reacts to
%   what the tour is doing, jumps in and out, and fidgets now and then (see
%   AlakazamTour.html). End tour and Finish reach this class half a second
%   late, after it has jumped out. Its hide button, or Settings (Graphics,
%   Guided tour, Show the guide), turns it off, and the choice is kept.
%
%   IT SHOWS WHERE TO CLICK. Before Next presses a ribbon button, an arrow
%   glides to it on the ribbon and taps it (showClick), and the press
%   follows. Before it selects a node, or uses an item of the node's menu
%   (List events, Apply Template..., Apply to All Raw Files...), the arrow
%   taps the node in the tree, and the item in its menu (showTreeClick).
%   A message a step leaves open, as List events' list, gets the arrow on
%   its OK (pointAtMessages). A step that leaves the user something to click names it
%   (demoTours' point): the dialog's OK, which an animated arrow points at
%   while the dialog waits (TourPointer.watch), or a control in the main
%   window, as the scalp map's Bin menu, pointed at until the step changes.
%   A link in a step's text (the chapter, on the welcome step) opens in the
%   system's browser (openLink).
%
%   A STEP CAN OFFER A CHOICE (demoTours, A CHOICE): the page shows its
%   options under the text, and a click on one sends choose. The steps that
%   follow are the tour resolved for the options picked (resolve): the
%   steps for another option left out, and each {TOKEN} filled in. Tour is
%   that resolved tour, and the window stays at the step shown, which the
%   choice is on: no step before a choice depends on it. Back to the choice
%   and another pick goes the other way; what the first way made stays in
%   the tree, below other nodes.
%
%   INSTALLING A PLUGIN is a step too (installPlugin): Next opens Install
%   plugins on the plugin, and the user installs it there. That window waits
%   for the user, not for the step, so the arrow is put on its Install once
%   it is open (pointInNewWindow), and the step is not counted as one that
%   makes something (makes). A plugin installed already is shown as a step
%   done already. A later step that uses a plugin that is not installed says
%   so, and how to install it, instead of pressing a button that is not
%   there.
%
%   It stays above the main window (WindowStyle 'alwaysontop', where this
%   MATLAB has it), at its right edge, and closes with it. The main window
%   can still widen after the tour has opened: startAlakazamTour opens the
%   tour at once, and the ribbon measures the room it needs a moment later
%   (Alakazam.onRibbonWidthMeasured). followMainWindow then takes the tour
%   back to the right edge, unless the user has moved it. Left where it
%   opened, it sat over the middle of the plots, over the right of the
%   wide dialogs (Filter, ERP Measure), and over the part of the waveform
%   the N400 step asks the user to look at.
%
%   See also DEMOTOURS, PREPAREDEMOWORKSPACE, ALAKAZAM.STARTTOUR.

    properties (SetAccess = private)
        Tour        % the tour shown, one element of demoTours resolved for Picks
        Index = 1   % the step shown
        Figure      % the tour window, a uifigure
        Picks       % the option picked for each choice: name -> value
    end

    properties (Dependent, SetAccess = private)
        Status      % what the window says below the step's text: '' or a note on the step
    end

    properties (Access = private)
        Source          % the tour as demoTours gives it, before resolve
        App             % the Alakazam it guides
        Page            % the window's content, a uihtml page (AlakazamTour.html)
        StatusText = '' % what the step could not do, or that it was done already
        StatusKind = '' % 'done', 'problem' or '': how the page shows StatusText
        Busy = false    % a step is running in the main window: Next, Back and End tour wait
        GuideShown = true   % whether the page shows its guide
        AppListener     % deletes this window with the main one
        Pointer         % the TourPointer in the main window, until the step changes
        Placed          % where the tour last put its window, to tell whether the user has moved it
    end

    properties (Constant, Access = private)
        Size = [420 580]    % the window, in pixels
        ClickSeconds = 0.9  % how long the ribbon's click is shown before the press
    end

    methods
        function this = AlakazamTour(app, tour)
            this.App = app;
            this.Source = tour;
            this.Picks = AlakazamTour.withDefaults(tour, struct());
            this.Tour = AlakazamTour.resolve(tour, this.Picks);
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
            delete(this.Pointer);
            delete(this.AppListener);
        end

        function next(this)
        %NEXT  The next step, done in the main window; Finish, on the last,
        %   ends the tour. Nothing while a step is still running.
            if this.Busy
                return;
            end
            if this.Index >= numel(this.Tour.steps)
                delete(this);
                return;
            end
            this.goTo(this.Index + 1);
            this.doStep();
        end

        function back(this)
        %BACK  The step before, to read again. Nothing is done.
            if this.Busy
                return;
            end
            this.goTo(this.Index - 1);
        end

        function choose(this, name, value)
        %CHOOSE  Pick VALUE for the choice NAME, the page's choose: the
        %   steps after it follow it, and the window stays at the step shown
        %   (see the class header). A value the choice does not offer, or a
        %   click while a step runs, changes nothing.
            if this.Busy || ~isvarname(char(name))
                return;
            end
            picks = this.Picks;
            picks.(char(name)) = char(value);
            this.Picks = AlakazamTour.withDefaults(this.Source, picks);
            this.Tour = AlakazamTour.resolve(this.Source, this.Picks);
            this.Index = min(this.Index, numel(this.Tour.steps));
            this.render();
        end

        function text = get.Status(this)
            text = char(this.StatusText);
        end

        function followMainWindow(this)
        %FOLLOWMAINWINDOW  Back to the main window's right edge, after the
        %   main window has changed size (see the class header). A window
        %   the user has moved since the tour placed it stays where they put
        %   it: a couple of pixels either way is the window manager's doing,
        %   not theirs.
            if isempty(this.Figure) || ~isvalid(this.Figure)
                return;
            end
            if max(abs(this.Figure.Position(1:2) - this.Placed(1:2))) > 2
                return;
            end
            this.Figure.Position = this.anchoredPosition();
            this.Placed = this.Figure.Position;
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

        function tf = makes(d)
        %MAKES  Whether step action D leaves behind something isDone can
        %   find, so that its absence after the step means the step was not
        %   done: a dialog closed without OK, or a step that failed. ERP &
        %   Report is not counted: its report node appears only when Quarto
        %   and R have rendered it, and the CSV it writes either way is in
        %   no tree.
            tf = ~isempty(d) && (ismember(d.kind, {'transform', 'template', 'applyToAll'}) ...
                || (strcmp(d.kind, 'ribbon') && strcmp(d.button, 'defineGrandAverage')));
        end

        function item = menuItemOf(kind)
        %MENUITEMOF  The item of a node's menu in the tree that step action
        %   KIND uses, as the menu labels it (alakazam-tree.js, CONTEXT_ITEMS),
        %   or '' for a step that only selects the node.
            switch kind
                case 'listEvents'
                    item = 'List events';
                case 'template'
                    item = 'Apply Template...';
                case 'applyToAll'
                    item = 'Apply to All Raw Files...';
                otherwise
                    item = '';
            end
        end

        function tour = resolve(tour, picks)
        %RESOLVE  TOUR as it is followed with PICKS (a struct, a choice's
        %   name to the value picked): a step 'when' another option is picked
        %   left out, and every {TOKEN} in a step's text, outlined button,
        %   path, entry and template filled in from the option picked at a
        %   choice before it. A choice PICKS does not name has its first
        %   option (withDefaults).
            if nargin < 2
                picks = struct();
            end
            picks = AlakazamTour.withDefaults(tour, picks);
            steps = tour.steps;
            keep = true(1, numel(steps));
            tokens = struct();
            for k = 1:numel(steps)
                s = steps(k);
                if isfield(s, 'when') && ~isempty(s.when)
                    [name, value] = AlakazamTour.condition(s.when);
                    keep(k) = isfield(picks, name) && strcmp(picks.(name), value);
                end
                if isfield(s, 'choice') && ~isempty(s.choice)
                    option = s.choice.options(strcmp({s.choice.options.value}, picks.(s.choice.name)));
                    for f = reshape(fieldnames(option.tokens), 1, [])
                        tokens.(f{1}) = option.tokens.(f{1});
                    end
                end
                steps(k) = AlakazamTour.fillIn(s, tokens);
            end
            tour.steps = steps(keep);
        end

        function picks = withDefaults(tour, picks)
        %WITHDEFAULTS  PICKS with every choice of TOUR that it does not name,
        %   or names with a value the choice does not offer, at its first
        %   option.
            for k = 1:numel(tour.steps)
                s = tour.steps(k);
                if ~isfield(s, 'choice') || isempty(s.choice)
                    continue;
                end
                values = {s.choice.options.value};
                name = s.choice.name;
                if ~isfield(picks, name) || ~any(strcmp(values, picks.(name)))
                    picks.(name) = values{1};
                end
            end
        end

        function [tours, picks] = variants(tour)
        %VARIANTS  TOUR resolved for every combination of its choices'
        %   options (one when it has none), with the picks of each: every way
        %   through it, for DemoToursTest.
            picks = {struct()};
            for k = 1:numel(tour.steps)
                s = tour.steps(k);
                if ~isfield(s, 'choice') || isempty(s.choice)
                    continue;
                end
                more = {};
                for p = picks
                    for o = s.choice.options
                        q = p{1};
                        q.(s.choice.name) = o.value;
                        more{end + 1} = q; %#ok<AGROW>
                    end
                end
                picks = more;
            end
            tours = cellfun(@(p) AlakazamTour.resolve(tour, p), picks, 'UniformOutput', false);
        end

        function opened = openLink(url, browse)
        %OPENLINK  Open URL, a link in a step's text, in the system's browser
        %   (BROWSE does the opening, for tests). Only an https address with
        %   no space in it is opened: the page makes links of nothing else,
        %   and nothing else a page sends is to be opened here either.
            if nargin < 2
                browse = @(u) web(u, '-browser');
            end
            url = char(url);
            opened = startsWith(url, 'https://') && ~any(isspace(url));
            if opened
                browse(url);
            end
        end
    end

    methods (Static, Access = private)
        function [name, value] = condition(when)
        %CONDITION  A step's 'when', NAME=VALUE, in its two parts.
            parts = strsplit(char(when), '=');
            name = strtrim(parts{1});
            value = strtrim(strjoin(parts(2:end), '='));
        end

        function s = fillIn(s, tokens)
        %FILLIN  Step S with each {TOKEN} of TOKENS replaced by its value, in
        %   the parts of a step that follow a choice (see resolve).
            names = fieldnames(tokens);
            if isempty(names)
                return;
            end
            put = @(t) AlakazamTour.replaceTokens(t, tokens, names);
            s.text = put(s.text);
            s.highlight = put(s.highlight);
            d = s.does;
            if ~isempty(d)
                if iscell(d.node)
                    d.node = cellfun(put, d.node, 'UniformOutput', false);
                end
                d.entry = put(d.entry);
                d.template = put(d.template);
                s.does = d;
            end
        end

        function t = replaceTokens(t, tokens, names)
            t = char(t);
            for n = 1:numel(names)
                t = strrep(t, ['{' names{n} '}'], char(tokens.(names{n})));
            end
        end

        function tf = isInstalled(entry)
        %ISINSTALLED  Whether the transformation ENTRY (Name.m) is on the
        %   path, as an installed plugin's is.
            [~, name] = fileparts(char(entry));
            tf = exist(name, 'file') == 2;
        end

        function release(tour)
        %RELEASE  The end of a step: the buttons back on, unless the tour
        %   was closed while its step ran (its window's close box).
            if isvalid(tour)
                tour.setBusy(false);
            end
        end

        function stopWatching(watcher)
        %STOPWATCHING  The end of a step: no more looking for its dialog.
            if ~isempty(watcher) && isvalid(watcher)
                stop(watcher);
                delete(watcher);
            end
        end

        function shown = guideSetting()
        %GUIDESETTING  Whether to show the guide: Settings, Graphics, Guided
        %   tour. Shown when the setting cannot be read.
            try
                shown = logical(AlakazamSettings.get('graphics', 'tour', 'showGuide'));
            catch
                shown = true;
            end
        end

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
        %BUILD  The window, at the main window's right edge: one page,
        %   AlakazamTour.html, which draws the step and its buttons.
            this.Figure = uifigure('Name', ['Alakazam tour: ' this.Tour.title], ...
                'Position', this.anchoredPosition(), ...
                'CloseRequestFcn', @(~, ~) delete(this));
            this.Placed = this.Figure.Position;
            try
                this.Figure.WindowStyle = 'alwaysontop';
            catch
                % Older MATLAB: an ordinary window, brought forward after
                % each step instead (doStep).
            end
            grid = uigridlayout(this.Figure, [1 1], 'Padding', [0 0 0 0]);
            this.GuideShown = AlakazamTour.guideSetting();
            this.Page = uihtml(grid, ...
                'HTMLSource', fullfile(fileparts(mfilename('fullpath')), 'AlakazamTour.html'), ...
                'HTMLEventReceivedFcn', @(~, evt) this.onPageEvent(evt));
        end

        function render(this)
        %RENDER  Send the page what it shows (see AlakazamTour.html).
            if isempty(this.Page) || ~isvalid(this.Page)
                return;
            end
            steps = this.Tour.steps;
            s = steps(this.Index);
            this.Page.Data = struct('tour', this.Tour.title, 'index', this.Index, ...
                'count', numel(steps), 'title', s.title, 'text', s.text, ...
                'status', this.StatusText, 'statusKind', this.StatusKind, 'busy', this.Busy, ...
                'pointing', ~isempty(s.highlight), 'guide', this.GuideShown, ...
                'choice', {this.choiceData(s)});
        end

        function data = choiceData(this, s)
        %CHOICEDATA  The choice step S offers, as the page shows it: its
        %   name, the options (value and label, a cell so that the page gets
        %   a list even of one) and the one picked; [] when it offers none.
            data = [];
            if ~isfield(s, 'choice') || isempty(s.choice)
                return;
            end
            c = s.choice;
            data = struct('name', c.name, 'picked', this.Picks.(c.name), ...
                'options', {arrayfun(@(o) struct('value', o.value, 'label', o.label), ...
                    c.options, 'UniformOutput', false)});
        end

        function setStatus(this, text, kind)
        %SETSTATUS  A note below the step's text: KIND 'done' (shown, not
        %   done again) or 'problem' (not done, and what to do).
            this.StatusText = text;
            this.StatusKind = kind;
            this.render();
        end

        function onPageEvent(this, evt)
        %ONPAGEEVENT  The page's buttons. next and back refuse while a step
        %   runs (see the class header), and so does End tour here.
            switch evt.HTMLEventName
                case 'next'
                    this.next();
                case 'back'
                    this.back();
                case 'end'
                    if ~this.Busy
                        delete(this);
                    end
                case 'guide'
                    this.showGuide(evt.HTMLEventData.show);
                case 'choose'
                    this.choose(evt.HTMLEventData.name, evt.HTMLEventData.value);
                case 'link'
                    AlakazamTour.openLink(evt.HTMLEventData.url);
            end
        end

        function showGuide(this, show)
        %SHOWGUIDE  The guide on or off, kept in the settings for the next
        %   tour. A settings file that cannot be written leaves the choice
        %   for this tour only.
            this.GuideShown = logical(show);
            try
                AlakazamSettings.set('graphics', 'tour', 'showGuide', this.GuideShown);
                AlakazamSettings.save();
            catch
            end
            this.render();
        end

        function showClick(this)
        %SHOWCLICK  Before the tour presses a ribbon button, show the click:
        %   an arrow glides to the outlined button and taps it
        %   (AlakazamRibbon.demoClick), and the press follows once it has.
            this.App.Ribbon.demoClick();
            pause(this.ClickSeconds);
        end

        function pointAtMessages(this)
        %POINTATMESSAGES  A step can end on a message left open, as List
        %   events' list, DefineBins' bins or Apply to All's "complete"
        %   (infoDialog): its OK gets the arrow, to close it. Any window
        %   with an OK but the main one and this one counts; one already
        %   pointed at is left as it is. The arrow goes with its message.
            for f = reshape(findall(groot, 'Type', 'figure'), 1, [])
                if f == this.App.MainFigure || f == this.Figure || isappdata(f, 'TourPointer')
                    continue;
                end
                ok = TourPointer.find(f, 'OK');
                if ~isempty(ok) && isa(ok, 'matlab.ui.control.Button')
                    setappdata(f, 'TourPointer', TourPointer(ok));
                end
            end
        end

        function showTreeClick(~, tree, node, item)
        %SHOWTREECLICK  Before the tour selects NODE, or uses an item of its
        %   menu (ITEM, '' for none), show the click in the tree: the arrow
        %   taps the node, and then ITEM in the node's menu
        %   (WorkSpaceTree.demoClick); the step follows once it has. A tree
        %   that cannot show it (a test's stand-in) is passed by.
            if ismethod(tree, 'demoClick')
                pause(tree.demoClick(node.Id, item));
            end
        end

        function pointed = pointInNewWindow(this, label, before)
        %POINTINNEWWINDOW  Point at control LABEL in a window the step opened
        %   and left open (not one of BEFORE), as Install plugins, which waits
        %   for the user rather than for the step. The arrow goes with its
        %   window, as a message's does (pointAtMessages, which then leaves
        %   that window alone). False when no such window has the control.
            pointed = false;
            for f = reshape(findall(groot, 'Type', 'figure'), 1, [])
                if any(f == before) || f == this.App.MainFigure || f == this.Figure ...
                        || isappdata(f, 'TourPointer')
                    continue;
                end
                target = TourPointer.find(f, label);
                if ~isempty(target)
                    setappdata(f, 'TourPointer', TourPointer(target));
                    pointed = true;
                    return;
                end
            end
        end

        function point = pointOf(this, index)
        %POINTOF  The control step INDEX asks the user to click ('' for none).
            point = '';
            s = this.Tour.steps(index);
            if isfield(s, 'point')
                point = char(s.point);
            end
        end

        function pointInMainWindow(this, label)
        %POINTINMAINWINDOW  Point at control LABEL in the plot on show, as a
        %   view's Bin menu, until the step changes. Only the tab on show is
        %   looked in: the others hold controls of the same names, at
        %   places nobody can see.
            tab = [];
            if isprop(this.App, 'PlotsTabGroup') && ~isempty(this.App.PlotsTabGroup)
                tab = this.App.PlotsTabGroup.SelectedTab;
            end
            if isempty(tab)
                return;
            end
            target = TourPointer.find(tab, label);
            if ~isempty(target)
                this.Pointer = TourPointer(target);
            end
        end

        function pos = anchoredPosition(this)
        %ANCHOREDPOSITION  Where the window goes: against the main window's
        %   right edge, just below the ribbon.
            main = this.App.MainFigure.Position;
            left = main(1) + main(3) - this.Size(1) - 24;
            bottom = main(2) + main(4) - this.Size(2) - 160;   % below the ribbon
            % Through fitOnScreen: the main window may be larger than a laptop
            % screen allows, and the tour's title bar must stay reachable.
            pos = fitOnScreen([left, max(bottom, 40), this.Size]);
        end

        function goTo(this, index)
        %GOTO  Show step INDEX, clamped to the tour, and outline its button.
        %   Only the window changes: doStep does the step.
            steps = this.Tour.steps;
            this.Index = min(max(round(index), 1), numel(steps));
            this.StatusText = '';
            this.StatusKind = '';
            delete(this.Pointer);   % the last step's "click here" is not this one's
            this.Pointer = [];
            this.render();
            this.App.Ribbon.highlight(steps(this.Index).highlight);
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
            this.setBusy(true);
            restore = onCleanup(@() AlakazamTour.release(this));
            drawnow;   % the step's text shows before its dialog opens
            try
                if this.isDone(d)
                    this.showResult(d);
                    this.setStatus(['You have done this step already, so the tour shows it ' ...
                        'rather than doing it again.'], 'done');
                else
                    % Where to click: in the dialog the step opens, while
                    % it waits (TourPointer.watch), or else in the main
                    % window once the step is done.
                    point = this.pointOf(this.Index);
                    watcher = [];
                    if ~isempty(point)
                        watcher = TourPointer.watch(point, [this.App.MainFigure, this.Figure]);
                    end
                    stopWatching = onCleanup(@() AlakazamTour.stopWatching(watcher));
                    before = findall(groot, 'Type', 'figure');
                    this.perform(d);
                    pointedInDialog = ~isempty(watcher) && isvalid(watcher) && watcher.UserData;
                    clear stopWatching
                    if ~isempty(point) && ~pointedInDialog && ~this.pointInNewWindow(point, before)
                        this.pointInMainWindow(point);
                    end
                    this.pointAtMessages();
                    % Next does the step after the one shown, so a step is
                    % done again from the one before it: Back, then Next.
                    if isempty(this.Status) && AlakazamTour.makes(d) && ~this.isDone(d)
                        this.setStatus(['This step made nothing: its dialog was closed ' ...
                            'without OK, or the step did not work. To do it again, press ' ...
                            'Back, then Next.'], 'problem');
                    end
                end
            catch err
                this.setStatus(sprintf('That did not work: %s', err.message), 'problem');
            end
            if isvalid(this.Figure)
                figure(this.Figure);   % back in front, for the next step
            end
        end

        function setBusy(this, busy)
        %SETBUSY  A step is running, or has finished: the page's buttons off
        %   or on (see the class header).
            this.Busy = busy;
            this.render();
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
                case 'installPlugin'
                    tf = AlakazamTour.isInstalled(d.entry);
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
                case 'installPlugin'
                    app.onManagePlugins(d.plugin);   % the list, saying it is installed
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
                    this.setStatus(['There is no grand average yet. ' this.howToRedo()], 'problem');
                    return;
                end
                this.select(tree, AlakazamTour.newest(nodes));
                return;
            end

            if iscell(d.node)
                node = AlakazamTour.findNode(app.Workspace.Tree, d.node);
                if isempty(node)
                    this.setStatus(sprintf('This step works on %s, which is not in the tree. %s', ...
                        AlakazamTour.describePath(d.node), this.howToRedo()), 'problem');
                    return;
                end
                this.showTreeClick(app.Workspace.Tree, node, AlakazamTour.menuItemOf(d.kind));
                this.select(app.Workspace.Tree, node);
            end

            switch d.kind
                case 'open'
                    % Selecting it has drawn it.
                case 'transform'
                    install = this.installStepFor(d.entry);
                    if ~isempty(install) && ~AlakazamTour.isInstalled(d.entry)
                        [~, transformId] = fileparts(d.entry);
                        this.setStatus(sprintf(['%s is a plugin, and it is not installed yet. To ' ...
                            'install it, go Back to step %d and press Next, which opens Install ' ...
                            'plugins on it again.'], transformId, install - 1), 'problem');
                        return;
                    end
                    this.seedSettings(d);
                    this.showClick();
                    app.onRibbonAction(['transform:' d.entry]);
                case 'installPlugin'
                    this.showClick();
                    app.onManagePlugins(d.plugin);
                case 'ribbon'
                    this.showClick();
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

        function k = installStepFor(this, entry)
        %INSTALLSTEPFOR  The step before the one shown that installs the
        %   plugin of transformation ENTRY, or [] when the tour installs none:
        %   Alakazam's own steps need no installing.
            k = [];
            for j = 1:this.Index - 1
                d = this.Tour.steps(j).does;
                if ~isempty(d) && strcmp(d.kind, 'installPlugin') && strcmp(d.entry, entry)
                    k = j;
                    return;
                end
            end
        end

        function text = howToRedo(this)
        %HOWTOREDO  How to do the step that what this one needs comes from:
        %   the first step before it that makes something (makes) and has
        %   not made it. Next does the step after the one shown, so that step
        %   is done again from the one before it; "go Back to that step and
        %   press Next", as this once said, did the step after it instead.
            for k = 1:this.Index - 1
                d = this.Tour.steps(k).does;
                if AlakazamTour.makes(d) && ~this.isDone(d)
                    if k > 1
                        text = sprintf(['Step %d, %s, has not been done. To do it now, go ' ...
                            'Back to step %d and press Next, or do it by hand.'], ...
                            k, this.Tour.steps(k).title, k - 1);
                        return;
                    end
                    break;   % the first step is done as the tour opens, never by Next
                end
            end
            text = ['Do the step that makes it by hand, or go Back to an earlier step and ' ...
                'press Next from there.'];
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
