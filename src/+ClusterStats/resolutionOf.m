function r = resolutionOf(summary)
%RESOLUTIONOF  A cluster test's resolution (ClusterStats.permutationResolution)
%   for the reports and result dialogs: the SUMMARY's own, or worked out from
%   its options and design when it was made without one.
    if isfield(summary, 'resolution') && ~isempty(summary.resolution)
        r = summary.resolution;
        return;
    end
    r = ClusterStats.permutationResolution(summary.opts.numrandomization, summary.contrast, ...
        summary.nSubjects, TransTools.FieldOr(summary.opts, 'tail', 0));
end
