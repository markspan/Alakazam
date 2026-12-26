function [lo, hi] = WindowOrEpoch(EEG, startMs, stopMs, errorId)
%WINDOWOREPOCH  The first and last sample of the window [STARTMS, STOPMS], or of
%   the whole epoch when the window is not set (STOPMS not after STARTMS) or
%   EEG has no times.
%
%   A window that is set follows FieldTrip's rule for a latency range: the
%   nearest sample at each end, and one wholly outside the epoch is refused.
%
%   See also TRANSTOOLS.WINDOWSAMPLES.
    lo = 1;
    hi = size(EEG.data, 2);
    if stopMs > startMs && isfield(EEG, 'times') && ~isempty(EEG.times)
        [lo, hi] = TransTools.WindowSamples(EEG.times, startMs, stopMs, errorId, 'window');
    end
end
