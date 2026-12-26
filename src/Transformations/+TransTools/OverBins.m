function EEG = OverBins(EEG, step)
%OVERBINS  Run an EEGLAB function on every bin of an average.
%
%   EEG = TransTools.OverBins(EEG, STEP) returns STEP(EEG), where STEP is a
%   function handle that takes a dataset and returns one, typically a call to
%   an EEGLAB pop_ function. On an average it hands STEP the bins as if they
%   were trials, and puts the average back together afterwards. Any other
%   dataset goes to STEP as it is.
%
%   WHY IT IS NEEDED. An average holds one waveform per bin in the third
%   dimension of EEG.data and says EEG.trials = 1, and it still carries the
%   events and epochs of the trials it was made from. EEGLAB takes trials = 1
%   to mean continuous data: it keeps the first bin and drops the others, or
%   strings the bins together into one long recording, and it opens a question
%   about the epochs that no longer match. To EEGLAB, bins and trials are the
%   same thing: separate stretches of data on one time axis. So the bins are
%   passed as trials, without the events, which describe another time axis.
%
%   A single bin is passed twice and the copy dropped, because EEGLAB would
%   otherwise take it for a continuous recording and select its time in
%   samples of that.
%
%   The result has the input's events, epochs and trial count. What STEP does
%   to the standard error or the noise covariance of the average is for the
%   caller to say: see TRANSTOOLS.FORGETERRORS.
%
%   See also THIRDDIMISBINS, TRANSTOOLS.FORGETERRORS, INTERPOLATE, REREF,
%   SELECTDATA.
    if ~isAverage(EEG)
        EEG = step(EEG);
        return;
    end

    input = EEG;
    nBins = size(input.data, 3);
    if nBins == 1
        EEG.data = repmat(EEG.data, 1, 1, 2);
    end
    EEG.trials = size(EEG.data, 3);
    EEG.nbchan = size(EEG.data, 1);
    EEG.pnts   = size(EEG.data, 2);
    for name = {'event', 'urevent', 'epoch'}
        EEG.(name{1}) = [];
    end

    EEG = step(EEG);

    EEG.data   = EEG.data(:, :, 1:nBins);
    EEG.trials = 1;
    for name = {'event', 'urevent', 'epoch'}
        if isfield(input, name{1})
            EEG.(name{1}) = input.(name{1});
        else
            EEG = rmfield(EEG, name{1});
        end
    end
end

function tf = isAverage(EEG)
%ISAVERAGE  Whether EEG holds one waveform per bin. An average made without
%   bins has no bindesc, so thirdDimIsBins, which asks for one, says no to it.
    tf = isfield(EEG, 'DataFormat') && ~isempty(EEG.DataFormat) ...
        && strcmpi(char(string(EEG.DataFormat)), 'Averaged');
end
