function r = permutationResolution(numrandomization, contrast, nSubjects, tail)
%PERMUTATIONRESOLUTION  What a permutation test of this design can resolve.
%
%   R = ClusterStats.permutationResolution(NUMRANDOMIZATION, CONTRAST,
%   NSUBJECTS, TAIL), with the number of permutations or 'all', the contrast
%   (.mode, and .groupOf between two groups), and the tail (0 for two-tailed),
%   returns
%     .nDistinct      how many different relabellings the design has: 2^N when
%                     each subject's own two conditions are swapped, and the
%                     number of ways to split the people over two groups
%                     otherwise
%     .nRun           how many the test runs
%     .exhaustive     whether that is all of them
%     .observedShare  the share of the null distribution that is the observed
%                     labelling itself, which FieldTrip leaves out of a p
%                     (see ClusterStats.includeObserved)
%     .smallestP      the smallest p the test can print, both tails counted
%                     when it is two-tailed
%     .text           that p and what sets it, in words
%
%   A p IS A SHARE OF THE RELABELLINGS, the observed one among them, so it is
%   never below 1 / nDistinct, and never below 1 / (nRun + 1) when they are
%   drawn at random. A two-tailed p is doubled. With five subjects, within
%   subjects, that is 2 / 32 = .0625: nothing can be significant at .05.
%
%   See also CLUSTERSTATS.INCLUDEOBSERVED, CLUSTERSTATS.RESOLVENUMRANDOMIZATION.
    if strcmp(contrast.mode, 'independent')
        groups = cellstr(string(contrast.groupOf));
        inFirst = nnz(strcmp(groups, groups{1}));
        nDistinct = exp(gammaln(nSubjects + 1) - gammaln(inFirst + 1) - gammaln(nSubjects - inFirst + 1));
        nDistinct = round(nDistinct);
        design = sprintf('%d people in two groups can be split', nSubjects);
    else
        nDistinct = 2 ^ nSubjects;
        design = sprintf('%d subjects can be relabelled', nSubjects);
    end

    r = struct('nDistinct', nDistinct, 'nRun', nDistinct, ...
        'exhaustive', ischar(numrandomization) || isstring(numrandomization), ...
        'observedShare', 1 / nDistinct, 'smallestP', NaN, 'text', '');
    onePerTail = 1 / nDistinct;
    if ~r.exhaustive
        r.nRun = double(numrandomization);
        % Random draws repeat the observed labelling now and then. That is
        % worth counting once the draws outnumber the relabellings; before
        % that it is less than one draw.
        r.observedShare = 0;
        if nDistinct < r.nRun
            r.observedShare = r.nRun / (r.nRun + 1) / nDistinct;
        end
        onePerTail = 1 / (r.nRun + 1) + r.observedShare;
    end
    tails = 1 + (tail == 0);
    r.smallestP = min(1, tails * onePerTail);

    twice = '';
    if tail == 0
        twice = ', twice over for the two tails';
    end
    p = regexprep(sprintf('%.4g', r.smallestP), '^0\.', '.');
    if r.exhaustive || nDistinct < r.nRun
        r.text = sprintf('%s (%s in %d ways, and the observed one is among them%s)', p, design, nDistinct, twice);
    else
        r.text = sprintf('%s (1 in %d: the %d permutations and the observed labelling%s)', ...
            p, r.nRun + 1, r.nRun, twice);
    end
end
