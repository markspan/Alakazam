function label = csvBinLabel(EEG, b)
%CSVBINLABEL  EEG.bindesc(b)'s own label, or the bare bin number as a
%   fallback (EEG.bindesc absent/short/blank at b -- an older or
%   non-binned dataset).
%
%   Shared by exportMeasurementsCSV, exportSpectralCSV and
%   exportGrandAveragesCSV. SpectralMeasureView's own binLabel is another one:
%   it also normalises the result through char(string(...)), for use in a plot
%   title.
    if isfield(EEG, 'bindesc') && numel(EEG.bindesc) >= b && ~isempty(EEG.bindesc(b).label)
        label = EEG.bindesc(b).label;
    else
        label = num2str(b);
    end
end
