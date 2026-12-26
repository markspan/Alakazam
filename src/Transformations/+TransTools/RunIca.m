function EEG = RunIca(EEG, plan)
%RUNICA  Decompose every channel of EEG by ICA, as PLAN says.
%
%   EEG = TransTools.RunIca(EEG, PLAN) runs EEGLAB's pop_runica with the
%   algorithm, the number of components and the seed of PLAN
%   (TransTools.IcaPlan), and leaves MATLAB's own random numbers as they were
%   (TransTools.WithRestoredRng).
%
%   pop_runica is always given its algorithm: called without one it opens
%   EEGLAB's ICA dialog in the middle of the step. Continuous and epoched data
%   are decomposed alike.
%
%   runica takes no seed of its own. It resets its generator from the clock
%   unless told not to, and then always starts from state 0, so its result is
%   repeatable but does not depend on PLAN.seed; with a drawn seed (above 1)
%   it is left to the clock.
%
%   See also TRANSTOOLS.ICAPLAN, AUTOEYEICA, REMOVECOMPONENTS.
    dims = {};
    if strcmp(plan.icatype, 'fastica')
        if plan.rank < plan.nChannels
            dims = {'lastEig', plan.rank};
        end
        arguments = [{'icatype', 'fastica'}, dims];
    else
        if plan.rank < plan.nChannels
            dims = {'pca', plan.rank};
        end
        if plan.seed == 1
            reset = 'off';
        else
            reset = 'on';
        end
        arguments = [{'icatype', 'runica', 'extended', 1, 'rndreset', reset}, dims];
    end
    EEG = TransTools.WithRestoredRng(@() seeded(EEG, plan.seed, arguments));
end

function EEG = seeded(EEG, seed, arguments)
    rng(seed, 'twister');
    EEG = pop_runica(EEG, arguments{:});
end
