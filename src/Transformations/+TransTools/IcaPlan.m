function plan = IcaPlan(data, fresh)
%ICAPLAN  How the channels of DATA are to be decomposed by ICA.
%
%   PLAN = TransTools.IcaPlan(DATA) returns a struct for TransTools.RunIca:
%     .icatype    'fastica' when it is installed, as it normally is
%                 (EEGLabEnvironment installs it at startup), else 'runica'
%     .nChannels  the number of channels in DATA (channels x samples x trials)
%     .rank       the number of dimensions they span, which is the number of
%                 components sought
%     .seed       where the random numbers start
%
%   THE SEED IS FIXED, so the same data give the same components in every run,
%   in a recalculation and in an exported script alike. ICA starts from random
%   weights, and with the generator left where it happened to be, two runs of
%   one analysis removed slightly different components.
%
%   PLAN = TransTools.IcaPlan(DATA, true) draws a seed instead, to see how far
%   the components depend on where the search starts. It is recorded like any
%   other, so that run can be repeated too.
%
%   See also TRANSTOOLS.RUNICA, AUTOEYEICA, REMOVECOMPONENTS.
    if nargin < 2
        fresh = false;
    end
    plan = struct('icatype', 'runica', 'nChannels', size(data, 1), 'rank', dataRank(data), 'seed', 1);
    if ~isempty(which('fastica'))
        plan.icatype = 'fastica';
    end
    if fresh
        clockStream = RandStream('twister', 'Seed', 'shuffle');
        plan.seed = randi(clockStream, [2, 2^31 - 1]);
    end
end

function r = dataRank(data)
%DATARANK  The number of dimensions the channels span: the eigenvalues of
%   their covariance above 1e-5 of the largest. A referenced-away dimension
%   is not exactly zero in recorded data: on average-referenced recordings
%   (22 channels, OpenViBE) it was 2e-7 to 5e-7 of the largest after a 1-Hz
%   high-pass, which removes the slow drift that dominates the largest, while
%   the smallest real dimension was 3e-4 to 1e-3. 1e-5 lies between the two,
%   a factor of 20 or more from each. At most 200,000 samples, evenly spread,
%   are used.
    x = double(reshape(data, size(data, 1), []));
    x = x(:, all(isfinite(x), 1));
    step = max(1, floor(size(x, 2) / 200000));
    x = x(:, 1:step:end);
    x = x - mean(x, 2);
    ev = eig((x * x') / max(1, size(x, 2) - 1));
    r = sum(ev > max(ev) * 1e-5);
end
