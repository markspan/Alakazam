function v = intersectLabels(all, want)
%INTERSECTLABELS  The entries of ALL that also appear in WANT, in ALL's own
%   order (a stored channel-label seed, filtered down to labels the
%   current dataset actually has). Always {} (never a 1x0/0x1 shape) when
%   nothing matches.
    v = all(ismember(all, want));
    if isempty(v); v = {}; end
end
