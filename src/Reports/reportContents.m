function contents = reportContents(entries)
%REPORTCONTENTS  What a measurements report is about: its kind, its design,
%   its conditions and the things that were measured.
%
%   CONTENTS = reportContents(ENTRIES), for the entries generateQuartoReport is
%   given, returns a struct:
%     .title           'ERP' or 'Spectral', from the measurements found
%     .groupColumn     the CSV column that tells its blocks apart: 'window' or
%                      'frequency_label'
%     .blocks          one per window or frequency, .label and .measureTypes
%     .ordinaryLabels  the labels of the bins that hold trials
%     .comboBins       the combination bins, .label and .recipeText
%     .plan            the model the design supports (reportDesignPlan)
%     .hasGroups       whether there are two or more groups of people
%     .useLmm          whether that takes a mixed model even for two bins
%
%   Decided here, in MATLAB, because the flat CSV does not hold it:
%   EEG.bindesc(b).combo, a subject's group and a subject's person and session.
%   The design comes from deriveDesign, which the Show Design panel uses too, so
%   the panel and the report cannot disagree about the same recordings.
%
%   Two bins and no other factor stay a paired t-test: the same comparison as a
%   mixed model would make, stated more simply, with a rank-based check beside
%   it. Any further factor makes it a mixed model.
%
%   See also GENERATEQUARTOREPORT, DERIVEDESIGN, REPORTDESIGNPLAN, DESIGNRECORDS.
    if isempty(entries)
        throw(MException('Alakazam:generateQuartoReport', ...
            'I''m afraid generateQuartoReport needs at least one Measure result to build a report from.'));
    end
    EEG = entries(1).EEG;
    contents = struct();
    if isfield(EEG, 'measurements') && ~isempty(EEG.measurements)
        contents.title = 'ERP';
        contents.groupColumn = 'window';
        contents.blocks = erpBlocks(EEG);
    elseif isfield(EEG, 'spectralMeasures') && ~isempty(EEG.spectralMeasures)
        contents.title = 'Spectral';
        contents.groupColumn = 'frequency_label';
        contents.blocks = spectralBlocks(EEG);
    else
        throw(MException('Alakazam:generateQuartoReport', ...
            ['I''m afraid generateQuartoReport needs a dataset with at least one Measure window ' ...
             '(EEG.measurements) or Spectral Measure (EEG.spectralMeasures).']));
    end

    [contents.ordinaryLabels, contents.comboBins] = classifyBins(EEG);

    contents.plan = reportDesignPlan(deriveDesign(designRecords(entries)));
    contents.hasGroups = ~isempty(contents.plan.betweenFactors);
    contents.useLmm = contents.hasGroups || numel(contents.plan.withinFactors) > 1;
end

function blocks = erpBlocks(EEG)
%ERPBLOCKS  One block per Measure window, .label/.measureTypes (from
%   measureRowTypes) -- the ERP counterpart of spectralBlocks.
    blocks = struct('label', {}, 'measureTypes', {});
    for w = 1:numel(EEG.measurements)
        win = EEG.measurements{w};
        blocks(end + 1) = struct('label', char(string(win.label)), ...
            'measureTypes', {measureRowTypes(win)}); %#ok<AGROW>
    end
end

function blocks = spectralBlocks(EEG)
%SPECTRALBLOCKS  One block per named frequency in EEG.spectralMeasures,
%   .label/.measureTypes -- the Spectral counterpart of erpBlocks. Every
%   named frequency always carries power/amplitude/snr/itc/phase (see
%   SpectralMeasure.m); coherence/phaselag are additional, only present
%   when that frequency was measured against a reference channel. A band
%   ("lo .. hi") carries induced_power alone --
%   exactly mirroring exportSpectralCSV.m's own writeEntry, so this can
%   never claim a measure_type the CSV does not actually have a column
%   value for.
    blocks = struct('label', {}, 'measureTypes', {});
    for w = 1:numel(EEG.spectralMeasures)
        m = EEG.spectralMeasures{w};
        types = {'power', 'amplitude', 'snr', 'itc', 'phase'};
        if isfield(m, 'band') && ~isempty(m.band)
            types = {'induced_power'};   % a band row's one measure, as the CSV writes it
        elseif ~isempty(strtrim(char(string(m.refChannel))))
            types = [types, {'coherence', 'phaselag'}]; %#ok<AGROW>
            if isfield(m, 'inPhaseAmplitude')   % as the CSV decides it
                types = [types, {'in_phase_amplitude'}]; %#ok<AGROW>
            end
        end
        blocks(end + 1) = struct('label', char(string(m.label)), 'measureTypes', {types}); %#ok<AGROW>
    end
end

function [ordinaryLabels, comboBins] = classifyBins(EEG)
%CLASSIFYBINS  ORDINARYLABELS (cellstr, real conditions) and COMBOBINS (a
%   struct array, .label/.recipeText, one per DefineBins/Average
%   combination bin) from EEG.bindesc. A dataset with no bindesc at all
%   (an unbinned Average) is treated as one implicit ordinary bin, "1" --
%   csvBinLabel's own fallback for exactly this case, so this matches
%   whatever bin value actually ended up in the CSV.
    comboBins = struct('label', {}, 'recipeText', {});
    if ~isfield(EEG, 'bindesc') || isempty(EEG.bindesc)
        ordinaryLabels = {'1'};
        return;
    end
    bindesc = EEG.bindesc;
    isCombo = TransTools.IsComboBin(bindesc);
    ordinaryLabels = {bindesc(~isCombo).label};
    for b = find(isCombo)
        comboBins(end + 1) = struct('label', char(string(bindesc(b).label)), ...
            'recipeText', comboRecipeText(bindesc, bindesc(b))); %#ok<AGROW>
    end
end

function txt = comboRecipeText(bindesc, entry)
%COMBORECIPETEXT  A combination bin's own recipe as readable text, e.g.
%   "Rare - Frequent" or "0.5*Left + 0.5*Right" -- entry.combo's own .bin
%   values are referenced bins' .index (Average.m's own convention), not
%   array positions, so they are mapped back to a label via bindesc's own
%   .index field.
    indices = [bindesc.index];
    parts = strings(1, numel(entry.combo));
    for t = 1:numel(entry.combo)
        refLabel = bindesc(indices == entry.combo(t).bin).label;
        coeff = entry.combo(t).coeff;
        if t == 1
            if coeff < 0; sgn = "-"; else; sgn = ""; end
        else
            if coeff < 0; sgn = " - "; else; sgn = " + "; end
        end
        if abs(coeff) == 1
            magTxt = "";
        else
            magTxt = string(sprintf('%.3g*', abs(coeff)));
        end
        parts(t) = sgn + magTxt + string(refLabel);
    end
    txt = char(strjoin(parts, ""));
end
