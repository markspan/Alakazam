function text = cannotReach(resolution, alpha)
%CANNOTREACH  A sentence for a design that has too few subjects for any result
%   to be significant at ALPHA, or '' when it has enough. RESOLUTION is
%   ClusterStats.permutationResolution's.
    text = '';
    if resolution.smallestP <= alpha
        return;
    end
    short = @(x) regexprep(sprintf('%.4g', x), '^0\.', '.');
    text = sprintf(['With this few subjects a result cannot be significant at %s, however large the ' ...
        'effect: there are only %d ways to relabel them, so the smallest p this test can give is %s.'], ...
        short(alpha), resolution.nDistinct, short(resolution.smallestP));
end
