function onRenameNode(this)
%ONRENAMENODE  Context-menu callback: rename the selected node.
%   Prompts for a new label and persists it both to the tree (its
%   display name) and to the underlying cached dataset's id
%   (EEG.id, re-saved to its own file) -- not just the currently
%   active dataset, since a right-click need not target it. Root
%   nodes are not renamable here.
    node = this.Workspace.ActiveTree.SelectedNodes;
    if isempty(node) || node.IsRoot
        return; % nothing selected, or a root node
    end

    newName = askForText(this.MainFigure, 'New name:', 'Rename node', node.Name);
    if isempty(newName)
        return; % cancelled, or nothing typed
    end

    file = node.UserData;
    EEG = this.loadNodeEEG(file, 'rename this dataset');
    if isempty(EEG)
        return;
    end
    EEG.id = newName;
    saveEegCache(file, EEG);

    this.Workspace.ActiveTree.renameNode(node.Id, newName);

    % Its plot, if open, takes the new name too: the tab, the tile's title
    % when tiled, the window when undocked.
    EEG.File = file;
    retitlePlot(this.PlotsTabGroup, this.TileGrid, file, tabTitleFor(EEG));

    % Keep the in-memory active dataset in sync if it is this node.
    if isequal(this.Workspace.EEG.File, file)
        this.Workspace.EEG.id = newName;
    end
end
