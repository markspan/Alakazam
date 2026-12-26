classdef FourierTest < matlab.unittest.TestCase
%FOURIERTEST  Unit tests for src/Transformations/Fourier/Fourier.m.
%
%   Two kinds: relationships between the outputs (Power is Volt squared,
%   FullSpectrum doubles Volt), and values worked out by hand for a sine that
%   falls on a bin of the transform, where nothing leaks.
%
%   Fourier takes INPUT as varargin{1}, not a named first parameter (see
%   TransTools.InitGuard's own header comment for why) -- called here the
%   same way the app itself calls it, Fourier(EEG, opts).
%
%   Run with: runtests('tests/FourierTest.m').

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src', 'Transformations', 'Fourier')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src', 'Transformations')));
        end
    end

    methods (Test)
        function peakLandsAtInputFrequency(testCase)
        %PEAKLANDSATINPUTFREQUENCY  A single-channel, single-segment,
        %   exactly-256-sample sine at a frequency exactly aligned to the
        %   256-point FFT's own bin grid, with no taper: its peak should land
        %   exactly at the input frequency's own bin.
            srate = 250;
            nsamp = 256; % a power of 2: Resolution='Max' -> NFFT == nsamp exactly, no zero-padding
            freq  = 20 * srate / nsamp; % bin-aligned: 20*250/256 = 19.53125 Hz
            t = (0:nsamp - 1) / srate;

            EEG = struct('data', sin(2 * pi * freq * t), 'srate', srate);
            opts = struct('Output', 'Volt', 'FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            [result, ~] = Fourier(EEG, opts);

            [~, peakIdx] = max(result.data(1, :, 1));
            testCase.verifyEqual(result.freqs(peakIdx), freq, 'AbsTol', 1e-6);
        end

        function powerEqualsVoltSquared(testCase)
        %POWEREQUALSVOLTSQUARED  Power and Volt come from the same
        %   underlying per-segment computation (see Fourier.m's own
        %   comment: Volt is computed once and reshaped per Output, not
        %   recomputed per branch), so Power must equal Volt.^2 exactly,
        %   for any window/data, not just the leakage-free case above.
            EEG = struct('data', testSignal(), 'srate', 250);
            base = struct('FullSpectrum', true, 'Window', 'Hanning', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            voltOpts = base; voltOpts.Output = 'Volt';
            powerOpts = base; powerOpts.Output = 'Power';

            [voltResult, ~]  = Fourier(EEG, voltOpts);
            [powerResult, ~] = Fourier(EEG, powerOpts);

            testCase.verifyEqual(powerResult.data, voltResult.data .^ 2, 'AbsTol', 1e-10);
        end

        function densityOutputsDivideByFrequencyResolution(testCase)
        %DENSITYOUTPUTSDIVIDEBYFREQUENCYRESOLUTION  VoltDens = Volt /
        %   (srate/NFFT); PowerDens = Power / (srate/NFFT) -- the same
        %   division applied to each of the two base quantities tested
        %   above.
            EEG = struct('data', testSignal(), 'srate', 250);
            base = struct('FullSpectrum', true, 'Window', 'Hanning', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            voltOpts = base; voltOpts.Output = 'Volt';
            voltDensOpts = base; voltDensOpts.Output = 'VoltDens';
            powerOpts = base; powerOpts.Output = 'Power';
            powerDensOpts = base; powerDensOpts.Output = 'PowerDens';

            [voltResult, ~]      = Fourier(EEG, voltOpts);
            [voltDensResult, ~]  = Fourier(EEG, voltDensOpts);
            [powerResult, ~]     = Fourier(EEG, powerOpts);
            [powerDensResult, ~] = Fourier(EEG, powerDensOpts);

            NFFT = 2 * (voltResult.pnts - 1);
            freqRes = EEG.srate / NFFT;

            testCase.verifyEqual(voltDensResult.data, voltResult.data ./ freqRes, 'AbsTol', 1e-10);
            testCase.verifyEqual(powerDensResult.data, powerResult.data ./ freqRes, 'AbsTol', 1e-10);
        end

        function fullSpectrumExactlyDoublesTheMagnitude(testCase)
        %FULLSPECTRUMEXACTLYDOUBLESTHEMAGNITUDE  FullSpectrum multiplies
        %   the whole per-segment result by a fixed factor of 2 (fs = 2 in
        %   Fourier.m); everything else about the two runs below is
        %   identical, so the ratio should be exactly 2, elementwise.
            EEG = struct('data', testSignal(), 'srate', 250);
            base = struct('Output', 'Volt', 'Window', 'Hanning', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            fullOpts = base; fullOpts.FullSpectrum = true;
            halfOpts = base; halfOpts.FullSpectrum = false;

            [fullResult, ~] = Fourier(EEG, fullOpts);
            [halfResult, ~] = Fourier(EEG, halfOpts);

            testCase.verifyEqual(fullResult.data, 2 * halfResult.data, 'AbsTol', 1e-10);
        end

        function resolutionOtherProducesTheRequestedNFFT(testCase)
        %RESOLUTIONOTHERPRODUCESTHEREQUESTEDNFFT  Resolution='Other' with a
        %   ResVal finer than the segment's own spacing should size the FFT
        %   to 2^nextpow2(floor(srate/ResVal)), reflected in output.pnts
        %   (== NFFT/2 + 1): 128 samples at 250 Hz and 0.5 Hz ask for 512.
            EEG = struct('data', testSignal(), 'srate', 250);
            opts = struct('Output', 'Volt', 'FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Other', 'ResVal', 0.5);

            [result, ~] = Fourier(EEG, opts);

            expectedNFFT = 2 ^ nextpow2(floor(EEG.srate / opts.ResVal));
            testCase.verifyEqual(expectedNFFT, 512);
            testCase.verifyEqual(result.pnts, expectedNFFT / 2 + 1);
            testCase.verifyLessThanOrEqual(result.freqs(2), opts.ResVal);
        end

        function resolutionOtherNeverDropsSamples(testCase)
        %RESOLUTIONOTHERNEVERDROPSSAMPLES  A spacing coarser than the
        %   segment's own used to shorten the FFT below the segment, which
        %   transforms only the first NFFT samples (manual issue M9): at
        %   200 Hz, 200 samples and 2 Hz, only the first 128. It is padded up
        %   to the segment instead, so the result is Max's, and a signal that
        %   lives only in the dropped samples still shows.
            srate = 200;
            data = zeros(1, 200);
            data(151:200) = sin(2 * pi * 20 * (0:49) / srate);   % after sample 128 only
            EEG = struct('data', data, 'srate', srate);
            otherOpts = struct('Output', 'Volt', 'FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Other', 'ResVal', 2);
            maxOpts = otherOpts;
            maxOpts.Resolution = 'Max';

            [coarse, ~] = Fourier(EEG, otherOpts);
            [whole, ~] = Fourier(EEG, maxOpts);

            testCase.verifyEqual(coarse.pnts, 2 ^ nextpow2(200) / 2 + 1);
            testCase.verifyEqual(coarse.data, whole.data, 'AbsTol', 1e-12);
            testCase.verifyGreaterThan(max(coarse.data), 0.1, ...
                'The sine in the last 50 samples should be in the spectrum.');
        end

        function outputMetadataIsPopulatedCorrectly(testCase)
        %OUTPUTMETADATAISPOPULATEDCORRECTLY  DataType, trials (segment
        %   count) and the freqs/pnts/data shape agreement.
            data = testSignal();
            data = cat(3, data, data, data); % 3 identical segments
            EEG = struct('data', data, 'srate', 250);
            opts = struct('Output', 'Volt', 'FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            [result, ~] = Fourier(EEG, opts);

            testCase.verifyEqual(result.DataType, 'FrequencyDomain');
            testCase.verifyEqual(result.trials, 3);
            testCase.verifyEqual(numel(result.freqs), result.pnts);
            testCase.verifyEqual(size(result.data), [1, result.pnts, 3]);
            testCase.verifyEqual(result.freqs(1), 0);
            testCase.verifyEqual(result.freqs(end), EEG.srate / 2, 'AbsTol', 1e-9);
        end

        function noArgumentsThrowsAFriendlyError(testCase)
        %NOARGUMENTSTHROWSAFRIENDLYERROR  A regression test for the fix
        %   noted in Fourier.m's own header comment: calling Fourier()
        %   with no arguments at all used to fail much later, deep inside
        %   the function, with a raw "index exceeds array bounds" instead
        %   of the app's usual "Problem in Fourier: ..." message.
            testCase.verifyError(@() Fourier(), 'Alakazam:Fourier');
        end

        function complexOutputKeepsThePhase(testCase)
        %COMPLEXOUTPUTKEEPSTHEPHASE  'Complex' stores the raw coefficients,
        %   and its magnitude is exactly the 'Volt' output.
            EEG = struct('data', testSignal(), 'srate', 250);
            base = struct('FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            cOpts = base; cOpts.Output = 'Complex';
            vOpts = base; vOpts.Output = 'Volt';
            [C, ~] = Fourier(EEG, cOpts);
            [V, ~] = Fourier(EEG, vOpts);

            testCase.verifyFalse(isreal(C.data), 'Complex output must keep phase.');
            testCase.verifyTrue(isreal(V.data), 'Volt output is a magnitude.');
            testCase.verifyEqual(abs(C.data), V.data, 'AbsTol', 1e-12, ...
                'abs(Complex) must reproduce Volt exactly: same quantity, one step earlier.');
        end

        function theUnitIsStampedOnTheSpectrum(testCase)
        %THEUNITISSTAMPEDONTHESPECTRUM  FourierView reads SpectrumUnit to
        %   label its axis and to choose 10*log10 (power) or 20*log10
        %   (amplitude) for a ratio in dB. Average starts from its input
        %   (EEG = input), which is what carries it on to an averaged spectrum.
            EEG = struct('data', testSignal(), 'srate', 250);
            base = struct('FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);
            for unit = {'Volt', 'Power', 'VoltDens', 'PowerDens', 'Complex', 'PSD'}
                opts = base;
                opts.Output = unit{1};
                [result, ~] = Fourier(EEG, opts);
                testCase.verifyEqual(result.SpectrumUnit, unit{1});
            end
        end

        function complexOutputHasTheSignalsOwnPhase(testCase)
        %COMPLEXOUTPUTHASTHESIGNALSOWNPHASE  The phase is that of the DFT,
        %   exp(-i*2*pi*f*t) with t from the segment's first sample, and not
        %   that of its complex conjugate: a cosine starting at phase PHI
        %   reads PHI at its own frequency. Fourier used to transpose with ',
        %   which conjugates, and read -PHI. Set up as
        %   peakLandsAtInputFrequency is (bin-aligned, no taper, no padding),
        %   so the reading is exact.
            srate = 250;
            nsamp = 256;
            k = 20;
            freq = k * srate / nsamp;
            t = (0:nsamp - 1) / srate;
            opts = struct('Output', 'Complex', 'FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);
            for phi = [-2.5, -1, 0.4, 2]
                EEG = struct('data', cos(2 * pi * freq * t + phi), 'srate', srate);
                [result, ~] = Fourier(EEG, opts);
                testCase.verifyEqual(angle(result.data(1, k + 1, 1)), phi, 'AbsTol', 1e-9, ...
                    sprintf('A cosine starting at phase %g should read %g, not its negative.', phi, phi));
            end
        end

        function theTaperCorrectionKeepsTheTotalVariance(testCase)
        %THETAPERCORRECTIONKEEPSTHETOTALVARIANCE  Analyzer's rule (its manual,
        %   "Brief description of how the data window works"): the factor
        %   belongs to the window, and makes the variance after it match the
        %   variance before. A sinusoid of amplitude 1 then reads
        %   mean(w) / rms(w), .816 under a full Hanning and 1 with no taper.
            nsamp = 256;
            t = (0:nsamp - 1) / 256;
            EEG = struct('data', sin(2 * pi * 20 * t), 'srate', 256);
            opts = struct('Output', 'Volt', 'FullSpectrum', true, 'Window', 'Hanning', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);
            r = Fourier(EEG, opts);
            testCase.verifyEqual(max(r.data), sqrt(2 / 3), 'AbsTol', 0.005);
            opts.Window = 'No';
            r = Fourier(EEG, opts);
            testCase.verifyEqual(max(r.data), 1, 'AbsTol', 1e-10);
        end

        function aChannelsSpectrumDoesNotDependOnTheOthers(testCase)
            rng(11, 'twister');
            t = (0:255) / 256;
            alone = sin(2 * pi * 20 * t);
            burst = zeros(1, 256);
            burst(120:136) = 50;
            opts = struct('Output', 'Volt', 'FullSpectrum', true, 'Window', 'Hanning', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);
            expected = Fourier(struct('data', alone, 'srate', 256), opts);
            for other = {randn(1, 256), burst, 1000 * alone}
                r = Fourier(struct('data', [alone; other{1}], 'srate', 256), opts);
                testCase.verifyEqual(r.data(1, :), expected.data, 'AbsTol', 1e-12);
            end
        end

        function averagingComplexSpectraEqualsTransformingTheAverage(testCase)
        %AVERAGINGCOMPLEXSPECTRAEQUALSTRANSFORMINGTHEAVERAGE  The reason
        %   the option exists.
        %
        %   The DFT is linear, so a coherent (complex) average of per-trial
        %   spectra IS the spectrum of the averaged signal. That identity
        %   is unavailable from the magnitude outputs, where abs() has
        %   already discarded the phase the cancellation needs.
        %
        %   It holds under a taper too, since the taper's correction is
        %   the same for every segment.
            nTrials = 5;
            rng(42);
            trials = zeros(1, 128, nTrials);
            for k = 1:nTrials
                trials(1, :, k) = testSignal() + 0.3 * randn(1, 128);
            end

            for taper = {'No', 'Hanning'}
                base = struct('Output', 'Complex', 'FullSpectrum', true, ...
                    'Window', taper{1}, 'Window_Length', 100, ...
                    'Resolution', 'Max', 'ResVal', 1);

                perTrial = struct('data', trials, 'srate', 250);
                [C, ~] = Fourier(perTrial, base);
                coherent = mean(C.data, 3);

                averaged = struct('data', mean(trials, 3), 'srate', 250);
                [B, ~] = Fourier(averaged, base);

                testCase.verifyEqual(coherent, B.data, 'AbsTol', 1e-10, ...
                    ['mean(Fourier) and Fourier(mean) must agree for complex output: ' taper{1}]);
            end
        end

        function magnitudeAveragingIsNotTheSameThing(testCase)
        %MAGNITUDEAVERAGINGISNOTTHESAMETHING  And the difference is not an
        %   error: mean(|X|) >= |mean(X)| by the triangle inequality, the
        %   gap being the induced, non-phase-locked part. This is why the
        %   two outputs both need to exist.
            nTrials = 5;
            rng(42);
            trials = zeros(1, 128, nTrials);
            for k = 1:nTrials
                trials(1, :, k) = testSignal() + 0.3 * randn(1, 128);
            end
            base = struct('FullSpectrum', true, 'Window', 'No', ...
                'Window_Length', 100, 'Resolution', 'Max', 'ResVal', 1);

            cOpts = base; cOpts.Output = 'Complex';
            vOpts = base; vOpts.Output = 'Volt';
            C = Fourier(struct('data', trials, 'srate', 250), cOpts);
            V = Fourier(struct('data', trials, 'srate', 250), vOpts);

            incoherent = mean(V.data, 3);          % mean of magnitudes
            coherent   = abs(mean(C.data, 3));     % magnitude of the mean

            testCase.verifyGreaterThanOrEqual(incoherent + 1e-12, coherent, ...
                'mean(|X|) >= |mean(X)| everywhere.');
            testCase.verifyGreaterThan(max(incoherent(:) - coherent(:)), 1e-6, ...
                'With noise across trials the two must actually differ.');
        end
    end
end

function data = testSignal()
%TESTSIGNAL  A small, arbitrary single-channel, single-segment signal
%   shared by the relationship-style tests above (which never inspect its
%   exact spectral content, only relationships between different Output
%   settings run against the SAME signal).
    t = (0:127) / 250;
    data = sin(2 * pi * 10 * t) + 0.5 * sin(2 * pi * 37 * t);
end
