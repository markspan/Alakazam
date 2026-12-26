function stat = includeObserved(stat, cfg, resolution)
%INCLUDEOBSERVED  Count the observed labelling among the relabellings.
%
%   STAT = ClusterStats.includeObserved(STAT, CFG, RESOLUTION) takes the result
%   of ft_timelockstatistics with cfg.method = 'montecarlo', and raises every
%   p by the share of the null distribution that is the observed labelling
%   itself (ClusterStats.permutationResolution's .observedShare), doubled
%   when CFG doubled the p for two tails. The mask follows.
%
%   WHY. A permutation p is the share of the relabellings that reach the
%   observed value, and the observed labelling, which reaches it by
%   definition, is one of them. FieldTrip counts the relabellings that EXCEED
%   the observed value. For random draws it then adds one for the observed
%   labelling. For an exhaustive run (numrandomization = 'all') it does not,
%   so an effect no other relabelling exceeds gets p = 0, and with five
%   subjects, where the smallest possible p is .0625, that is called
%   significant. ClusterStats.resolveNumRandomization turns 1000 permutations
%   into 'all' for ten subjects or fewer. Random draws miss it in a smaller
%   way when they outnumber the distinct relabellings, as with two groups of
%   three: the repeats of the observed one do not exceed it either.
%
%   See also CLUSTERSTATS.PERMUTATIONRESOLUTION, CLUSTERSTATS.RUNMONTECARLO.
    share = resolution.observedShare;
    correcttail = TransTools.FieldOr(cfg, 'correcttail', 'no');
    alpha = cfg.alpha;
    if cfg.tail == 0 && strcmp(correcttail, 'prob')
        share = 2 * share;
    elseif cfg.tail == 0 && strcmp(correcttail, 'alpha')
        alpha = alpha / 2;
    end
    if share == 0
        return;
    end
    stat.prob = min(stat.prob + share, 1);
    stat.mask = stat.prob <= alpha;
    for field = {'posclusters', 'negclusters'}
        if ~isfield(stat, field{1})
            continue;
        end
        for k = 1:numel(stat.(field{1}))
            stat.(field{1})(k).prob = min(stat.(field{1})(k).prob + share, 1);
        end
    end
end
