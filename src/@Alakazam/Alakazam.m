classdef Alakazam < handle
%ALAKAZAM  Single-window application for modular EEG / physiology analysis.
%
%   Alakazam presents a "tree of datasets plus draggable transformations"
%   workflow (inspired by BrainVision Analyzer). A WorkSpace holds a data
%   browser tree of EEGLAB EEG structures; transformations in the toolbar
%   gallery are applied to the selected dataset to produce new child nodes,
%   and dragging a branch onto another dataset re-applies that chain.
%
%   Application roots (resolved once, in the constructor, from this file's
%   own location so nothing depends on the current working directory):
%     RootDir  - the authored source tree (this src/ folder). Holds the
%                Transformations, Icons, the default workspace and the
%                +uiextras helper package.
%     RepoRoot - the repository root (parent of src/). Holds the shared
%                data-file resources. EEGLAB is not bundled; it is expected on
%                the path (see EEGLabEnvironment).
%
%   Launch with the startAlakazam function at the repository root, or add
%   src/ to the MATLAB path and construct Alakazam directly.
%
%   Naming conventions used throughout:
%     * Classes    UpperCamelCase (Alakazam, WorkSpace, AlakazamPlotter)
%     * Methods    lowerCamelCase, verb first (onTransformation, evaluateDroppedBranch)
%     * Properties UpperCamelCase (RootDir, MainFigure, Workspace)
%     * Locals     descriptive lowerCamelCase
%   Double quotes are used for string literals, except where a char array is
%   required by a third-party API (transformation ids, EEG.Call, fed straight
%   to feval; element-wise char comparisons; path components).
%
%   Developed by
%   M.M. Span, University of Groningen, Department of Experimental Psychology.
%
%   See also ALAKAZAMPLOTTER, EEGLABENVIRONMENT, WORKSPACE, ALAKAZAMRIBBON.

    properties (Transient = true)
        RootDir         % char, absolute path to the authored source tree (src/)
        RepoRoot        % char, absolute path to the repository root (vendored code)
        MainFigure      % matlab.ui.Figure, the single app window
        MainGrid        % uigridlayout, the top-level shell layout (see setupMainWindow)
        ToolbarGrid     % uigridlayout cell reserved for the ribbon
        Ribbon          % AlakazamRibbon, the Home/Tools/Grand Average control strip
        HelpFigure      % matlab.ui.Figure, the in-app help viewer -- see onHelp. [] until first opened
        TourWindow      % AlakazamTour, the guided tour's window (see startTour); [] when none is open
        AboutFigure     % matlab.ui.Figure, the About box -- see onAbout. [] until first opened
        RibbonBaseHeight   = 134  % fixed ribbon row height (px); see setupMainWindow. Never grows: an
                                  % overflowing group now opens as a floating popup instead (see
                                  % AlakazamRibbon's PopupComponent), so this stays constant. 120 was a
                                  % few pixels too short for one full tabstrip + icon row + group title
                                  % (tabstrip ~33px + group padding ~6px + one 60-62px icon row +
                                  % ~18-20px title bar), giving .alz-content's own overflow-y:auto a
                                  % vertical scrollbar on every tab -- bumped with a little headroom to
                                  % spare rather than a bare minimum, another pixel of font-metric drift
                                  % between platforms should not reopen the same issue.
        TreeGrid        % uigridlayout cell reserved for the workspace tree area (split top/bottom)
        DataTreePanel           % uipanel hosting WorkSpace.Tree (data & analyses), top third of TreeGrid
        GrandAveragesTreePanel  % uipanel hosting WorkSpace.GrandAveragesTree, middle third of TreeGrid
        ReportsTreePanel        % uipanel hosting WorkSpace.ReportsTree, bottom third of TreeGrid
        PlotsTabGroup   % uitabgroup, one uitab per open dataset
        TileGrid        % uigridlayout, sibling of PlotsTabGroup in the same cell -- see setPlotsViewMode/retile
        BusyLayer       % BusyOverlay over the whole MainGrid, hidden until beginBusy shows it
        PlotsViewMode = "tabs" % "tabs", "grid" or "stack"; see setPlotsViewMode
        TileOrder = string.empty % tab Tags, display order within TileGrid; see retile
        PickedTileTag = "" % Tag of the tile picked for a click-to-swap reorder, or "" if none
        LastClickedTag = "" % Tag of the tile last clicked/interacted with in Grid/Stack mode; see registerTileClick/activeTileTag
        Workspace       % WorkSpace, the data-browser tree and session state
        Plotter         % AlakazamPlotter, renders datasets into tabs
        % Which channel and bin the user last looked at, carried to
        % each newly opened plot tab so stepping through the tree keeps
        % showing the same electrode. Session-only, never saved: see
        % ViewFocus for why it remembers labels and not indices.
        ViewFocus       % ViewFocus, the current channel/bin memory
        Debug = true    % logical, when true expose the instance in the base workspace.
    end

    methods (Access = private)
        % Implementations live in @Alakazam/<name>.m; declared here
        % only so their private access is preserved.
        setupDirectories(this)
        setupMainWindow(this)
        [resultEEG, newNode] = persistResultNode(this, resultEEG, sourceFile, ~, transformId, parentTreeNode)
        [nodes, files] = collectBranchTree(~, sourceFile)
        p = templateParams(~, p)
        [newNode, resultEEG] = applyStepToTarget(this, transformId, params, targetNode, targetEEG)
        steps = readTemplate(~, file)
        tf = isOverlayableAverage(~, targetEEG, sourceEEG)
        overlayAverage(this, targetEEG, sourceEEG)
        onOverlay(this)
        path = treePathOf(this, file)
        [files, labels, kinds, included, branches] = findGrandAverageCandidates(this)
        [keep, cancelled] = chooseAnalysisBranches(this, files, what, ask)
        ok = ensureTransformation(this, transformId, ask)
        deleteBranchFiles(this, file)
        bins = candidateBinLabels(this, candidateFiles)
        epochMs = candidateEpochMs(this, candidateFiles)
        groups = candidateGroupLabels(this, candidateFiles)
        persons = candidatePersonLabels(this, candidateFiles)
        entries = collectMeasurementEntries(this)
        entries = collectSpectralEntries(this)
        entries = collectEntriesWithField(this, fieldName)
        [entries, leftOut] = collectDataQualityEntries(this, files)
        files = subjectAverageFiles(this)
        restoreDir = enterRepoRoot(this)
        loadAndPlotNode(this, eventData, sourceTree, action)
        deselectOtherTrees(this, keepTree)
        dispatchToActiveView(this, eventData, viewNames, methodName, tab)
        saveGrandAverage(this, spec, existingNode)
        retile(this)
        wrapper = tileWrapperFor(this, tab)
        untile(this)
        onTileHandleClicked(this, tag)
        highlightTile(this, tag, picked)
    end

    methods
        % Public methods; implementations live in @Alakazam/<name>.m.
        % The constructor and destructor stay inline below.
        openSettings(this)
        onSettingsChanged(this)
        onTransformation(this, entry)
        restoreFocus(this)
        showTransformationError(this, transformId, ME, varargin)
        discardResultNode(this, node, parentNode, inputEEG)
        nCreated = evaluateDroppedBranch(this, sourceFile, targetNode, targetEEG)
        onListEvents(this)
        onRenameNode(this)
        onDeleteNode(this)
        closeTab(this, tag)
        closeOtherTabs(this, tag)
        undockTab(this, tag)
        dockTab(this, tag)
        onDefineGrandAverage(this)
        hint = unrootedAveragesHint(this)
        onClusterStats(this)
        onSourceClusterStats(this)
        onClearOtherAnalyses(this)
        onExportGrandAverages(this)
        onExportErpset(this)
        onExportSet(this)
        onExportMeasurements(this)
        onExportSpectral(this)
        onExportDataQuality(this)
        onExportAnalysisScript(this)
        onExportFieldTripScript(this)
        [subjects, grandAverages] = collectFieldTripSubjects(this, report)
        onShowDesign(this)
        onGrandAveragePerCell(this)
        recordings = collectDesignRecordings(this)
        onRecalculateNode(this)
        onRejectionBreakdown(this)
        recalculateTransformNode(this, node, ownEEG)
        recalculateAffectedGrandAverages(this, touchedFiles)
        plan = planDescendantRecalc(this, parentFile, parentEEG)
        onNodeDropped(this, eventData, sourceTree)
        reason = moveDroppedBranch(this, source, target, tree)
        onTreeRenderError(this, eventData, sourceTree)
        onSelectionChanged(this, eventData, sourceTree)
        onNodeDoubleClicked(this, eventData, sourceTree)
        EEG = loadNodeEEG(this, file, action)
        onContextMenuAction(this, eventData, sourceTree)
        onApplyToAllRawFiles(this)
        onSaveTemplate(this)
        onApplyTemplate(this, templateFile)
        onRibbonAction(this, id)
        onRibbonWidthMeasured(this, width)
        onHelp(this)
        onTour(this)
        startTour(this, tour)
        offerManualInstead(this)
        [ok, message] = buildHelpPage(this)
        onAbout(this)
        onUpdate(this)
        onInstallPlugin(this, source, repo, host)
        onManagePlugins(this, select)
        refreshRibbon(this)
        setPlotsViewMode(this, mode)
        refreshPlotsView(this)
        onCloseRequest(this)
        registerTileClick(this, tag)
        onPlotTabSelected(this, eventData)
        syncActiveDataset(this, file)
        tag = activeTileTag(this)
        dispatchWheel(this, eventData, tab)
        dispatchKey(this, eventData, tab)
        beginTreeResize(this)
        dragTreeResize(this)
        endTreeResize(this)
        beginTreesSplitResize(this)
        dragTreesSplitResize(this)
        endTreesSplitResize(this)
        beginReportsSplitResize(this)
        dragReportsSplitResize(this)
        endReportsSplitResize(this)
        newNode = persistReportNode(this, reportName, htmlFile, qmdFile)

        function this = Alakazam(varargin)
        %ALAKAZAM  Construct and open the application.
        %   ALAKAZAM() opens with the repository's default workspace
        %   (DefaultWorkSpace.wksp). ALAKAZAM(workspaceFile) opens with a
        %   specific workspace instead -- see startAlakazam and
        %   WorkSpace's own constructor for what WORKSPACEFILE may be (a
        %   bare name resolved next to DefaultWorkSpace.wksp, or any
        %   relative/absolute path to a .wksp file).
        %
        %   Resolves the application roots, makes sure EEGLAB and its plugins
        %   are available, sets up the paths, builds the single main window
        %   (toolbar strip + reserved tree cell + plots tabgroup), creates
        %   the plotter and the workspace (which builds the tree into the
        %   reserved TreeGrid cell and loads the data), and only then shows
        %   the window -- built hidden, revealed once populated.
            this.RootDir  = fileparts(fileparts(mfilename('fullpath')));  % up from @Alakazam to src
            this.RepoRoot = fileparts(this.RootDir);

            % Close any figures left over from a previous session in this
            % same MATLAB session (a leftover from the old Java-Swing
            % ToolGroup shell's docking mechanism, see migration.md, which
            % could leave stray windows behind on a crash) -- done here,
            % not inside setupDirectories (which is otherwise purely about
            % putting the source tree on the path), so this genuinely
            % figure-wide side effect is visible at the one call site that
            % matters, rather than hidden inside a method whose name gives
            % no hint of it.
            close all;
            EEGLabEnvironment.ensure();
            this.setupDirectories();
            this.setupMainWindow();
            this.Plotter = AlakazamPlotter(this);
            this.ViewFocus = ViewFocus();

            % Create the workspace (its constructor builds the tree into
            % TreeGrid; .open() below is the separate step that actually
            % loads the data).
            if isempty(varargin)
                this.Workspace = WorkSpace(this);
            else
                this.Workspace = WorkSpace(this, varargin{1});
            end

            % Shown here, not after .open(): the tree is already attached
            % to TreeGrid (setupMainWindow's own "build hidden, reveal once
            % populated" requirement, satisfied by the constructor above),
            % so nothing further needs to stay hidden -- and showing the
            % window now is what lets beginBusy (called by every loader
            % .open() runs, e.g. loadSETFile) put up a real "Loading
            % <file>..." progress dialog for each raw file during startup,
            % instead of silently falling back to a watch cursor on a
            % figure nobody can see yet.
            this.MainFigure.Visible = "on";
            if this.Workspace.IsFirstRun
                % A fresh clone/install: no .wksp file to read, so WorkSpace
                % fell back to meaningless RepoRoot-relative folders nobody's
                % own data lives in (see WorkSpace's own constructor). Guide
                % the user straight to "Edit WorkSpace" in welcome mode
                % rather than silently opening an empty tree -- its own OK
                % handler calls .open() for us once real directories are
                % set; Cancel just leaves the tree empty, same as before
                % this guided prompt existed.
                this.Workspace.edit(true);
            else
                % Folders the workspace names that are not here are asked
                % about rather than created (WorkSpace.openOrAsk).
                this.Workspace.openOrAsk();
            end

            % Optional debug aid: expose this instance in the base workspace as
            % "AlakazamInst" (otherwise it is only reachable via "ans", which is
            % easily overwritten). Off by default.
            if this.Debug
                assignin("base", "AlakazamInst", this);
            end
        end

        function delete(this)
        %DELETE  Destructor: close the app window.
        %   Deleting MainFigure cascades to every child (toolbar, tree,
        %   plots tabgroup and all its tabs) automatically -- no explicit
        %   per-tab cleanup loop needed.
        %
        %   AN UNDOCKED PLOT IS THE ONE EXCEPTION, because its window is
        %   not a child of MainFigure at all (see undockTab). Left alone it
        %   would outlive the app, showing a plot of data whose workspace
        %   has gone, with a Dock button leading back to a deleted tab.
            if ~isempty(this.PlotsTabGroup) && isvalid(this.PlotsTabGroup)
                tabs = this.PlotsTabGroup.Children;
                for k = 1:numel(tabs)
                    undocked = undockedFigureOf(tabs(k));
                    if ~isempty(undocked)
                        delete(undocked);
                    end
                end
            end
            if ~isempty(this.MainFigure) && isvalid(this.MainFigure)
                delete(this.MainFigure);
            end
        end
    end
end
