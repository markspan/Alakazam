function [sourcePower, info] = InverseSolution(values, leadfield, elec, headmodel, method, opts)
%INVERSESOLUTION  A distributed inverse solution, computed by FieldTrip.
%   [SOURCEPOWER, INFO] = InverseSolution(VALUES, LEADFIELD, ELEC, HEADMODEL,
%   METHOD, OPTS) returns the same nVertex x nTime, NaN-outside contract
%   TransTools.ComputeSourceEstimate returns, for METHOD one of:
%
%     'mne'      noise-normalised minimum norm (dSPM, Dale et al. 2000)
%     'eloreta'  exact low-resolution tomography (Pascual-Marqui 2007)
%     'sloreta'  standardised low-resolution tomography (Pascual-Marqui 2002)
%
%   VALUES is nChan x nTime in BuildSourceForwardModel's own RESOLVEDLABELS
%   order (the same requirement, and the same silent-scrambling hazard, as
%   ComputeSourceEstimate -- see its header). ELEC and HEADMODEL are
%   BuildSourceForwardModel's 4th and 5th return values.
%
%   WHY FIELDTRIP, AND NOT ALGEBRA OF OUR OWN. The minimum norm is a one-line
%   closed form, but eLORETA's weighting is an iterative fixed-point solve,
%   and a version of our own would be HARDER to audit than a call of the
%   reference implementation. All three methods go the same way. The closed
%   form of the minimum norm, ComputeSourceEstimate, is kept as an
%   independent check on FieldTrip's.
%
%   WHAT IS SHIMMED, AND WHAT DELIBERATELY IS NOT. FieldTrip is asked only
%   for the SPATIAL FILTER ('keepfilter'), the mathematical object each
%   method actually defines. The projection through it, the per-method
%   scaling, the collapse of free-orientation moments and the NaN padding
%   all stay here, in one shared code path. Three things follow: the
%   methods differ ONLY in how their filter is obtained and scaled; every
%   method returns an identically shaped result; and the dSPM
%   normalization -- which is what Alakazam's colour scale MEANS -- stays
%   explicit and auditable here, rather than inferred from whichever
%   convention a given FieldTrip function happens to use for .pow.
%
%   OPTS fields, all optional:
%     RegParam     relative regularization       (default 0.05)
%     Lambda       override the absolute lambda  (default: from RegParam)
%     Orientation  'magnitude' | 'normal'        (default 'magnitude')
%     Normals      nVertex x 3, required for 'normal'
%     NoiseCov     nChan x nChan noise covariance of the data, in VALUES'
%                  channel order (TransTools.BinNoiseCovariance); used by
%                  'mne' only, see below
%     SNR          signal-to-noise ratio setting the regularisation when a
%                  NoiseCov is given (default 3)
%
%   THE NOISE COVARIANCE, FOR dSPM. Without one, 'mne' assumes white noise
%   of equal variance on every channel (noise covariance lambda*I). With
%   one, it is FieldTrip's own recipe for an ERP, as its minimum-norm
%   tutorial sets it up: ft_inverse_mne with the noise covariance,
%   'prewhiten' (whitening by its eigendecomposition, which drops the
%   direction the average reference removes), 'scalesourcecov' (source
%   covariance scaled so trace(L*R*L') = trace(C)) and 'snr', so that lambda
%   is 1/SNR^2, MNE's convention. The dSPM normalisation then divides by
%   the noise the baseline actually carries, diag(M*C*M'), so a value reads
%   as standard deviations of the baseline noise (Dale et al. 2000).
%   eLORETA and sLORETA are FieldTrip's ft_inverse_eloreta and
%   ft_inverse_sloreta, whose filters follow from the leadfield and lambda
%   alone; a NoiseCov given with them is not used, and INFO.NoiseModel says
%   'identity'.
%
%   ORIENTATION decides how three free-orientation dipole components become
%   one number per vertex, and it is not a cosmetic choice:
%
%     'magnitude'  their L2 norm. Always positive. This is what the 3-D
%                  brain view shows at first, and the default here too:
%                  another default would silently alter every existing
%                  source map.
%     'normal'     projected onto the cortical normal, KEEPING THE SIGN.
%                  Required for anything a polarity is read off (region
%                  time courses, ERP measures, reports), because a
%                  magnitude cannot express a negative component.
%
%   Pass Normals from TransTools.SurfaceNormals(sourcemodel); the leadfield
%   alone does not carry the .tri needed to compute them.
%
%   LAMBDA MEANS DIFFERENT THINGS PER METHOD, worth stating plainly rather
%   than hiding behind one option name: for 'mne' it is the Tikhonov term
%   in (L*L' + lambda*I); for 'eloreta' and 'sloreta' it is FieldTrip's own
%   relative regularization of that method's own solution. The values are
%   NOT comparable across methods, and neither are the resulting scales --
%   see INFO.ScaleLabel.
%
%   INFO reports .Method, .Lambda, .ScaleLabel (what to write on a
%   colorbar), .ScaleNote (the caveat that belongs next to it), and
%   .ResidualVariance: the fraction of the scalp data's own variance NOT
%   reproduced when this estimate is projected back through the leadfield
%   it came from. Reported in plain scalp-voltage units, never touching a
%   method's own scale, so it IS comparable between 'mne' and 'eloreta' --
%   unusually for anything in this file. It is NaN for 'sloreta', whose
%   filter output is a standardised statistic rather than a current, so
%   back-projecting it is not a meaningful operation; see the computation's
%   own comment below, and for what the number does and does not tell you.
%
%   See also TRANSTOOLS.COMPUTESOURCEESTIMATE (the closed-form dSPM this is
%   validated against, see tests/SourceInverseTest.m),
%   TRANSTOOLS.BUILDSOURCEFORWARDMODEL, TRANSTOOLS.DRAWSOURCEMAP.
    if nargin < 6; opts = struct(); end
    method = lower(char(string(method)));
    [scaleLabel, scaleNote] = scaleOf(method, false);   % refuses a method it does not know

    regParam    = TransTools.FieldOr(opts, 'RegParam', 0.05);
    orientation = lower(char(string(TransTools.FieldOr(opts, 'Orientation', 'magnitude'))));
    normals     = TransTools.FieldOr(opts, 'Normals', []);
    noiseCov    = TransTools.FieldOr(opts, 'NoiseCov', []);
    snr         = double(TransTools.FieldOr(opts, 'SNR', 3));

    insideIdx = find(leadfield.inside);
    L         = cell2mat(leadfield.leadfield(insideIdx)); % nChan x (3*nInside)
    nChan     = size(L, 1);

    % THE DATA IS AVERAGE-REFERENCED HERE TO MATCH THE LEADFIELD. FieldTrip's
    % EEG leadfields are average-referenced by construction, so the forward
    % model cannot produce a common-mode component, and that part of data on any
    % other reference is unexplainable by any source whatsoever. Left in, the
    % inverse does not fail, it silently misfits: on a 61-channel recording
    % referenced to linked mastoids the minimum norm explained 25% of the
    % variance, whatever lambda was, and 100% once the data were
    % average-referenced. Doing it to data that already are changes nothing.
    values = double(values);
    values = values - mean(values, 1);

    useNoise = strcmp(method, 'mne') && ~isempty(noiseCov);
    if useNoise
        noise  = averageReferenced(noiseCov, nChan);
        lambda = 1 / snr ^ 2;   % FieldTrip's lambda in the whitened, scaled problem
        [scaleLabel, scaleNote] = scaleOf(method, true);
    else
        noise  = [];
        lambda = TransTools.FieldOr(opts, 'Lambda', regParam * trace(L * L') / nChan);
    end

    % EACH METHOD CONTRIBUTES A SPATIAL FILTER AND NOTHING ELSE: the projection
    % through it, and the collapse of the free orientations, are written once.
    %
    % The filter is worth keeping because it does not depend on the data, though
    % the ft_inverse_* functions are handed them: computed from two different
    % datasets on one leadfield it is bit-identical, for all three methods. A
    % group analysis inverts every subject and bin against one forward model, at
    % 0.2 s (mne) to 3.9 s (eloreta) a filter. The key is the leadfield's own
    % content, since reusing another model's filter would silently invert one
    % montage's data through another's; and the noise covariance when it is used.
    key = struct('lead', leadfieldDigest(L), 'method', method, 'lambda', lambda, ...
        'regParam', regParam, 'nChan', nChan, 'nInside', numel(insideIdx), 'noise', []);
    if useNoise
        key.noise = leadfieldDigest(noise);
    end
    M = rememberedFilter(key);
    if isempty(M)
        est = fieldTripEstimate(method, leadfield, elec, headmodel, values, lambda, regParam, noise, snr);
        M = stackFilters(est, insideIdx, nChan);
        rememberedFilter(key, M);
    end
    J = M * values;

    info.ScaleLabel = scaleLabel;
    info.ScaleNote  = scaleNote;
    info.ResidualVariance = residualVariance(method, values, L * J);

    if strcmp(method, 'mne')
        % dSPM (Dale et al. 2000): divide each dipole-moment row by its own
        % noise standard deviation, noiseVar = diag(M*Cnoise*M'). Cnoise is
        % the baseline's covariance when there is one, else lambda*I. Only the
        % minimum norm gets this: eLORETA is an un-normalised amplitude, and
        % sLORETA is standardised already, by its own resolution matrix.
        if useNoise
            noiseVar = sum((M * noise) .* M, 2);
        else
            noiseVar = lambda * sum(M .^ 2, 2);
        end
        J = J ./ sqrt(max(noiseVar, eps));
    end

    sourcePower = nan(numel(leadfield.inside), size(values, 2));
    sourcePower(insideIdx, :) = collapseOrientation(J, orientation, normals, leadfield.inside);

    info.Method = method;
    info.Lambda = lambda;
    info.NoiseModel = 'identity';
    info.SNR = NaN;
    if useNoise
        info.NoiseModel = 'baseline';
        info.SNR = snr;
    end
end

% ======================================================================= %
function [label, note] = scaleOf(method, usesNoise)
%SCALEOF  What to write on the colour bar of METHOD's estimate, and the caveat
%   that belongs beside it. The scales of the methods are not comparable.
    switch method
        case 'mne'
            if usesNoise
                label = 'dSPM (baseline noise)';
                note  = ['A noise-normalised statistic, not microvolts: how many ' ...
                    'standard deviations of the baseline noise.'];
            else
                label = 'dSPM (noise-normalised)';
                note  = ['A noise-normalised statistic, not microvolts: roughly how ' ...
                    'many noise standard deviations above baseline.'];
            end
        case 'eloreta'
            label = 'eLORETA (source amplitude)';
            note  = ['eLORETA source amplitude. Exact zero-error localization of a ' ...
                'single source, but NOT noise-normalised -- not comparable to the dSPM scale.'];
        case 'sloreta'
            label = 'sLORETA (standardised)';
            note  = ['sLORETA is standardised by its own resolution matrix, so it is ' ...
                'already a statistic rather than an amplitude -- but standardised differently ' ...
                'from dSPM, and not comparable to it.'];
        otherwise
            throw(MException('Alakazam:InverseSolution', ...
                ['Problem in InverseSolution: I do not know an inverse method called "%s". ' ...
                 'I can do mne, eloreta or sloreta.'], method));
    end
end

function noise = averageReferenced(noiseCov, nChan)
%AVERAGEREFERENCED  The noise covariance of the average-referenced data,
%   H*C*H'. It has rank nChan-1; FieldTrip's prewhitening drops the null
%   direction, exactly the common mode the leadfield cannot produce.
    if ~isequal(size(noiseCov), [nChan nChan]) || any(~isfinite(noiseCov(:)))
        throw(MException('Alakazam:InverseSolution', ...
            ['Problem in InverseSolution: the noise covariance is %dx%d, or not finite, ' ...
             'for %d channels. It has to be one finite value per channel pair, in the ' ...
             'same channel order as the data.'], size(noiseCov, 1), size(noiseCov, 2), nChan));
    end
    H = eye(nChan) - 1 / nChan;
    noise = H * double(noiseCov) * H;
    noise = (noise + noise') / 2;
end

function est = fieldTripEstimate(method, leadfield, elec, headmodel, values, lambda, regParam, noise, snr)
%FIELDTRIPESTIMATE  FieldTrip's own solution, asked for its spatial filter.
%
%   Without a noise covariance the minimum norm is given lambda*I, with
%   FieldTrip's lambda at 1. FieldTrip's operator is R*A'*(A*R*A' +
%   lambda_ft^2*C)^-1, so that is L'*(L*L' + lambda*I)^-1, identical to
%   ComputeSourceEstimate's. sqrt(lambda) with C = I would give the same filter
%   but another projected noise, and so shift the dSPM scale.
%
%   eLORETA and sLORETA ask for the covariance of the data too. It goes into the
%   power they return, which is not used here, and not into the filter.
    dataCov = (values * values') / max(1, size(values, 2));
    switch method
        case 'mne'
            if isempty(noise)
                noiseOptions = {'noisecov', lambda * eye(size(values, 1)), 'lambda', 1};
            else
                noiseOptions = {'noisecov', noise, 'prewhiten', 'yes', 'scalesourcecov', 'yes', 'snr', snr};
            end
            est = ft_inverse_mne(leadfield, elec, headmodel, values, noiseOptions{:}, 'keepfilter', 'yes');
        case 'eloreta'
            est = ft_inverse_eloreta(leadfield, elec, headmodel, values, dataCov, ...
                'lambda', regParam, 'keepfilter', 'yes');
        case 'sloreta'
            est = ft_inverse_sloreta(leadfield, elec, headmodel, values, dataCov, ...
                'lambda', regParam, 'keepfilter', 'yes');
    end
end

function rv = residualVariance(method, values, predicted)
%RESIDUALVARIANCE  How much of the scalp data is left unexplained when the raw
%   current estimate is projected back through its leadfield (PREDICTED).
%
%   It is about the current and the forward model, in scalp-voltage units, not
%   about a method's scale, so it is comparable between the methods it is given
%   for. It checks the forward model (electrode registration, a bad channel, a
%   wrong reference) and not anatomical accuracy: with a few dozen electrodes
%   and some 20000 vertices, many other sources would explain the data as well.
%
%   NaN for sLORETA. Its output is standardised by its own resolution matrix, a
%   dimensionless statistic, so projecting it back has no physical meaning.
    rv = NaN;
    if ~strcmp(method, 'sloreta')
        rv = sum((values(:) - predicted(:)) .^ 2) / max(sum(values(:) .^ 2), eps);
    end
end

function inside = collapseOrientation(J, orientation, normals, isInside)
%COLLAPSEORIENTATION  One value per vertex and instant from the three free
%   orientations: their length, or their projection on the cortical normal,
%   which keeps the sign (see the header).
    nInside = size(J, 1) / 3;
    nTime = size(J, 2);
    J = reshape(J, 3, nInside, nTime);
    switch orientation
        case 'magnitude'
            inside = reshape(sqrt(sum(J .^ 2, 1)), nInside, nTime);
        case 'normal'
            if isempty(normals)
                throw(MException('Alakazam:InverseSolution', ...
                    ['Problem in InverseSolution: a signed (normal-projected) estimate ' ...
                     'needs the cortical surface normals, and none were given. Pass ' ...
                     'opts.Normals from TransTools.SurfaceNormals(sourcemodel).']));
            end
            if size(normals, 1) ~= numel(isInside) || size(normals, 2) ~= 3
                throw(MException('Alakazam:InverseSolution', ...
                    ['Problem in InverseSolution: I was given %dx%d surface normals but ' ...
                     'this source model has %d vertices. Those two have to describe the ' ...
                     'same surface, or the sign would be taken from the wrong vertex.'], ...
                    size(normals, 1), size(normals, 2), numel(isInside)));
            end
            inside = reshape(sum(J .* normals(find(isInside), :)', 1), nInside, nTime); %#ok<FNDSB> 0/1 numbers index too
        otherwise
            throw(MException('Alakazam:InverseSolution', ...
                ['Problem in InverseSolution: Orientation must be "magnitude" or ' ...
                 '"normal", not "%s".'], orientation));
    end
end

function M = stackFilters(est, insideIdx, nChan)
%STACKFILTERS  FieldTrip returns one 3 x nChan filter per source point, in a
%   cell array indexed over ALL vertices. Stack the inside ones into the
%   single (3*nInside) x nChan operator the shared projection wants, in
%   exactly insideIdx's order so the reshape further down lines up.
%
%   LEADFIELD is passed to ft_inverse_* as the source model itself:
%   ft_prepare_leadfield's own output already IS a FieldTrip source model
%   carrying a precomputed leadfield (.pos/.inside/.leadfield), and all
%   three functions check isfield(sourcemodel,'leadfield') and use it
%   rather than recomputing. That is what keeps ELEC and HEADMODEL from
%   triggering a second, expensive forward computation; they are still
%   required positionally, and are what the leadfield was built from.
    if ~isfield(est, 'filter') || isempty(est.filter)
        throw(MException('Alakazam:InverseSolution', ...
            ['Problem in InverseSolution: FieldTrip did not return a spatial filter, ' ...
             'so there is nothing to project this data through.']));
    end
    n = numel(insideIdx);
    M = zeros(3 * n, nChan);
    for k = 1:n
        w = est.filter{insideIdx(k)};
        if size(w, 1) ~= 3 || size(w, 2) ~= nChan
            throw(MException('Alakazam:InverseSolution', ...
                ['Problem in InverseSolution: FieldTrip returned a %dx%d filter where I ' ...
                 'expected 3x%d. That usually means the leadfield and the electrode set ' ...
                 'have got out of step.'], size(w, 1), size(w, 2), nChan));
        end
        M(3 * (k - 1) + (1:3), :) = w;
    end
end

% ---- spatial-filter memo ------------------------------------------------ %
function d = leadfieldDigest(L)
%LEADFIELDDIGEST  An identity for a leadfield matrix, cheap enough to take
%   on every call.
%
%   SEVERAL INDEPENDENT SUMMARIES, not one, for the same reason
%   SourceCache.Fingerprint uses several: any single statistic has changes
%   it cannot see. A sign flip preserves the absolute total, a permutation
%   of columns preserves both totals, and a scale change preserves neither
%   but is caught by any of them. Together with the exact size, which is
%   checked separately, a collision here would need two different forward
%   models agreeing on all of these at once.
%
%   Not a hash: this is guarding against an accident (two montages in one
%   session), not an adversary.
    d = [size(L, 1), size(L, 2), sum(L(:)), sum(abs(L(:))), ...
         sum(L(:) .^ 2), L(1), L(end)];
end

function M = rememberedFilter(key, value)
%REMEMBEREDFILTER  Get or store a spatial filter for KEY.
%
%   M = rememberedFilter(KEY) returns [] on a miss.
%   rememberedFilter(KEY, M) stores one.
%
%   Session memory only, deliberately, no disk layer. The expensive fixed
%   cost, the leadfield itself, is already cached to disk by
%   BuildSourceForwardModel; what is left here is 0.20 s to 3.85 s once per
%   session per (model, method, regularisation), against ~14 MB per stored
%   filter at 20484 vertices. Writing that to disk would trade real space
%   for a saving that only ever lands once per session.
%
%   THREE ENTRIES. A group analysis uses exactly one filter throughout, so
%   one would do; three lets a session compare two methods, or two
%   regularisations, without either evicting the other, at a ceiling of
%   ~43 MB.
    persistent cache
    if isempty(cache)
        cache = struct('key', {}, 'filter', {});
    end

    M = [];
    if ~isempty(cache)
        for k = 1:numel(cache)
            if isequaln(cache(k).key, key)
                M = cache(k).filter;
                cache = cache([k, setdiff(1:numel(cache), k, 'stable')]);
                return;
            end
        end
    end

    if nargin < 2
        return;   % a miss, and nothing offered to store
    end

    cache = [struct('key', key, 'filter', value), cache];
    if numel(cache) > 3
        cache = cache(1:3);
    end
    M = value;
end
