function [ output, options ] = Fourier( varargin )
%FOURIER Computes Fourier transform of input data with customizable options.
%   [ output, options ] = Fourier( input, opts ) computes the Fourier
%   transform of the input data using various options specified in 'opts'.
%   The function supports several output formats such as voltage, power,
%   voltage density, and power density.
%
%   Input Arguments:
%   ----------------
%   varargin : Can be one of the following:
%       - input : Struct containing data to be transformed.
%       - input, opts : Structs specifying options for transformation.
%
%   Output Arguments:
%   -----------------
%   output : Struct
%       Struct containing the Fourier transformed data.
%       Fields include:
%       - DataType : Type of data (always 'FrequencyDomain').
%       - trials : Number of segments processed.
%       - freqs : Frequencies corresponding to the Fourier transform.
%       - data : Transformed data in the specified format (volt, power, etc.).
%       - pnts : Number of points in the transformed data.
%       - SpectrumUnit : options.Output, what .data holds ('Volt', 'Power',
%         ...). Average starts from its input, so an averaged spectrum keeps
%         it, and FourierView reads it for the axis label and to tell power
%         (10*log10 in a dB ratio) from amplitude (20*log10).
%
%   options : Struct
%       Updated options struct after processing input arguments. Contains
%       the parameters for the Fourier transformation (only these fields are
%       read by the compute; the app-styled TransformOptionsDialog collects
%       exactly this set):
%       - Output : Output format ('Volt', 'Power', 'VoltDens', 'PowerDens',
%         'Complex', 'PSD'). The first four are MAGNITUDES: abs() is applied per
%         segment, so phase is discarded and .data is real. 'Complex' keeps
%         the raw coefficients instead, .data is complex, and abs() of it
%         reproduces 'Volt' exactly.
%
%         WHICH ONE YOU WANT DEPENDS ON THE ORDER YOU INTEND TO AVERAGE IN.
%         Averaging magnitude spectra across trials is an INCOHERENT
%         average: it keeps induced (non-phase-locked) activity, and is the
%         total spectrum. Averaging complex spectra is a COHERENT average:
%         everything not phase locked to the epoch cancels, leaving the
%         evoked spectrum, and it equals running Fourier on an already
%         averaged dataset (the DFT is linear, so those two agree exactly).
%         The two differ by the induced power, which is frequently most of
%         the signal, so this is a real choice and not a formatting one.
%
%         'PSD' IS THE ONLY CALIBRATED ONE. It is a Welch periodogram in
%         units^2/Hz: its integral over frequency equals the signal's mean
%         square, so it can be compared against other software and against
%         published values. Power and PowerDens cannot: they square the
%         single-sided AMPLITUDE of 'Volt', as BrainVision Analyzer does, so
%         their integral misses by exactly 2x in one direction or the other.
%
%         THE TAPER'S CORRECTION, for all outputs but PSD, is Analyzer's: one
%         factor per window, 1 / rms(window), which gives the tapered data
%         the total variance of the data before it (Analyzer 2 User Manual,
%         Fast Fourier Transform, "Brief description of how the data window
%         works"). It is a correction for power, not for the height of a
%         peak: a sinusoid of amplitude A reads A untapered, and
%         A * mean(window) / rms(window) tapered, .816 A under a full Hanning
%         window. For the amplitude at one frequency use SpectralMeasure.
%       - FullSpectrum : logical; when true the (one-sided) magnitude is
%         doubled (fs = 2 below) to account for the folded negative half.
%       - Window : Windowing function used ('Hanning', 'Hamming', etc.; see
%         TransTools.WindowByName for the full list).
%       - Window_Length : Length of the windowing function in percentage.
%       - Resolution : Resolution mode ('Max' or 'Other').
%       - ResVal : Resolution value (Hz) for the 'Other' mode. The spacing
%         is at most ResVal (the FFT length is a power of two), and never
%         coarser than the segment's own: a whole segment is always
%         transformed, zero-padded when ResVal asks for a finer spacing.
%
%   Notes:
%   ------
%   - If 'opts' is not provided, the dialog is shown to collect them.
%   - Supports windowing functions like Hanning, Hamming, Bartlett, etc.
%   - Computes the Fourier transform for each segment of the input data.
%   - A channel rejected in a segment (NaN) is blank there; the others are not
%     affected.
%
%   Example:
%   --------
%   % Create a sample EEG structure
%   EEG.data = randn(4, 100); % 4 channels of random data
%   EEG.srate = 250; % Sampling rate
%
%   % Compute Fourier transform with default options
%   [output, options] = Fourier(EEG);
%
%         TOOLBOX OR OWN CODE. The transform is MATLAB's fft and the windows
%         are the Signal Processing Toolbox's (TransTools.WindowByName).
%         EEGLAB's spectopo gives a Welch spectrum in dB and FieldTrip's
%         ft_freqanalysis('mtmfft') a power spectrum, or complex coefficients
%         with cfg.output = 'fourier'; neither has the amplitude outputs on
%         BrainVision Analyzer's documented scale (Volt and the rest, kept
%         for continuity with analyses made there). The calibrated output,
%         PSD, is the power FieldTrip computes, per hertz instead of per bin:
%         FieldTripReferenceTest holds it to ft_freqanalysis to 1e-15.
%
%   See also: fft, TransTools.BusyGate
%
%   Author: M.M.Span
%
%   Version: 1.0
%   License: GPLv2 or Newer
%
%   Contact: m.m.span@rug.nl

[options, interactive] = TransTools.InitGuard(nargin, 'Alakazam:Fourier', varargin{2:end});

if interactive
    % Literal defaults, then seed field by field from the last Fourier run
    % in this workspace (TransformSettings), so a field a stored value
    % predates still falls back to its default rather than being missing.
    defaults = struct('Output', 'Volt', 'FullSpectrum', true, ...
        'Window', 'Hanning', 'Window_Length', 100, ...
        'Resolution', 'Max', 'ResVal', 0.333);
    seed = defaults;
    stored = TransformSettings.get('Fourier');
    if ~isempty(stored)
        f = fieldnames(defaults);
        for si = 1:numel(f)
            if isfield(stored, f{si}) && ~isempty(stored.(f{si}))
                seed.(f{si}) = stored.(f{si});
            end
        end
    end

    % 'Complex' is a UNIT here rather than a separate "keep phase" tick
    % box, so the invalid combinations cannot be expressed: power is
    % |X|^2 by definition, and a "Power + keep phase" checkbox state would
    % have no meaning to honour.
    outputs     = {'Volt', 'Power', 'VoltDens', 'PowerDens', 'Complex', 'PSD'};
    windows     = {'No', 'Hanning', 'Hamming', 'Bartlett', 'BlackmanHarris', ...
                   'BohmanWin', 'NuttallWin', 'ParzenWin', 'RectWin', 'Triang'};
    resolutions = {'Max', 'Other'};

    options = TransformOptionsDialog( ...
        'title', 'Fourier options', ...
        'Description', ['Windowed FFT of each segment. Choose the output units, ' ...
            'the taper window and the frequency resolution.'], ...
        'separator', 'Output:', ...
        {'Units'; 'Output'}, TransTools.PutFirst(outputs, seed.Output), ...
        {'Full spectrum (x2)'; 'FullSpectrum'}, toLogical(seed.FullSpectrum), ...
        'separator', 'Window:', ...
        {'Taper'; 'Window'}, TransTools.PutFirst(windows, seed.Window), ...
        {'Length (% of segment)'; 'Window_Length'}, seed.Window_Length, ...
        'separator', 'Resolution:', ...
        {'Mode'; 'Resolution'}, TransTools.PutFirst(resolutions, seed.Resolution), ...
        {'Resolution (Hz, "Other" mode)'; 'ResVal'}, seed.ResVal);
    if isempty(options)
        % Cancelled: nothing to persist (leave the remembered settings
        % untouched) and nothing to run -- Alakazam.onTransformation
        % treats an empty EEG as "cancelled", not an error.
        output = [];
        return;
    end
    options.Name = 'Fourier';
    TransformSettings.set('Fourier', options);
end

input = varargin{1};
output = input;

output.DataType = 'FrequencyDomain';
output.SpectrumUnit = char(options.Output);   % see the header: survives Average
[nchan,nsamp,nseg] = size(input.data);

%% use full spectrum: power * 2;
fs = 1;
if toLogical(options.FullSpectrum)
    fs = 2;
end
%--------------------------------------------------------------------------
%
% total length of 'fullwin' must match the datalength
sizeofwin  = floor((options.Window_Length/100) * nsamp);
% The number of samples the window differs from 1, half at each end, so it
% must be even.
if (mod(sizeofwin,2))
    sizeofwin=sizeofwin+1; 
end
% The rest of the samples are left unchanged by the window.
additional = zeros(nsamp - sizeofwin,1)+1;

prev = TransTools.WindowByName(options.Window, sizeofwin);

fullwin = [prev(1:floor(length(prev)/2)); additional; prev(floor(length(prev)/2+1):end)]';
fullwin = fullwin(1:nsamp);
corrected = fullwin / rms(fullwin);      % the taper's correction, see the header

%--------------------------------------------------------------------------
% THE FFT LENGTH. Max: the segment's own length, padded to a power of two.
% Other: the length that gives the requested spacing, but never shorter than
% the segment. fft(x, NFFT) with NFFT below the segment's length transforms
% only its first NFFT samples, so a spacing coarser than the segment's own
% would silently drop the rest of every segment (at 200 Hz, a 1 s segment
% and 2 Hz, 72 of its 200 samples). Such a spacing is padded up to the
% segment's own instead, which is then the same as Max.
NFFT = 2^nextpow2(nsamp);
if strcmpi(options.Resolution, 'Other')
    NFFT = max(NFFT, 2^nextpow2(floor(input.srate/options.ResVal)));
end

if strcmpi(options.Output, 'Complex')
    % Preallocated complex up front: assigning a complex page into a real
    % array works, but reallocates the whole thing on the first segment.
    data = complex(zeros(nchan, NFFT, nseg));
else
    data = zeros(nchan, NFFT, nseg);
end

output.trials = nseg;

TransTools.BusyGate('progress', 0);

output.freqs = input.srate/2*linspace(0,1,NFFT/2+1);
rotation = exp(-1i * 2 * pi * (0:NFFT - 1) * input.srate / NFFT * firstSampleTime(input, nsamp));

for seg = 1:nseg
        TransTools.BusyGate('progress', seg/nseg);

        if strcmpi(options.Output, 'PSD')
            % CALIBRATED WELCH PERIODOGRAM, in units^2/Hz. The fold doubles
            % the POWER, and leaves DC and Nyquist alone because they have no
            % mirror partner, so the integral over frequency is the mean
            % square. (FullSpectrum doubles the amplitude, which is four times
            % the power.) FullSpectrum is ignored: a PSD is one-sided by
            % definition.
            Xw = fft(fullwin .* input.data(:,:,seg), NFFT, 2);
            P  = (abs(Xw) .^ 2) ./ (input.srate * sum(fullwin .^ 2));
            P(:, 2:NFFT/2) = 2 * P(:, 2:NFFT/2);
            data(:,:,seg) = P;
            continue;
        end

        % The complex spectrum, of which every other output is a fixed
        % transform. Its phase is that of exp(-i*2*pi*f*t) with t the dataset's
        % own time: from the event in an epoch, as in SpectralMeasure and
        % FieldTrip.
        spec = fs * fft(corrected .* input.data(:,:,seg), NFFT, 2) / nsamp;
        switch lower(options.Output)
            case 'complex'
                data(:,:,seg) = spec .* rotation;
            case 'volt'
                data(:,:,seg) = abs(spec);
            case 'power'
                data(:,:,seg) = abs(spec) .^ 2;
            case 'voltdens'
                data(:,:,seg) = abs(spec) ./ (input.srate/NFFT);
            case 'powerdens'
                data(:,:,seg) = (abs(spec) .^ 2) ./ (input.srate/NFFT);
        end
end

output.data = gather(data(:,1:NFFT/2+1,:));
output.pnts = NFFT/2+1;
end

function t0 = firstSampleTime(input, nsamp)
%FIRSTSAMPLETIME  The time of the segment's first sample, in seconds: an epoch's
%   axis is in ms, and a continuous recording's in seconds (DEVELOPER.md). A
%   dataset with no usable axis counts from its first sample.
    t0 = 0;
    times = TransTools.FieldOr(input, 'times', []);
    if numel(times) ~= nsamp || ~all(isfinite(times))
        return;
    end
    t0 = double(times(1));
    if ~strcmpi(char(string(TransTools.FieldOr(input, 'DataFormat', ''))), 'CONTINUOUS')
        t0 = t0 / 1000;
    end
end

function tf = toLogical(v)
%TOLOGICAL  Coerce a stored FullSpectrum value to logical, tolerating an
%   older 'On'/'Off' string as well as a logical/numeric.
if islogical(v)
    tf = v;
elseif isnumeric(v)
    tf = v ~= 0;
else
    tf = any(strcmpi(char(string(v)), {'on', 'true', 'yes', '1'}));
end
end
