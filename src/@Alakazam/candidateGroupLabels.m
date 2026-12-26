function groups = candidateGroupLabels(this, candidateFiles)
%CANDIDATEGROUPLABELS  Each candidate's own between-subjects group ('' if
%   none), same order as CANDIDATEFILES. A candidate is matched back to its
%   own tree node by file path (WorkSpaceTree exposes no direct "node for
%   this file" lookup, so this compares UserData against each candidate --
%   the same approach Alakazam.onClearOtherAnalyses already uses), then
%   walked up to its root via Tree.rootOf -- the SAME
%   mechanism collectEntriesWithField already uses to resolve a subject
%   for the ERP/Spectral export's own .group column, which is already
%   known to work correctly.
%
%   NOT BY TAKING CacheDirectory OFF THE FRONT OF THE PATH. The folder stored
%   in the workspace and the path dir() returns need not be spelled alike (a
%   trailing separator, the drive letter's case, an unresolved path), and a
%   subject missed that way counts as having no group.
    allNodes = this.Workspace.Tree.allNodes();
    groups = cell(1, numel(candidateFiles));
    for i = 1:numel(candidateFiles)
        match = allNodes(strcmp({allNodes.UserData}, candidateFiles{i}));
        if isempty(match)
            groups{i} = '';
            continue;
        end
        root = this.Workspace.Tree.rootOf(match(1).Id);
        if isempty(root)
            groups{i} = '';
            continue;
        end
        groups{i} = this.Workspace.groupFor(root.Name);
    end
end
