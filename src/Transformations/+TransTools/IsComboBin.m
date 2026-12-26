function mask = IsComboBin(bins)
%ISCOMBOBIN  Which bins are combination bins.
%   MASK = TransTools.IsComboBin(BINS) is a 1 x numel(BINS) logical row,
%   true for each combination bin ("bin 3 = bin 1 - bin 2") and false for
%   each ordinary bin, whose trials come from matching events.
%
%   BINS is either an EEG.bindesc or the .bins of a DefineBins spec
%   (DefineBinsEngine.parseSpec): both carry the combination as .combo, a
%   struct array of .bin and .coeff that is empty for an ordinary bin. A
%   single bin, EEG.bindesc(b), gives a scalar.
%
%   ROBUST TO WHAT A DATASET MAY CARRY. A struct without a .combo field (a
%   dataset made by hand, a bindesc from before combination bins existed) has no
%   combination bins, so its mask is all false, one per bin; anything that
%   is not a struct (a dataset with no bins, bindesc = []) gives an empty
%   mask. Neither is an error, so every caller can index with it directly:
%
%       ordinary = find(~TransTools.IsComboBin(EEG.bindesc));
%
%   ONE DEFINITION FOR EVERY CALLER, the Deconvolve plugin included. What
%   makes a bin a combination is a definition and not a convenience, and a
%   missing field has to mean the same everywhere.
%
%   See also TRANSTOOLS.COMBOORDER, DEFINEBINS, AVERAGE.
    if ~isstruct(bins)
        mask = false(1, 0);
        return;
    end
    mask = false(1, numel(bins));
    if ~isempty(bins) && isfield(bins, 'combo')
        mask = ~cellfun(@isempty, reshape({bins.combo}, 1, []));
    end
end
