function [elec, headmodel] = TemplateHead(labels, errorId)
%TEMPLATEHEAD  FieldTrip's template head: the electrodes named in LABELS, and
%   the BEM head model they belong to. Both are in mm.
%
%   [ELEC, HEADMODEL] = TransTools.TemplateHead(LABELS, ERRORID) looks the
%   electrodes up by name, upper or lower case, in the 10-5 template. A name
%   that is not in it (an EOG channel, say) is left out, so ELEC.label has the
%   template's own order and spelling: put per-channel data in that order
%   before using the two together. No name at all in it is an error, ERRORID.
%
%   THE DATASET'S OWN POSITIONS ARE NOT USED. EEGLAB's have the nose along +X
%   and the head model has it along +Y, so they would sit on it turned by 90
%   degrees, with Fz above an ear.
%
%   FieldTrip must be available: ask TransTools.isFieldTripAvailable, or call
%   TransTools.ensureFieldTrip, first.
%
%   See also TRANSTOOLS.BUILDSOURCEFORWARDMODEL, COMPONENTDIPOLES,
%   TRANSTOOLS.TEMPLATE1005FILE.
    ft_defaults;
    elec = ft_convert_units(ft_read_sens(TransTools.Template1005File(errorId)), 'mm');
    keep = ismember(lower(elec.label), lower(cellstr(string(labels))));
    if ~any(keep)
        throw(MException(errorId, ['I''m afraid none of this dataset''s channels match FieldTrip''s ' ...
            'own 10-5 electrode template, so I cannot place them on its head model.']));
    end
    for field = intersect({'label', 'elecpos', 'chanpos', 'chantype', 'chanunit'}, fieldnames(elec)')
        elec.(field{1}) = elec.(field{1})(keep, :);
    end

    file = fullfile(fileparts(which('ft_defaults')), 'template', 'headmodel', 'standard_bem.mat');
    saved = struct2cell(load(file));
    if ~isscalar(saved)
        throw(MException(errorId, 'I expected to find exactly one variable in %s, but found %d instead.', ...
            file, numel(saved)));
    end
    headmodel = ft_convert_units(saved{1}, 'mm');
end
