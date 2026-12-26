function r = fitPeakFrequency(data, srate, range, opts)
%FITPEAKFREQUENCY  The frequency of a spectral peak, such as the individual
%   alpha frequency, in the manner of specparam (FOOOF; Donoghue et al., 2020).
%
%   R = fitPeakFrequency(DATA, SRATE, RANGE) takes DATA, channels x samples x
%   epochs (a rejected epoch is NaN and is left out), and returns, for the
%   strongest peak whose centre lies in RANGE ([lo hi] Hz):
%     r.hz        its centre frequency (NaN when no peak passes)
%     r.height    its height above the aperiodic fit, as a power ratio (1 = none)
%     r.fwhm      its full width at half maximum, Hz
%     r.cog       the centre of gravity of the flattened spectrum in RANGE
%     r.exponent  the aperiodic exponent (the 1/f slope)
%     r.r2        how much of the log spectrum the model explains
%     r.f, r.logPower, r.aperiodic   the spectrum and the fit, for a picture
%
%   R = fitPeakFrequency(..., OPTS) with any of
%     .fit            [lo hi] Hz the model is fitted over (default [2 40], kept
%                     inside what the epochs and the sample rate can resolve)
%     .minHeight      a peak must be at least this power ratio (default 1.5)
%     .peakThreshold  ... and stand this many SD of the flattened spectrum
%                     above it (default 2, specparam's default)
%     .segment        the Welch segment length, s (default 2, or the epoch)
%
%   THE METHOD, step by step:
%   1. The spectrum: Welch within each epoch (Hann segments of OPTS.segment s,
%      or the whole epoch when it is shorter, 50% overlap, each detrended),
%      averaged over segments, epochs and channels, so short and long epochs
%      give the same kind of estimate. Segments are zero-padded to a 0.1-Hz
%      grid, which interpolates the spectrum; it adds no resolution.
%   2. The aperiodic component: log10 power against log10 frequency as a
%      straight line (specparam's 'fixed' mode) over OPTS.fit, fitted once,
%      then again to the points at or below the first fit, so the peaks do
%      not lift it.
%   3. The peaks: the flattened spectrum's highest point, if it stands
%      OPTS.peakThreshold SD above the flattened spectrum and OPTS.minHeight
%      above the background, is a Gaussian (centre, height, and a width from
%      the steeper of its two half-height sides, since the other may run on
%      into a neighbouring peak), which is subtracted before the next is
%      sought; up to six.
%   4. The aperiodic line is fitted again to the spectrum without the peaks,
%      and the Gaussians are then fitted together to what is left (Nelder-Mead),
%      each centre bounded to 1.5 of its first width from where it was found,
%      as specparam bounds it, which moves a centre off the grid and separates
%      neighbouring peaks without letting one drift into another's place.
%   The peak reported is the highest one centred in RANGE after step 4.
%
%   WHY NOT THE HIGHEST POINT. A maximum of the raw spectrum in 7 to 13 Hz is
%   biased by the 1/f slope towards the low edge, is pulled to wherever the
%   noise of one periodogram happens to be highest, and in short task epochs,
%   where alpha is weak, lands on whatever bump there is. Fitting the
%   background over a broad range first, and asking a peak to stand out from
%   the residual noise, is the method the field converged on (specparam;
%   Donoghue et al., 2020; Corcoran et al., 2018 for the centre of gravity).
%   On the resting EEG of 8 participants it found every alpha peak within
%   about half a hertz of a reference read at 0.5-Hz resolution, where the
%   highest point of a raw spectrum in 5-s task windows was off by more than
%   3 Hz in two of them.
%
%   See also SPECTRALMEASURE, SPECTRALFREQSPECS.
    if nargin < 4, opts = struct(); end
    [~, nsamp, ~] = size(data);
    segment = min(getOr(opts, 'segment', 2), nsamp / srate);
    fitRange = getOr(opts, 'fit', [2 40]);
    fitRange = [max(fitRange(1), 2 / segment), min(fitRange(2), 0.45 * srate)];
    minHeight = log10(getOr(opts, 'minHeight', 1.5));
    threshold = getOr(opts, 'peakThreshold', 2);
    widthSd = [0.5 12] / 2;          % specparam's default peak_width_limits, which are 2 SD, Hz

    if ~(range(1) >= fitRange(1) && range(2) <= fitRange(2))
        error('Alakazam:SpectralMeasure', ['A peak in %g-%g Hz cannot be found in these epochs: ' ...
            'the background is fitted over %.3g-%.3g Hz (what %.3g-s epochs at %g Hz allow), ' ...
            'which has to contain the range.'], range(1), range(2), fitRange(1), fitRange(2), ...
            nsamp / srate, srate);
    end
    [f, P] = welchSpectrum(data, srate, segment);
    keep = f >= fitRange(1) & f <= fitRange(2);
    f = f(keep); P = P(keep);
    r = struct('hz', NaN, 'height', 1, 'fwhm', NaN, 'cog', mean(range), 'exponent', NaN, 'r2', NaN, ...
        'f', f, 'logPower', nan(size(f)), 'aperiodic', nan(size(f)), 'peaks', zeros(0, 3));
    if ~all(P > 0)
        return;   % a flat (zeroed) channel has no spectrum to fit, and no peak
    end
    y = log10(P); x = log10(f);
    r.logPower = y;

    % 2. aperiodic, robust
    ap = polyfit(x, y, 1);
    flat = y - polyval(ap, x);
    below = flat <= 0;
    if nnz(below) >= 3
        ap = polyfit(x(below), y(below), 1);
    end
    flat = y - polyval(ap, x);

    % 3. peaks, one at a time
    peaks = zeros(0, 3);                      % centre (Hz), height (log10), sd (Hz)
    resid = flat;
    for k = 1:6
        [h, i] = max(resid);
        if h < threshold * std(resid) || h < minHeight
            break;
        end
        lo = find(resid(1:i) <= h / 2, 1, 'last');
        hi = i - 1 + find(resid(i:end) <= h / 2, 1, 'first');
        if isempty(lo), lo = 1; end
        if isempty(hi), hi = numel(f); end
        % The width from the steeper side, as specparam guesses it: the other
        % side may run on into a neighbouring peak (alpha into beta).
        fwhm = 2 * min(f(i) - f(lo), f(hi) - f(i));
        sd = min(max(fwhm / 2.355, widthSd(1)), widthSd(2));
        peaks(end + 1, :) = [f(i), h, sd]; %#ok<AGROW>
        resid = resid - gaussians(f, peaks(end, :));
    end

    % 4. the background without the peaks, then the peaks together
    if ~isempty(peaks)
        ap = polyfit(x, y - gaussians(f, peaks), 1);
        flat = y - polyval(ap, x);
        % Bounded as specparam bounds it: each centre within 1.5 of its first
        % width of where it was found, heights positive, widths within the
        % limits. Unbounded, a peak could drift into its neighbour's place
        % and out of the range it was found in.
        guess = peaks;
        toPeaks = @(u) boundedPeaks(reshape(u, [], 3), guess, widthSd);
        cost = @(u) sum((flat - gaussians(f, toPeaks(u))) .^ 2);
        u = fminsearch(cost, zeros(1, numel(guess)), ...
            optimset('Display', 'off', 'MaxFunEvals', 8000, 'MaxIter', 8000));
        peaks = toPeaks(u);
        peaks = peaks(peaks(:, 2) >= minHeight, :);
    end
    model = polyval(ap, x) + gaussians(f, peaks);
    r.r2 = 1 - sum((y - model) .^ 2) / sum((y - mean(y)) .^ 2);
    r.exponent = -ap(1);
    r.aperiodic = polyval(ap, x);
    r.peaks = peaks;

    inRange = peaks(:, 1) >= range(1) & peaks(:, 1) <= range(2);
    if any(inRange)
        cand = peaks(inRange, :);
        [~, b] = max(cand(:, 2));
        r.hz = cand(b, 1);
        r.height = 10 ^ cand(b, 2);
        r.fwhm = 2.355 * cand(b, 3);
    end
    w = f >= range(1) & f <= range(2);
    above = max(flat(w), 0);
    if any(above > 0)
        r.cog = sum(f(w) .* above) / sum(above);
    else
        r.cog = mean(range);
    end
end

% ======================================================================= %
function [f, P] = welchSpectrum(data, srate, segment)
%WELCHSPECTRUM  One-sided PSD averaged over Welch segments, epochs and
%   channels; a segment holding a NaN (a rejected trial) is left out.
    [nChan, nsamp, nEp] = size(data);
    L = min(nsamp, max(8, round(segment * srate)));
    step = max(1, floor(L / 2));
    w = hann(L, 'periodic')';
    nfft = max(L, 2 ^ nextpow2(ceil(srate / 0.1)));
    f = (0:nfft / 2) * srate / nfft;
    acc = zeros(1, nfft / 2 + 1);
    count = 0;
    for e = 1:nEp
        for s0 = 1:step:(nsamp - L + 1)
            seg = double(reshape(data(:, s0:s0 + L - 1, e), nChan, L));
            if any(~isfinite(seg(:)))
                continue;
            end
            seg = detrend(seg')';
            F = fft(seg .* w, nfft, 2);
            acc = acc + mean(abs(F(:, 1:nfft / 2 + 1)) .^ 2, 1);
            count = count + 1;
        end
    end
    if count == 0
        error('Alakazam:SpectralMeasure', 'There are no intact epochs to estimate a spectrum from.');
    end
    P = 2 * acc / count / (srate * sum(w .^ 2));
end

function peaks = boundedPeaks(u, guess, widthSd)
%BOUNDEDPEAKS  Gaussians from unbounded parameters U around GUESS: centre
%   guess +- 1.5 guessed SD, height guess x exp(u), SD within WIDTHSD.
    peaks = zeros(size(guess));
    peaks(:, 1) = guess(:, 1) + 1.5 * guess(:, 3) .* tanh(u(:, 1));
    peaks(:, 2) = guess(:, 2) .* exp(u(:, 2));
    peaks(:, 3) = widthSd(1) + (widthSd(2) - widthSd(1)) * (tanh(u(:, 3) + ...
        atanh(2 * (guess(:, 3) - widthSd(1)) / (widthSd(2) - widthSd(1)) - 1 + eps * (guess(:, 3) == widthSd(1)) ...
        - eps * (guess(:, 3) == widthSd(2)))) + 1) / 2;
end

function g = gaussians(f, peaks)
    g = zeros(size(f));
    for k = 1:size(peaks, 1)
        g = g + peaks(k, 2) * exp(-(f - peaks(k, 1)) .^ 2 / (2 * peaks(k, 3) ^ 2));
    end
end

function v = getOr(s, name, default)
    if isfield(s, name) && ~isempty(s.(name)), v = s.(name); else, v = default; end
end
