function EEG = ClassifyComponents(EEG)
%CLASSIFYCOMPONENTS  ICLabel's class probabilities for EEG's ICA components.
%
%   EEG = TransTools.ClassifyComponents(EEG) runs ICLabel with the network
%   Alakazam uses (TransTools.IclabelNetwork) and stores the result where
%   ICLabel does, in EEG.etc.ic_classification.
%
%   ICLabel takes stretches of the data in a random order for its spectra and
%   autocorrelations, so it starts from a fixed seed, as the decomposition
%   does (TransTools.IcaPlan), and MATLAB's own random numbers are left as
%   they were.
%
%   See also TRANSTOOLS.RUNICA, TRANSTOOLS.CLASSIFIEDBY.
    EEG = TransTools.WithRestoredRng(@() seeded(EEG));
end

function EEG = seeded(EEG)
    rng(1, 'twister');
    EEG = iclabel(EEG, TransTools.IclabelNetwork());
end
