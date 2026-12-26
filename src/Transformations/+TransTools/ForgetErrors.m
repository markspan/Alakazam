function EEG = ForgetErrors(EEG, channels)
%FORGETERRORS  Mark an average's error estimates for CHANNELS as not known.
%
%   EEG = TransTools.ForgetErrors(EEG, CHANNELS) sets the standard error
%   (EEG.stErr) and the aSME (EEG.aSME) of the channels numbered CHANNELS to
%   NaN. A dataset without them comes back unchanged.
%
%   For a step that makes a channel out of others (interpolation,
%   re-referencing, a derived channel). The error of a mixture depends on how
%   its parts vary together over the trials, which an average no longer
%   holds. Keeping the old channel's error would describe a signal that is no
%   longer there. Run the step before Average, and Average computes it.
%
%   See also TRANSTOOLS.OVERBINS, TRANSTOOLS.ALIGNCHANNELCOMPANIONS.
    for name = {'stErr', 'aSME'}
        if isfield(EEG, name{1}) && size(EEG.(name{1}), 1) >= max([channels(:); 0])
            EEG.(name{1})(channels, :) = NaN;
        end
    end
end
