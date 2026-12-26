function key = SnapshotKey(resolvedLabels, sourceSpace, method)
%SNAPSHOTKEY  The estimate a report snapshot needs.
%
%   KEY = SourceCache.SnapshotKey(RESOLVEDLABELS, SOURCESPACE, METHOD)
%   describes exactly what TransTools.RenderSourceEstimateSnapshot would
%   compute, so a caller holding a stored estimate can ask whether it is the
%   same thing.
%
%   IT LIVES HERE, NEXT TO THE RENDERER, ON PURPOSE. The key restates the
%   renderer's own choices (magnitude orientation, the default regularisation,
%   white noise), which are not the report's to know. If the renderer ever
%   asked InverseSolution for something else, a key built in the report would
%   keep matching estimates that are no longer what the renderer produces, or,
%   more likely, match nothing at all and quietly stop reusing, with no error
%   and no wrong answer to notice.
%
%   See also TRANSTOOLS.RENDERSOURCEESTIMATESNAPSHOT, SOURCECACHE.KEY,
%   SOURCECACHE.LOOKUP.
    key = SourceCache.Key(resolvedLabels, struct( ...
        'SourceSpace', sourceSpace, ...
        'Method',      method, ...
        'Orientation', 'magnitude', ...
        'RegParam',    0.05, ...
        'NoiseModel',  'identity'));
end
