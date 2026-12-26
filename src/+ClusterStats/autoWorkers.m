function n = autoWorkers(nodes, nPerm)
%AUTOWORKERS  How many workers a TFCE permutation run is worth: every core when
%   it is long enough to repay starting a pool, 1 otherwise.
%
%   N = ClusterStats.autoWorkers(NODES, NPERM) for NODES vertex-by-time points
%   and NPERM permutations. The estimate is calibrated against measured
%   per-permutation times (0.643 s at 20484 vertices by 41 latencies, scaling
%   as nodes^1.1: within about 20% from 0.8 to 78 minutes of real runs). The
%   two-minute threshold is generous on purpose: being wrong costs a pool
%   startup, while being too cautious costs more than half of a long run.
%
%   See also SOURCECLUSTERSTATS, CLUSTERSTATSDIALOG.
    n = 1;
    if ~(nodes > 0 && nPerm > 0) || isempty(ver('parallel')) || ~license('test', 'Distrib_Computing_Toolbox')
        return;
    end
    perPermutation = 0.643 * (double(nodes) / 839844) ^ 1.1;
    if double(nPerm) * perPermutation >= 120
        n = max(1, feature('numcores'));
    end
end
