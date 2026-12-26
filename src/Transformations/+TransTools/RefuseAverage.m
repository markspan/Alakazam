function RefuseAverage(EEG, step)
%REFUSEAVERAGE  Stop a step that needs the trials when it is given an average.
%
%   TransTools.RefuseAverage(EEG, STEP) does nothing for a recording or for
%   epochs. On an average it throws Alakazam:<STEP>, saying to run the step
%   before Average. STEP is the transformation's own name.
    if strcmpi(char(string(TransTools.FieldOr(EEG, 'DataFormat', ''))), 'Averaged')
        throw(MException(['Alakazam:' step], ['Problem in %s: this works on a recording or on ' ...
            'single trials, and this dataset is an average. Would you run it before Average?'], step));
    end
end
