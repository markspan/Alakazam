function [projected, lag] = inPhaseProjection(z, forLag, shares)
%INPHASEPROJECTION  Each trial's coefficient, projected onto the lag that the
%   OTHER trials show.
%
%   [PROJECTED, LAG] = inPhaseProjection(Z, FORLAG, SHARES)
%     Z       1 x nTrials complex: a channel's coefficients, each already
%             turned by the reference's phase in its trial; NaN where missing.
%     FORLAG  1 x nTrials logical: the trials a lag may be read from.
%     SHARES  nTrials x nTrials: true where two trials hold some of the same
%             samples, the diagonal (a trial with itself) included.
%   PROJECTED(t) is the part of Z(t) in the direction of the mean of the
%   FORLAG trials that share no data with trial t, or NaN when there are none.
%   LAG is that direction read from all the FORLAG trials, for the record.
%
%   WHY THE OTHERS. A direction read from a set of trials points, in part, the
%   way their noise happens to point. Projected onto it, those same trials
%   read above zero with no response at all: by 1.25 times the standard error
%   of their mean, so by more the fewer they are. Noise in a trial knows
%   nothing of the direction the others show, so here its expected value is
%   zero, for any number of trials and wherever the lag is read.
%     The price is small and the same in every bin: a lag read with some
%   error turns a response a little off its own direction, so a response too
%   weak for its lag to be known reads low, never high.
%
%   See also SPECTRALMEASURE.
    z = double(z);
    used = forLag & isfinite(z);
    forSum = z;
    forSum(~used) = 0;
    shares = double(shares);
    others = sum(forSum) - forSum * shares;
    nOthers = nnz(used) - double(used) * shares;

    projected = real(z .* exp(-1i * angle(others)));
    projected(nOthers < 1) = NaN;
    lag = angle(mean(z(used)));
end
