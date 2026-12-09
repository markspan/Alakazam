classdef AlakazamRibbon < handle
%ALAKAZAMRIBBON  A uihtml-based control strip (Home / Tools / Grand Average),
%   replacing the Toolstrip ribbon (see migration.md): a real MathWorks
%   Toolstrip cannot attach to anything but the undocumented
%   matlab.ui.container.internal.AppContainer, which Alakazam no longer
%   uses. uihtml is already a proven pattern in this app -- see
%   WorkSpaceTree, which wraps a full JS tree component the same way -- and
%   a ribbon is a much simpler case (static layout, no drag gestures), so
%   this is hand-written directly (AlakazamRibbon.html) rather than built
%   with the npm/esbuild tooling src/webtree/ needed for its third-party tree
%   library.
%
%   The MATLAB-side node model (tabs -> groups -> items) is built from the
%   manifests (<Name>/<Name>.json) under each transformation root, the
%   built-in src/Transformations first and the installed plugins' folder
%   after it (see Plugins), and pushed to the JS side as a single Data
%   snapshot (via uihtml's Data property). REFRESH rebuilds it when a plugin
%   is installed or removed. Icons are embedded as base64 data URIs so the
%   HTML page stays fully self-contained (no relative file-path resolution),
%   which is also what lets a plugin's icon, outside src, be shown at all.
%
%   Data shape (see AlakazamRibbon.html for the JS side):
%     { tabs: [ { id, title, groups: [ { title, items: [
%           {id, label, tooltip, icon}, ... ] }, ... ] }, ... ],
%       activeTab: <id> }
%   Events sent to MATLAB (htmlComponent.sendEventToMATLAB):
%     itemPushed  {id}   -- a button was clicked; id is either a fixed
%                           action string or "transform:<Entry>"
%     tabChanged  {id}   -- the active tab changed
%     groupExpand {tabId, groupIndex, left, top, width, height} -- a
%                           collapsible group's title bar was clicked to
%                           unfold it; left/top/width/height is that group's
%                           own on-page rect (CSS pixels, top-left origin, as
%                           reported by getBoundingClientRect()).
%     groupCollapse {}    -- the open group's title bar was clicked again
%     contentWidth {width} -- sent once, right after the first render: the
%                           widest any one tab's own content needs to be to
%                           show without a horizontal scrollbar (see
%                           AlakazamRibbon.html's own alzMeasureAndReport-
%                           Width). Alakazam.setupMainWindow widens
%                           MainFigure at startup if it would otherwise be
%                           narrower than this -- see ContentWidthMeasuredFcn.
%
%   Overflow groups (more items than fit in one row) used to unfold in
%   place, which meant growing the whole ribbon row height (and pushing
%   everything below it down) whenever any group unfolded. That is gone:
%   a group now opens as a small floating popup positioned directly under
%   it, drawn over the plots area rather than resizing anything (see
%   PopupComponent below and showPopup/hidePopup). uihtml itself clips to
%   its own box like an iframe -- CSS alone can't make content spill past
%   AlakazamRibbon.html's own rectangle -- so the popup is a second uihtml
%   component, parented directly to the figure (not to Grid/the ribbon's
%   own uigridlayout cell) so it floats free of the grid and can be
%   positioned/sized in figure pixel coordinates on demand.
%
%   Click-away-to-dismiss (the standard "click anywhere else closes the
%   dropdown" behaviour) is done via a temporary MainFigure.
%   WindowButtonDownFcn hook while the popup is open (see showPopup/
%   hidePopup/onFigureClickAway), the same figure-level Window*Fcn
%   pattern Alakazam's own splitter dragging already uses (see
%   beginTreeResize/beginTreesSplitResize). An earlier version used an
%   opaque full-figure "scrim" uipanel instead; that had to be
%   uistack(...,'top')'d above everything (the ribbon is built before
%   TreeGrid/PlotsTabGroup exist, see setupMainWindow) to reliably catch
%   the click, which meant it also visually covered the trees and plots
%   the moment any popup opened. A WindowButtonDownFcn hook needs no
%   visible element at all, so nothing gets hidden.
%
%   See also WORKSPACETREE, ALAKAZAM.

    properties (SetAccess = private)
        Component       % the uihtml component
        Grid            % 1x1 uigridlayout the component fills; see the constructor
        PopupComponent  % uihtml, the floating group-overflow popup (hidden until needed)
    end

    properties
        % Callback function handles: fcn(id)/fcn(width). Mirror
        % WorkSpaceTree's *Fcn callback-property style.
        ItemPushedFcn = function_handle.empty
        ContentWidthMeasuredFcn = function_handle.empty
    end

    properties (Access = private)
        TabsData    % cell array of tab structs, built once from Transformations/*.json
        ActiveTab = "home"
        PopupOpen = false                    % true while PopupComponent is visible; see showPopup/hidePopup
        PrevWindowButtonDownFcn = []          % MainFigure's WindowButtonDownFcn, saved while the popup is open
    end

    properties (Access = private, Constant)
        % Popup grid metrics, kept in one place since MATLAB has to size and
        % position the popup itself (see showPopup) -- these must stay in
        % rough visual agreement with the .alz-item/.alz-group-title rules in
        % AlakazamRibbonPopup.html. Approximate by design (real row heights
        % depend on label wrapping); tune here first if the popup looks off
        % once seen live, before touching the HTML/CSS.
        PopupCols        = 4    % MINIMUM items per row: sets the popup's floor width, not its row count (see showPopup)
        PopupItemRowPx   = 58   % px per row of items (item box + gaps)
        PopupTitleBarPx  = 24   % px for the popup's own title bar
        PopupPaddingPx   = 14   % px total (top+bottom) panel padding
        PopupColWidthPx  = 68   % px per column, for the floor width above

        % HOW MANY ITEMS ACTUALLY FIT PER ROW, which is what the row count
        % has to follow. These two mirror AlakazamRibbonPopup.html's own
        % .pop-item width and .pop-items gap/padding, and they are the
        % numbers to change if that CSS changes -- the row count is derived
        % from them rather than assumed, because assuming it is what left a
        % 12-item popup three rows tall with two rows of content.
        PopupItemWidthPx = 62   % .pop-item width
        PopupItemGapPx   = 2    % .pop-items gap
        PopupItemsPadPx  = 6    % .pop-items padding, both sides (3 + 3)
    end

    methods
        function this = AlakazamRibbon(parent, transRoots, varargin)
        %ALAKAZAMRIBBON  Build the ribbon inside PARENT (a figure or uipanel),
        %   discovering transformations under TRANSROOTS: one folder, or
        %   several in order of precedence (Plugins.roots). Remaining
        %   NAME,VALUE pairs set the *Fcn callback properties.
            for k = 1:2:numel(varargin)
                this.(varargin{k}) = varargin{k + 1};
            end

            this.TabsData = this.buildTabsData(transRoots);

            % uihtml has no Units property and does not auto-fill its parent
            % (see WorkSpaceTree for the same note): a 1x1 uigridlayout is
            % the standard way to make it fill and track its container.
            this.Grid = uigridlayout(parent, [1 1], 'Padding', [0 0 0 0]);

            htmlFile = fullfile(fileparts(mfilename('fullpath')), 'AlakazamRibbon.html');
            this.Component = uihtml(this.Grid, 'HTMLSource', htmlFile, 'Data', this.buildData());
            this.Component.HTMLEventReceivedFcn = @(~, evt) this.onEvent(evt);

            this.buildPopup(parent);
        end
    end

    methods
        function refresh(this, transRoots)
        %REFRESH  Scan TRANSROOTS again and redraw, after a plugin was
        %   installed or removed. The page redraws itself when its Data
        %   changes (AlakazamRibbon.html's DataChanged listener), so no
        %   restart is needed for the new button to appear.
            this.TabsData = this.buildTabsData(transRoots);
            this.Component.Data = this.buildData();
        end

        function found = highlight(this, itemId)
        %HIGHLIGHT  Outline the button ITEMID, showing its tab first, for a
        %   guided tour (AlakazamTour) pointing at what to press. ITEMID is
        %   an item id as onRibbonAction receives it ('help',
        %   'transform:Filter'); '' takes the outline away. FOUND is false
        %   when no tab has that button, in which case nothing changes.
        %
        %   The outline is the page's to draw (AlakazamRibbon.html,
        %   alzHighlight), which keeps it across a redraw. A button in a
        %   group's overflow cannot be seen, so the page outlines the
        %   group's title as well, the control that shows it.
            itemId = char(itemId);
            tabId = '';
            if ~isempty(itemId)
                tabId = this.tabOf(itemId);
            end
            found = isempty(itemId) || ~isempty(tabId);
            if ~found
                return;
            end
            try
                sendEventToHTMLSource(this.Component, 'highlight', ...
                    struct('tabId', tabId, 'itemId', itemId));
            catch
                % A MATLAB without sendEventToHTMLSource (before R2023a):
                % the tour still names the button in its text.
            end
        end

        function demoClick(this)
        %DEMOCLICK  Show a click on the outlined button (highlight): an arrow
        %   glides to it, taps it and sends out a ring, once, in a little
        %   under a second (AlakazamRibbon.html, alzDemoClick). The guided
        %   tour shows it before it presses the button itself, so that the
        %   user sees where the step's button is. Nothing when no button is
        %   outlined.
            try
                sendEventToHTMLSource(this.Component, 'demoClick', struct());
            catch
                % Before R2023a: no click shown, the outline still is.
            end
        end
    end

    methods (Access = private)
        function tabId = tabOf(this, itemId)
        %TABOF  The id of the tab holding the button ITEMID, or '' if none.
            tabId = '';
            for t = 1:numel(this.TabsData)
                groups = this.TabsData{t}.groups;
                for g = 1:numel(groups)
                    items = groups{g}.items;
                    if any(cellfun(@(item) strcmp(item.id, itemId), items))
                        tabId = this.TabsData{t}.id;
                        return;
                    end
                end
            end
        end

        function buildPopup(this, parent)
        %BUILDPOPUP  Create the (hidden) PopupComponent used by an overflow
        %   group's dropdown, parented directly to the figure with an
        %   explicit pixel Position -- not to Grid, which is pinned inside
        %   the fixed-height ribbon row -- so it floats free of the app's
        %   uigridlayout and can be positioned over the plots area on demand
        %   (see showPopup). A component parented straight to a uifigure
        %   with Position set is not grid-managed and can overlap whatever
        %   else is drawn there, which is exactly the "floats over the
        %   plots area" effect this replaces the old row-resize with.
        %   Click-away-to-dismiss is wired in showPopup/hidePopup via
        %   MainFigure.WindowButtonDownFcn, not a visible element, so there
        %   is nothing else to build here. Built once up front rather than
        %   lazily on first use, so the first group-overflow click isn't
        %   slowed down by construction.
            fig = ancestor(parent, 'figure');

            popupHtmlFile = fullfile(fileparts(mfilename('fullpath')), 'AlakazamRibbonPopup.html');
            this.PopupComponent = uihtml(fig, 'HTMLSource', popupHtmlFile, ...
                'Visible', 'off', 'Position', [1 1 200 100]);
            this.PopupComponent.HTMLEventReceivedFcn = @(~, evt) this.onPopupEvent(evt);
        end
    end

    methods (Access = private)
        function data = buildData(this)
            data = struct('tabs', {this.TabsData}, 'activeTab', char(this.ActiveTab));
        end

        function onEvent(this, evt)
        %ONEVENT  Dispatch one bridge event from the JS side. See
        %   AlakazamRibbon.html for the exact event/payload shapes.
            name = evt.HTMLEventName;
            d = evt.HTMLEventData;
            switch name
                case 'itemPushed'
                    this.invoke(this.ItemPushedFcn, d.id);
                case 'tabChanged'
                    this.ActiveTab = string(d.id);
                    this.hidePopup();   % switching tabs closes any open group popup
                case 'groupExpand'
                    this.showPopup(d);
                case 'groupCollapse'
                    this.hidePopup();
                case 'contentWidth'
                    this.invoke(this.ContentWidthMeasuredFcn, d.width);
            end
        end

        function onPopupEvent(this, evt)
        %ONPOPUPEVENT  Dispatch a bridge event from AlakazamRibbonPopup.html
        %   (the floating dropdown), a separate uihtml page from the main
        %   ribbon's -- see buildPopup.
            name = evt.HTMLEventName;
            d = evt.HTMLEventData;
            switch name
                case 'itemPushed'
                    this.hidePopup();          % close the dropdown, then act,
                    this.invoke(this.ItemPushedFcn, d.id);   % matching the main
                    % ribbon's own alzClosePopup-before-dispatch ordering in
                    % AlakazamRibbon.html, so a transformation firing and the
                    % popup closing never race visually.
                case 'closePopup'
                    this.hidePopup();
            end
        end

        function showPopup(this, d)
        %SHOWPOPUP  Position and reveal the floating dropdown for one
        %   overflowing group. D is the groupExpand payload from
        %   AlakazamRibbon.html: {tabId, groupIndex, left, top, width,
        %   height}, where left/top/width/height is that group's own
        %   on-page rect in CSS pixels (top-left origin), as measured by
        %   the ribbon HTML itself via getBoundingClientRect().
            tab = this.TabsData(cellfun(@(t) strcmp(t.id, char(d.tabId)), this.TabsData));
            if isempty(tab)
                return;
            end
            groups = tab{1}.groups;
            gi = double(d.groupIndex) + 1;   % JS is 0-based, MATLAB is 1-based
            if gi < 1 || gi > numel(groups)
                return;
            end
            group = groups{gi};
            items = group.items;

            % --- figure-relative position -------------------------------
            % getpixelposition(..., true) resolves the ribbon uihtml
            % component's actual on-screen rect relative to the figure,
            % correctly accounting for it being nested inside Grid inside
            % ToolbarGrid inside MainGrid -- this is the one MATLAB call
            % that understands nested uigridlayouts, so it is used instead
            % of reading Component.Position directly (which is not
            % meaningful for a grid-managed child).
            ribbonRect = getpixelposition(this.Component, true);   % [left bottom width height]
            fig = ancestor(this.Component, 'figure');

            % d.left/d.top are top-left-origin CSS pixels, measured within
            % the ribbon HTML page (which exactly fills Component, so this
            % is a 1:1 pixel match with no separate DPI/scroll correction
            % needed). Figure coordinates are bottom-left-origin. The popup
            % is anchored to the group's TOP edge, not its bottom: it is
            % taller than the group it is replacing, so lining its own top
            % edge up with the group's top edge makes it open by drawing
            % over the group (and the rest of the ribbon row) rather than
            % hanging as a separate flyout below the ribbon strip.
            groupTopFromPageTop = double(d.top);
            anchorY = ribbonRect(2) + (ribbonRect(4) - groupTopFromPageTop);
            anchorX = ribbonRect(1) + double(d.left);

            % PopupCols sets the MINIMUM width (never narrower than this many
            % columns); it does not decide the row count. The popup is at
            % least as wide as the group it drops from, and the group is now
            % wide enough for six items, so AlakazamRibbonPopup.html's own
            % flex-wrap puts six on a row whatever PopupCols says. Deriving
            % the rows from PopupCols instead left a 12-item group sized for
            % ceil(12/4) = 3 rows while the content wrapped into 2, i.e. an
            % empty row of dead space. So the width is settled FIRST
            % (including the on-screen clamp below, which can narrow it), and
            % the rows follow from the width that actually applies.
            nCols = min(this.PopupCols, max(1, numel(items)));
            popupWidth = max(double(d.width), nCols * this.PopupColWidthPx);

            % Keep the popup on-screen if the group sits near the figure's
            % right/bottom edge (it opens downward from the group, so only
            % the right edge needs clamping in the common case; a group
            % near the very bottom of a very short window is not a
            % realistic layout here since the ribbon is always the top row).
            popupWidth = min(popupWidth, fig.Position(3) - 4);
            anchorX = min(anchorX, fig.Position(3) - popupWidth - 2);
            anchorX = max(anchorX, 2);

            nRows = ceil(numel(items) / this.popupColsAtWidth(popupWidth));
            popupHeight = this.PopupTitleBarPx + nRows * this.PopupItemRowPx + this.PopupPaddingPx;

            this.PopupComponent.Data = struct('title', group.title, 'items', {items});
            this.PopupComponent.Position = [anchorX, anchorY - popupHeight, popupWidth, popupHeight];

            this.PopupComponent.Visible = 'on';
            % PopupComponent was built before TreeGrid/PlotsTabGroup exist
            % (see buildPopup), so creation order alone would put it behind
            % those -- explicitly restack on every open instead.
            uistack(this.PopupComponent, 'top');

            % Click-away-to-dismiss: hook MainFigure's WindowButtonDownFcn
            % for as long as the popup is open (see onFigureClickAway),
            % restoring whatever handler was there before on close. Saved
            % only on the first open of a (possibly re-targeted) popup, so
            % switching straight from one overflow group to another via
            % onEvent's groupExpand case doesn't clobber the real saved
            % handler with our own.
            if ~this.PopupOpen
                this.PrevWindowButtonDownFcn = fig.WindowButtonDownFcn;
            end
            fig.WindowButtonDownFcn = @(~, ~) this.onFigureClickAway();
            this.PopupOpen = true;
        end

        function onFigureClickAway(this)
        %ONFIGURECLICKAWAY  MainFigure.WindowButtonDownFcn while the popup
        %   is open (see showPopup/hidePopup). A click landing on the popup
        %   itself is handled by AlakazamRibbonPopup.html directly (see
        %   onPopupEvent); this only needs to close the popup when the
        %   click lands anywhere else.
            if isempty(this.PopupComponent) || ~isvalid(this.PopupComponent)
                return;
            end
            fig = ancestor(this.Component, 'figure');
            pt = fig.CurrentPoint;              % [x y], figure pixels, bottom-left origin
            r = this.PopupComponent.Position;   % [left bottom width height]
            inside = pt(1) >= r(1) && pt(1) <= r(1) + r(3) && ...
                     pt(2) >= r(2) && pt(2) <= r(2) + r(4);
            if ~inside
                this.hidePopup();
            end
        end

        function cols = popupColsAtWidth(this, popupWidth)
        %POPUPCOLSATWIDTH  How many items AlakazamRibbonPopup.html will
        %   actually fit on one row at POPUPWIDTH, which is what the popup's
        %   row count (and so its height) has to be derived from.
        %
        %   The +pitch-minus-gap term is the usual flex-wrap arithmetic: n
        %   items need n*width + (n-1)*gap, so the count that fits in W is
        %   floor((W + gap) / (width + gap)) -- the last item needs no
        %   trailing gap. At least 1, so a popup narrower than one item
        %   still reports one column instead of zero (which would make the
        %   row count Inf).
            usable = double(popupWidth) - this.PopupItemsPadPx;
            pitch = this.PopupItemWidthPx + this.PopupItemGapPx;
            cols = floor((usable + this.PopupItemGapPx) / pitch);
            cols = max(1, cols);
        end

        function hidePopup(this)
        %HIDEPOPUP  Close the floating dropdown, if one is open. Safe to
        %   call unconditionally (tab changes, item pushes, and
        %   onFigureClickAway all just call this without checking state
        %   first).
            if ~isempty(this.PopupComponent) && isvalid(this.PopupComponent)
                this.PopupComponent.Visible = 'off';
            end
            if this.PopupOpen
                fig = ancestor(this.Component, 'figure');
                if ~isempty(fig) && isvalid(fig)
                    fig.WindowButtonDownFcn = this.PrevWindowButtonDownFcn;
                end
                this.PopupOpen = false;
                this.PrevWindowButtonDownFcn = [];
            end
        end

        function invoke(~, fcn, varargin)
        %INVOKE  Call FCN(VARARGIN{:}) if it is set, matching WorkSpaceTree's
        %   own guarded-callback idiom.
            if ~isempty(fcn)
                fcn(varargin{:});
            end
        end

        function tabs = buildTabsData(this, transRoots)
        %BUILDTABSDATA  Assemble the tabs->groups->items data: Home
        %   (WorkSpace + Settings), Tools (one group per Transformations
        %   Section, one item per uniquely-named transformation within it --
        %   the Category sub-grouping the old Toolstrip Gallery had is
        %   flattened here, same simplification the uibutton-grid toolbar
        %   this replaces already made), and Grand Average.
        %
        %   Every list (tabs/groups/items) is built as a CELL array of
        %   structs, not a struct array: jsonencode (and uihtml's Data
        %   serialization, which uses the same conversion) collapses a
        %   scalar/single-element struct array to a bare JSON object rather
        %   than a one-element array, which would break the JS side's
        %   .forEach calls for any single-item group (Settings, Grand
        %   Average) -- confirmed empirically before writing this. Cell
        %   arrays always serialize as JSON arrays regardless of element
        %   count, so every list here uses one.
            % Hand-drawn SVG source for every ribbon-only icon (View/
            % WorkSpace/Settings/Grand Average) lives in src/Icons/, next to
            % this file -- see encodeSvgFile.
            iconsDir = fullfile(fileparts(mfilename('fullpath')), 'Icons');

            homeGroups = { ...
                struct('title', 'Workspace', 'items', {this.workspaceItems(iconsDir)}), ...
                struct('title', 'Design',    'items', {this.designItems(iconsDir)}), ...
                struct('title', 'Settings',  'items', {this.settingsItems(iconsDir)}), ...
                struct('title', 'Plugins',   'items', {this.pluginItems(iconsDir)}), ...
                struct('title', 'View',      'items', {this.viewItems(iconsDir)}), ...
                struct('title', 'Help',      'items', {this.helpItems(iconsDir)}), ...
                struct('title', 'About',     'items', {this.aboutItems(iconsDir)})};

            grandAverageGroups = { ...
                struct('title', 'Group Averages', 'items', {this.grandAverageItems(iconsDir)})};

            measurementsGroups = { ...
                struct('title', 'Batch Export', 'items', {this.measurementsItems(iconsDir)}), ...
                struct('title', 'Cluster Statistics', 'items', {this.clusterStatsItems(iconsDir)}), ...
                struct('title', 'Data Quality', 'items', {this.dataQualityItems(iconsDir)}), ...
                struct('title', 'Reproducibility', 'items', {this.analysisScriptItems(iconsDir)})};

            tabs = { ...
                struct('id', 'home', 'title', 'Alakazam', 'groups', {homeGroups}), ...
                struct('id', 'tools', 'title', 'Tools', ...
                    'groups', {this.transformationGroups(transRoots)}), ...
                struct('id', 'grandAverage', 'title', 'Grand Average', ...
                    'groups', {grandAverageGroups}), ...
                struct('id', 'measurements', 'title', 'Export/Report', ...
                    'groups', {measurementsGroups})};
        end

        function items = workspaceItems(this, iconsDir)
        %WORKSPACEITEMS  Open/Save/Edit/Clear for the current WorkSpace
        %   session. Hand-drawn SVG read from src/Icons/ (encodeSvgFile),
        %   matching viewItems' style (fill="none", #4a7fc9 stroke) rather
        %   than the encodeIcon(pngPath) MathWorks toolstrip icons used
        %   elsewhere in this file -- Open/Save previously borrowed
        %   mismatched mpcdesigner icons, and Edit/Clear both incorrectly
        %   reused the Save icon (there was no distinct pair available in
        %   the bundled sets); one clean, consistent icon per action now.
            items = { ...
                struct('id', 'openWorkspace', 'label', 'Open WorkSpace', ...
                    'tooltip', 'Open a Workspace', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'OpenWorkspace.svg'))), ...
                struct('id', 'saveWorkspace', 'label', 'Save WorkSpace', ...
                    'tooltip', 'Save current WorkSpace into a session for future use', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'SaveWorkspace.svg'))), ...
                struct('id', 'editWorkspace', 'label', 'Edit WorkSpace', ...
                    'tooltip', 'Edit current WorkSpace', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'EditWorkspace.svg'))), ...
                struct('id', 'clearWorkspace', 'label', 'Clear WorkSpace', ...
                    'tooltip', 'Rawload current WorkSpace', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'ClearWorkspace.svg'))), ...
                struct('id', 'clearOtherAnalyses', 'label', 'Clear Other', ...
                    'tooltip', ['Delete every OTHER subject''s whole analysis, keeping just one subject''s ' ...
                        'branches untouched: the selected root, or the top subject if none is selected'], ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'ClearOtherAnalyses.svg')))};
        end

        function items = designItems(this, iconsDir)
        %DESIGNITEMS  Statistical-design setup for the current WorkSpace --
        %   currently just "Grouping" (see WorkSpace.editSubjects): linking
        %   multi-session recordings to the same subject and assigning
        %   between-subjects groups, for the Export/Report statistics
        %   reports. Its own ribbon group (Home tab, next to Workspace),
        %   not folded into Workspace itself -- this is about the analysis
        %   design, not about the workspace's own directories/session file,
        %   and a natural home for any future design-level setting.
            items = { ...
                struct('id', 'editSubjects', 'label', 'Grouping', ...
                    'tooltip', ['Link multi-session recordings (day 1/2, ...) to the same subject, and assign ' ...
                        'between-subjects groups, for the Export/Report statistics reports'], ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'EditGroups.svg'))), ...
                struct('id', 'showDesign', 'label', 'Show Design', ...
                    'tooltip', ['Show the study design read from this workspace: factors, their levels, ' ...
                        'and how many subjects are in each cell'], ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'ShowDesign.svg')))};
        end

        function items = settingsItems(this, iconsDir)
        %SETTINGSITEMS  Global settings dialog launcher. Hand-drawn SVG gear
        %   read from src/Icons/ (see workspaceItems for why: matches
        %   viewItems' style instead of the mismatched control_app_24.png
        %   bundled icon).
            icon = this.encodeSvgFile(fullfile(iconsDir, 'Settings.svg'));
            items = {struct('id', 'settings', 'label', 'Global', ...
                'tooltip', 'Edit the global Alakazam settings', 'icon', icon)};
        end

        function items = pluginItems(this, iconsDir)
        %PLUGINITEMS  Install a plugin from a zip file or a link, and list the
        %   installed ones (see Plugins). Icons: a jigsaw piece, with a plus
        %   for installing.
            items = { ...
                struct('id', 'managePlugins', 'label', 'Install plugins', ...
                    'tooltip', 'The plugins on offer and those installed: install, upgrade or uninstall them', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'InstallPlugin.svg'))), ...
                struct('id', 'installPlugin', 'label', 'From a link', ...
                    'tooltip', 'Install a plugin from a zip file or any link (a GitHub repository, release or folder)', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'Plugins.svg')))};
        end

        function items = helpItems(this, iconsDir)
        %HELPITEMS  In-app help viewer launcher (see Alakazam.onHelp) --
        %   the manual, rendered and searchable (Ctrl+F) right here, for a
        %   user who is never going to open a documentation folder in a
        %   repository. Beside it, the guided tour (Alakazam.onTour), which
        %   shows the same ground in the application itself.
            icon = this.encodeSvgFile(fullfile(iconsDir, 'Help.svg'));
            items = {struct('id', 'help', 'label', 'Help', ...
                'tooltip', 'Open the manual, in the application', ...
                'icon', icon), ...
                struct('id', 'tour', 'label', 'Tour', ...
                'tooltip', 'A guided tour of Alakazam, step by step on example data', ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'Tour.svg')))};
        end

        function items = aboutItems(this, iconsDir)
        %ABOUTITEMS  The About box launcher (see Alakazam.onAbout) and the
        %   update checker (see Alakazam.onUpdate): version, author, licence,
        %   where to report a problem, and whether a newer release exists.
        %
        %   Its own group rather than sharing Help's. The two are both
        %   "information about the application" in the abstract, but Help
        %   is a working reference the user opens mid-analysis and comes
        %   back to, while About/Update are looked at occasionally and
        %   answer a different question entirely -- which version am I
        %   running, who do I tell, is there a newer one. A group of its own
        %   also lets the application's mark sit under its own name at the
        %   end of the tab.
        %
        %   The About icon is the application's own artwork
        %   (src/Icons/Alakazam.svg), the same file the About box itself
        %   uses at 96px. SVG rather than a bitmap because one file has to
        %   serve both sizes, and because MATLAB's own image components read
        %   SVG but not WebP (uiimage: "Valid file formats are one of the
        %   following: png, jpg, jpeg, gif, svg").
        %
        %   Update is a plain click -- no startup or timer-driven check
        %   anywhere else in the app, see Alakazam.onUpdate's own header.
            items = { ...
                struct('id', 'about', 'label', 'About', ...
                    'tooltip', 'Version, author, licence and where to report a problem', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'Alakazam.svg'))), ...
                struct('id', 'update', 'label', 'Update', ...
                    'tooltip', 'Check GitHub for a newer release', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'Update.svg')))};
        end

        function items = viewItems(this, iconsDir)
        %VIEWITEMS  Tabs/Grid/Stack toggle for the plots area (see
        %   Alakazam.setPlotsViewMode). No tile/grid icon exists in the
        %   bundled MathWorks toolstrip icon sets, so these are hand-drawn
        %   SVG read from src/Icons/ (encodeSvgFile) rather than the
        %   encodeIcon(pngPath) used elsewhere in this file -- an <img>
        %   inside this uihtml page renders an SVG data URI fine (ordinary
        %   web behaviour; this is unrelated to
        %   matlab.ui.control.Button.Icon, which does NOT accept an SVG data
        %   URI, only a real file path -- checked separately, not a concern
        %   here since the ribbon is HTML, not MATLAB uicomponents).
            items = { ...
                struct('id', 'viewTabs', 'label', 'Tabs', ...
                    'tooltip', 'Show one open dataset at a time', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'ViewTabs.svg'))), ...
                struct('id', 'viewGrid', 'label', 'Grid', ...
                    'tooltip', 'Show every open dataset at once, arranged in a grid', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'ViewGrid.svg'))), ...
                struct('id', 'viewStack', 'label', 'Stack', ...
                    'tooltip', 'Show every open dataset at once, stacked in one column', ...
                    'icon', this.encodeSvgFile(fullfile(iconsDir, 'ViewStack.svg')))};
        end

        function items = grandAverageItems(this, iconsDir)
        %GRANDAVERAGEITEMS  "Define Grand Average..." launcher and "Export
        %   Grand Averages..." exporter. Hand-drawn SVGs read from
        %   src/Icons/ (see workspaceItems for why: matches the rest of the
        %   ribbon's own icon set instead of a borrowed, mismatched
        %   MathWorks toolstrip icon -- Define Grand Average used to reuse
        %   control_app_24.png, an unrelated generic "app" icon). Define
        %   Grand Average's icon: three thin mini-waveforms (individual
        %   subjects' averages) converge into one bold waveform (the grand
        %   average), the same visual idea the feature itself implements.
        %   Export's icon: a small data table with an arrow breaking out of
        %   it, matching the tabular CSV format it writes.
            defineIcon = this.encodeSvgFile(fullfile(iconsDir, 'GrandAverage.svg'));
            exportIcon = this.encodeSvgFile(fullfile(iconsDir, 'ExportGrandAverages.svg'));
            items = {struct('id', 'defineGrandAverage', 'label', 'Define Grand Average...', ...
                'tooltip', 'Combine several subjects'' Average results into one grand average', ...
                'icon', defineIcon), ...
                struct('id', 'grandAveragePerCell', 'label', 'Per Design Cell', ...
                'tooltip', ['Build one grand average for each cell of the study design ' ...
                    '(group, session), named and traceable to the cell it came from'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'ShowDesign.svg'))), ...
                struct('id', 'exportGrandAverages', 'label', 'Export Grand Averages...', ...
                'tooltip', 'Export every Grand Average to one R-compatible, long-format CSV', ...
                'icon', exportIcon)};
        end

        function items = clusterStatsItems(this, iconsDir)
        %CLUSTERSTATSITEMS  "Cluster Test..." launcher for cluster-based
        %   permutation testing (ClusterStats.m, wrapping FieldTrip's
        %   ft_timelockstatistics): tests a contrast across the whole
        %   scalp and epoch at once, correcting for multiple comparisons
        %   by exploiting spatiotemporal contiguity rather than a fixed
        %   per-channel/per-window correction -- the "where/when does this
        %   effect actually show up" complement to the Export/Report tab's
        %   pre-chosen-window statistics. Icon: a grid of points with one
        %   contiguous block circled and filled solid, the rest faint --
        %   the cluster-vs-noise idea the feature itself implements.
        %
        %   THE SOURCE TEST SITS IN THE SAME GROUP, because it answers the
        %   same question over a different space: scalp channels or
        %   cortical vertices, one contrast, one family-wise correction.
        %   Its icon repeats this one's grammar -- solid is the cluster,
        %   faint is everything else -- on a cortical outline rather than a
        %   grid, so the pair reads as two views of one method.
            items = {struct('id', 'clusterStats', 'label', 'Cluster Test...', ...
                'tooltip', ['Cluster-based permutation test (Maris & Oostenveld, 2007) across every ' ...
                    'channel and time point at once, correcting for multiple comparisons by exploiting ' ...
                    'spatiotemporal contiguity -- needs FieldTrip (downloaded on first use, with consent)'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'ClusterStats.svg'))), ...
                struct('id', 'sourceClusterStats', 'label', 'Source Cluster Test...', ...
                'tooltip', ['The same test over the cortical sheet: each subject is inverted (dSPM or ' ...
                    'sLORETA) onto a template source space, and the contrast is tested across every ' ...
                    'vertex and time point at once -- needs FieldTrip (downloaded on first use, with consent)'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'SourceClusterStats.svg')))};
        end

        function items = measurementsItems(this, iconsDir)
        %MEASUREMENTSITEMS  The two workspace-wide batch exporters on the
        %   Export/Report tab: "ERP & Report" (time-domain Measure results,
        %   see Alakazam.onExportMeasurements) and "Spectral & Report"
        %   (frequency-domain SpectralMeasure results, see
        %   Alakazam.onExportSpectral), each writing one R-compatible,
        %   long-format CSV plus a companion Quarto statistics report
        %   (generateQuartoReport, auto-detecting which kind from the
        %   entries it is handed) -- the same
        %   "batch export everything I've computed" idea grandAverageItems'
        %   own Export Grand Averages implements. Not part of the
        %   auto-discovered Tools tab: like Grand Average's own actions,
        %   these are workspace-wide, not run on one selected dataset.
        %   Distinct icons (a ruler-tick table vs a spectrum), both sharing
        %   ExportGrandAverages.svg's export arrow so the batch-export
        %   buttons read as a family.
            items = {struct('id', 'exportMeasurements', 'label', 'ERP & Report', ...
                'tooltip', ['Export every time-domain ERP Measure result (amplitude / latency / area) ' ...
                    'to one R-compatible, long-format CSV, plus a companion Quarto statistics report'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'ExportMeasurements.svg'))), ...
                struct('id', 'exportSpectral', 'label', 'Spectral & Report', ...
                'tooltip', ['Export every frequency-domain Spectral Measure result (power / SNR / ' ...
                    'phase-locking / coherence) to one R-compatible, long-format CSV, plus a ' ...
                    'companion Quarto statistics report'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'ExportSpectral.svg')))};
        end

        function items = dataQualityItems(this, iconsDir)
        %DATAQUALITYITEMS  "Data Quality Report" on the Export/Report tab
        %   (see Alakazam.onExportDataQuality): per-subject rejection
        %   rates, per-trial noise and SME, in the same Reports tree as the
        %   ERP/Spectral/Cluster reports. Its own group rather than a third
        %   Batch Export button: those two export measurements a user
        %   then analyses, whereas this one asks whether those measurements
        %   are trustworthy in the first place. Icon: a waveform over a
        %   bar-gauge, one bar red -- the "most of this is fine, some of it
        %   is not" judgement the report itself makes.
            items = {struct('id', 'dataQuality', 'label', 'Data Quality Report', ...
                'tooltip', ['Assess per-subject data quality (trials rejected per condition, ' ...
                    'per-trial noise, SME) and render a Quarto report on it'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'DataQuality.svg')))};
        end

        function items = analysisScriptItems(this, iconsDir)
        %ANALYSISSCRIPTITEMS  "Export as MATLAB code" on the Export/Report
        %   tab (see Alakazam.onExportAnalysisScript): the workspace's whole
        %   analysis, every subject's chain and the grand averages, written
        %   out as a runnable .m file. Grouped as "Reproducibility" rather
        %   than with the Batch Export buttons: those write out RESULTS for
        %   statistics, whereas this writes out the METHOD, for a methods
        %   section, a repository, or a batch re-run without the app.
        %   "Export as FieldTrip" beside it writes the same analysis in
        %   FieldTrip's own functions (Alakazam.onExportFieldTripScript).
            items = {struct('id', 'analysisScript', 'label', 'Export as Code', ...
                'tooltip', ['Write this workspace''s whole analysis out as a runnable ' ...
                    'MATLAB script, from each raw recording through to the grand averages'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'AnalysisScript.svg'))), ...
                struct('id', 'fieldtripScript', 'label', 'Export as FieldTrip', ...
                'tooltip', ['Write this workspace''s analysis out as a FieldTrip script, ' ...
                    'each step marked exact, read back or not translated'], ...
                'icon', this.encodeSvgFile(fullfile(iconsDir, 'FieldTripScript.svg')))};
        end

        function groups = transformationGroups(this, transRoots)
            transInfo = getTransInfos(transRoots);
            if isempty(transInfo)
                groups = {};
                return;
            end
            builtInRoot = char(string(transRoots(1)));
            uniqueSections = unique({transInfo.Section});

            groups = cell(1, numel(uniqueSections));
            for si = 1:numel(uniqueSections)
                tS = uniqueSections{si};
                sectionForms = transInfo(strcmp({transInfo.Section}, tS));
                names = unique({sectionForms.Name});

                items = cell(1, numel(names));
                for ti = 1:numel(names)
                    % The first of a name wins, and the built-in folder is
                    % scanned first: a plugin's button cannot take the place
                    % of one of Alakazam's own (Plugins refuses to install
                    % one that would, so this is only the second line).
                    iTransForm = sectionForms(strcmp({sectionForms.Name}, names{ti}));
                    iTransForm = iTransForm(1);
                    tooltip = iTransForm.Description;
                    if ~strcmp(iTransForm.Root, builtInRoot)
                        tooltip = sprintf('%s (plugin %s)', tooltip, iTransForm.Version);
                        tooltip = strrep(tooltip, ' )', ')');
                    end
                    items{ti} = struct( ...
                        'id', ['transform:' iTransForm.Entry], ...
                        'label', iTransForm.Name, ...
                        'tooltip', tooltip, ...
                        'icon', this.encodeIcon(fullfile(iTransForm.Root, iTransForm.Folder, iTransForm.Icon)));
                end
                groups{si} = struct('title', tS, 'items', {items});
            end
        end

        function uri = encodeIcon(~, pngPath)
        %ENCODEICON  A PNG file as a base64 data URI, keeping the ribbon's
        %   HTML page fully self-contained (no relative-asset resolution --
        %   the same reasoning src/webtree/assemble.mjs gives for inlining
        %   everything into one file).
            fid = fopen(pngPath, 'r');
            if fid < 0
                uri = '';
                return;
            end
            bytes = fread(fid, inf, '*uint8')';
            fclose(fid);
            uri = ['data:image/png;base64,' char(matlab.net.base64encode(bytes))];
        end

        function uri = encodeSvgIcon(~, svgMarkup)
        %ENCODESVGICON  Hand-drawn SVG markup as a base64 data URI -- used
        %   where no suitable PNG exists in MATLAB's bundled icon sets (see
        %   viewItems). An <img> inside this uihtml page renders an SVG data
        %   URI the same as any web page would; unrelated to
        %   matlab.ui.control.Button.Icon, which does not accept one.
            uri = ['data:image/svg+xml;base64,' char(matlab.net.base64encode(svgMarkup))];
        end

        function uri = encodeSvgFile(this, svgPath)
        %ENCODESVGFILE  An SVG file's markup as a base64 data URI -- the SVG
        %   counterpart of encodeIcon, reading src/Icons/<Name>.svg instead
        %   of embedding the markup as a literal string. Keeps the ribbon's
        %   icon set backed by one real, editable source file per icon
        %   rather than a copy duplicated inline here that could silently
        %   drift from it.
            fid = fopen(svgPath, 'r');
            if fid < 0
                uri = '';
                return;
            end
            markup = fread(fid, inf, '*char')';
            fclose(fid);
            uri = this.encodeSvgIcon(markup);
        end
    end

    methods (Static)
        function transInfo = ScanTransformations(transRoots)
        %SCANTRANSFORMATIONS  The manifests found under TRANSROOTS (one folder,
        %   or several in order of precedence), each with .Folder and .Root.
        %
        %   A TEST SEAM, and the reason it exists is worth stating. Deciding
        %   which folders are transformations is a pure function of a
        %   directory, but it used to be reachable only by constructing the
        %   whole ribbon, which needs a figure. So it was never tested, and
        %   when it broke it broke at startup: the exception was thrown
        %   before the main window existed, so the app did not open at all.
        %   Anything that runs that early should be testable without a UI.
            transInfo = getTransInfos(transRoots);
        end
    end
end

function info = getIndividualTransInfos(transformName, transRoot)
%GETINDIVIDUALTRANSINFOS  One transformation's <Name>.json manifest, decoded
%   and tagged with its own source folder name.
%   TRANSFORMNAME is the transformation's folder name under TRANSROOT (also
%   its manifest's file stem, <transformName>.json). Returns INFO, the
%   decoded manifest struct, with INFO.Folder set to TRANSFORMNAME (== the
%   transform id / EEG.Call), so the manifest's own display Name can differ
%   from the folder without breaking the icon lookup or the dispatch id, and
%   INFO.Root to TRANSROOT, so the icon is read from the right folder.
%
%   NORMALISED TO THE SIX FIELDS, plus Version, Folder and Root. A plugin's
%   manifest may carry fields the built-in ones do not (Version, Requires,
%   Recalculable), and struct arrays with different fields cannot be
%   concatenated: one plugin with an extra field would otherwise stop the
%   ribbon, and the app, from being built.
    transformName = char(transformName);

    manifestFile = dir(fullfile(transRoot, transformName, [transformName '.json']));
    % A folder without its manifest is skipped rather than fatal. The ribbon
    % is built during startup, so an unreadable folder here means no window
    % at all: losing one button is a far better failure than losing the app,
    % and the warning says which folder to look at.
    if isempty(manifestFile)
        warning('Alakazam:AlakazamRibbon', ...
            ['"%s" in %s has no %s.json manifest, so it is not offered in the ' ...
             'ribbon.'], transformName, transRoot, transformName);
        info = struct([]);
        return;
    end
    manifestFile = fullfile(manifestFile(1).folder, manifestFile(1).name);
    fid = fopen(manifestFile);
    raw = fread(fid, inf);
    fclose(fid);

    try
        decoded = jsondecode(char(raw'));
    catch err
        warning('Alakazam:AlakazamRibbon', ...
            '%s could not be read (%s), so "%s" is not offered in the ribbon.', ...
            manifestFile, err.message, transformName);
        info = struct([]);
        return;
    end
    info = struct();
    for field = {'Name', 'Description', 'Entry', 'Icon', 'Section', 'Category', 'Version'}
        info.(field{1}) = '';
        if isstruct(decoded) && isfield(decoded, field{1}) && ~isempty(decoded.(field{1}))
            value = decoded.(field{1});
            if isnumeric(value)
                value = num2str(value);   % "Version": 1.2, written without quotes
            end
            info.(field{1}) = char(string(value));
        end
    end
    info.Folder = transformName;
    info.Root = char(transRoot);
end

function transInfo = getTransInfos(transRoots)
%GETTRANSINFOS  Every transformation's manifest under TRANSROOTS, as a
%   struct array (one entry per subfolder; +package and @class folders are
%   not transformations and are skipped). With several roots, the first to
%   offer a folder name keeps it: the built-in root comes first, so a plugin
%   folder of the same name is passed over, with a warning.
    transInfo = {};
    seen = {};
    for root = cellstr(transRoots)
        [infos, seen] = getRootTransInfos(root{1}, seen);
        transInfo = [transInfo, infos]; %#ok<AGROW>
    end
    transInfo = [transInfo{:}];
end

function [transInfo, seen] = getRootTransInfos(transRoot, seen)
%GETROOTTRANSINFOS  The manifests under one root, as a cell row, passing over
%   folder names in SEEN and adding its own.
    transInfo = {};
    if ~isfolder(transRoot)
        return;
    end
    entries = dir(fullfile(transRoot, '.'));
    folderNames = {entries([entries.isdir]).name};
    % EXCLUDED BY SHAPE, NOT BY NAME. A folder beginning with + or @ is a
    % MATLAB package or class, never a transformation, so it can never carry
    % a manifest. This used to exclude '+TransTools' by name, which meant the
    % first new package added under Transformations was scanned as a
    % transformation, found no manifest, and took down app startup before the
    % window appeared. Naming the rule instead of the instance means the next
    % package cannot do it again.
    isReserved = startsWith(folderNames, '+') | startsWith(folderNames, '@');
    folderNames = folderNames(~isReserved & ~ismember(folderNames, {'.', '..'}));

    for folderName = folderNames
        if ismember(folderName{1}, seen)
            warning('Alakazam:AlakazamRibbon', ...
                ['"%s" in %s is not offered in the ribbon: a transformation of that ' ...
                 'name is already offered.'], folderName{1}, transRoot);
            continue;
        end
        info = getIndividualTransInfos(folderName{1}, transRoot);
        if isempty(info)
            continue;   % no manifest: warned about above, not offered
        end
        transInfo{end+1} = info; %#ok<AGROW>
        seen{end+1} = folderName{1}; %#ok<AGROW>
    end
end
