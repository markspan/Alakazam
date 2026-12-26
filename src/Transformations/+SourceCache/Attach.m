function estimates = Attach(existing, fresh)
%ATTACH  Add a source estimate to whatever a dataset carries.
%
%   ESTIMATES = SourceCache.Attach(EXISTING, FRESH) returns the array to
%   store on EEG.sourceEstimate: FRESH added to EXISTING as the last one, in
%   place of any entry that answers the same question. A step that has just
%   stored an estimate can therefore read it back as the last.
%
%   SAME QUESTION MEANS SAME KEY. Two estimates differing in method,
%   orientation, mesh, regularisation, noise model or channels are different
%   quantities and both are worth keeping; a consumer picks the one it needs
%   by key. Two with the SAME key are the same quantity recomputed, so the
%   newer one supersedes rather than accumulates, and its fingerprint is the
%   current one, which matters when the data changed underneath.
%
%   Used by the SourceEstimate transformation and by the report, which
%   attaches an estimate it had to compute so that the next report does not
%   compute it again.
%
%   See also SOURCEESTIMATE, SOURCECACHE.KEY, SOURCECACHE.LOOKUP.
    if isempty(existing)
        estimates = fresh;
        return;
    end

    same = arrayfun(@(e) isfield(e, 'key') && isequaln(e.key, fresh.key), existing);
    estimates = existing(~same);
    estimates(end + 1) = fresh;
end
