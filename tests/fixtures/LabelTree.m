classdef LabelTree < handle
%LABELTREE  A tree of labelled nodes with the two lookups of WorkSpaceTree
%   that finding a node by its path uses, allNodes and pathOf, and the
%   SelectedNodes that a tour step sets.
%
%   Ids are numbered as WorkSpaceTree numbers them (n1, n2, ...) and
%   allNodes lists them as it does, in text order, n10 before n2: the order
%   AlakazamTour.findNode must not mistake for the order they were made in.
%
%   See also WORKSPACETREE, ALAKAZAMTOUR, FAKETREE.

    properties
        SelectedNodes = []   % the selection, which the tour sets as a click on the tree does
    end

    properties (Access = private)
        Labels = {}      % one per node, by number
        Parents = {}     % the parent's id, or '' for a root
    end

    methods
        function id = add(this, label, parentId)
        %ADD  A node LABEL below PARENTID ('' for a recording); its id.
            if nargin < 3
                parentId = '';
            end
            this.Labels{end + 1} = char(label);
            this.Parents{end + 1} = char(parentId);
            id = sprintf('n%d', numel(this.Labels));
        end

        function id = addPath(this, labels)
        %ADDPATH  A recording and the chain LABELS{2:end} below it, as new
        %   nodes; the id of the last.
            id = '';
            for k = 1:numel(labels)
                id = this.add(labels{k}, id);
            end
        end

        function nodes = allNodes(this)
            ids = sort(arrayfun(@(k) sprintf('n%d', k), 1:numel(this.Labels), ...
                'UniformOutput', false));
            nodes = struct('Id', {}, 'Name', {}, 'UserData', {}, 'IsRoot', {});
            for k = 1:numel(ids)
                n = LabelTree.number(ids{k});
                nodes(k) = struct('Id', ids{k}, 'Name', this.Labels{n}, 'UserData', '', ...
                    'IsRoot', isempty(this.Parents{n}));
            end
        end

        function path = pathOf(this, id)
            path = {};
            while ~isempty(id)
                n = LabelTree.number(id);
                path = [this.Labels(n), path]; %#ok<AGROW>
                id = this.Parents{n};
            end
        end
    end

    methods (Static, Access = private)
        function n = number(id)
            n = str2double(id(2:end));
        end
    end
end
