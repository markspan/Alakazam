function deselectOtherTrees(this, keepTree)
%DESELECTOTHERTREES  Clear the visual selection on every WorkSpaceTree
%   except KEEPTREE, so only one of Data & Analyses / Grand Averages /
%   Reports ever shows a highlighted node at a time.
%
%   A step run from the ribbon acts on the dataset picked last and on no
%   other, so no other may look selected. See loadAndPlotNode and
%   syncActiveDataset, the two places a tree's selection changes from
%   MATLAB's side.
%
%   Setting SelectedNodes = [] here is a pure MATLAB -> JS push:
%   WorkSpaceTree's set.SelectedNodes only ever calls push(), it never
%   invokes SelectionChangedFcn (that only fires from the JS-side
%   'nodeClicked' bridge event, in WorkSpaceTree.onEvent) -- so clearing
%   the sibling trees here cannot recurse back into onSelectionChanged or
%   flip Workspace.ActiveTree a second time.
    for tree = [this.Workspace.Tree, this.Workspace.GrandAveragesTree, this.Workspace.ReportsTree]
        if tree ~= keepTree
            tree.SelectedNodes = [];
        end
    end
end
