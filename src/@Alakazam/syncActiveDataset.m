function syncActiveDataset(this, file)
%SYNCACTIVEDATASET  Keep Workspace.EEG, Workspace.ActiveTree and
%   the tree's own visual selection in step with FILE (a tab's
%   own Tag, which is that dataset's EEG.File) whenever the
%   user's attention visibly moves to a different open dataset.
%
%   A ribbon step runs on Workspace.EEG, which clicking a TREE node sets
%   (onSelectionChanged/onNodeDoubleClicked). Clicking a tab's header, or
%   another tile's own content in Grid/Stack mode, has to set it as well:
%   otherwise a step would run on whatever was last selected in the tree,
%   and not on the dataset being viewed.
%
%   loadNodeEEG says so when the file is missing or unreadable;
%   the active dataset then stays the one selected in the tree.
    file = string(file);
    currentFile = "";
    if isstruct(this.Workspace.EEG) && isfield(this.Workspace.EEG, 'File')
        currentFile = string(this.Workspace.EEG.File);
    end
    if strcmp(file, "") || strcmp(file, currentFile)
        return;
    end
    EEG = this.loadNodeEEG(char(file), 'switch to this dataset');
    if isempty(EEG)
        return;
    end
    for tree = [this.Workspace.Tree, this.Workspace.GrandAveragesTree, this.Workspace.ReportsTree]
        nodes = tree.allNodes();
        if isempty(nodes)
            continue;
        end
        hit = nodes(strcmp({nodes.UserData}, char(file)));
        if ~isempty(hit)
            tree.SelectedNodes = hit(1);
            this.Workspace.ActiveTree = tree;
            this.deselectOtherTrees(tree);
            break;
        end
    end
    this.Workspace.EEG = EEG;
end
