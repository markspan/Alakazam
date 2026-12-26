function fmt = inferDataFormat(EEG)
%INFERDATAFORMAT  'CONTINUOUS', 'EPOCHED' or 'Averaged', derived from EEG's
%   own shape -- not trusted from a DataFormat field that might not exist at
%   all (a file not created by Alakazam: a plain EEGLAB .set, or a .mat
%   someone else saved) or might be stale.
%
%   EEGLAB itself tells epoched data from continuous by SHAPE (channels x
%   samples x trials, ndims(EEG.data)==3) or a non-empty .epoch struct array
%   (pop_epoch's own marker, which survives even when a single-trial result
%   has been squeezed back to 2 dimensions) -- EEG.trials==1 alone is NOT
%   enough to call something continuous, since a genuinely continuous
%   recording also reports trials==1. Epoched data is then EPOCHED (more
%   than one trial) or Averaged (exactly one: an ERP/grand-average waveform
%   set).
%
%   An epoched file taken for CONTINUOUS would go to SignalView, which is
%   built for 2-D continuous data and cannot draw it.
%
%   See also LOADSETFILE, LOADMATFILE.
    isEpoched = ndims(EEG.data) == 3 || (isfield(EEG, 'epoch') && ~isempty(EEG.epoch));
    if ~isEpoched
        fmt = 'CONTINUOUS';
    elseif isfield(EEG, 'trials') && EEG.trials > 1
        fmt = 'EPOCHED';
    else
        fmt = 'Averaged';
    end
end
