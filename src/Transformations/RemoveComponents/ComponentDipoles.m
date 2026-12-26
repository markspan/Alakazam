function [rv, why] = ComponentDipoles(EEG)
%COMPONENTDIPOLES  Fit one equivalent current dipole per ICA component, and
%   report how much of each component's scalp map it fails to explain.
%
%   [RV, WHY] = ComponentDipoles(EEG) returns RV, one residual variance per
%   component as a fraction in [0, 1], NaN for a component whose search for a
%   dipole stopped with an error. When no component could be fitted at all, RV
%   is empty and WHY says why, for the user to read.
%
%   WHY A DIPOLE FIT BELONGS AT COMPONENT LEVEL AND NOWHERE ELSE HERE. An
%   equivalent current dipole assumes the activity it explains comes from
%   one small patch. That assumption is wrong for an ERP, which is why
%   Alakazam's source analysis is a distributed inverse instead (see
%   SourceClusterStats). It is however exactly right for an ICA component:
%   a component IS a single fixed scalp topography by construction, so
%   asking "could one dipole have produced this map?" is a well-posed
%   question with a meaningful answer.
%
%   AND THE ANSWER IS USEFUL PRECISELY WHEN IT IS NO. A component that one
%   dipole explains badly is usually not one cortical source: muscle, line
%   noise, or two sources ICA failed to separate. A low value does not make it
%   brain, though: a dipole under one electrode explains a single bad channel
%   almost entirely, and one near the eyes explains a blink. Residual variance is
%   a physical criterion that is independent of ICLabel's classifier, and the
%   two disagreeing is worth the user's attention. The convention in the EEGLAB
%   literature is to treat components above about 15% residual variance as
%   unlikely to be single cortical sources; that threshold is a convention, not
%   a law, and is left to the user rather than applied here.
%
%   NO ANSWER SAYS NOTHING. Every map has a dipole that fits it best, however
%   badly, so a search that stops with an error is about the optimiser and not
%   about the component.
%
%   THE FIT is FieldTrip's (ft_dipolefitting: a grid search, refined for each
%   component), on the template head the source estimates use, with the
%   electrodes placed on it by name (TransTools.TemplateHead). Channels that
%   are not in the 10-5 template take no part.
%
%   FieldTrip is used when it is installed and never downloaded for this, and
%   an error costs a column and not the dialog that shows it: the selector is
%   useful without it.
%
%   See also REMOVECOMPONENTS, TRANSTOOLS.TEMPLATEHEAD.
    rv = [];
    why = '';
    if ~isfield(EEG, 'icaweights') || isempty(EEG.icaweights)
        why = 'This dataset has no ICA decomposition.';
        return;
    end
    if ~TransTools.isFieldTripAvailable()
        why = 'FieldTrip, which fits the dipoles, is not installed.';
        return;
    end
    try
        rv = fitDipoles(EEG);
    catch err
        why = err.message;
    end
end

% ======================================================================= %
function rv = fitDipoles(EEG)
%FITDIPOLES  One dipole for each column of the decomposition's scalp maps.
    labels = {EEG.chanlocs(EEG.icachansind).labels};
    [elec, headmodel] = TransTools.TemplateHead(labels, 'Alakazam:ComponentDipoles');
    % A dipole has six parameters, and the average reference takes one more.
    if numel(elec.label) < 8
        throw(MException('Alakazam:ComponentDipoles', ['One dipole fits any scalp map of %d channels, ' ...
            'so it takes at least 8 with a 10-5 position to tell.'], numel(elec.label)));
    end

    [~, rows] = ismember(lower(elec.label), lower(labels));
    maps = double(EEG.icawinv(rows, :));
    nComp = size(maps, 2);
    names = compose('IC%d', (1:nComp)');
    components = struct('topo', maps, 'unmixing', pinv(maps), 'topolabel', {elec.label}, 'label', {names}); %#ok<NASGU> used in evalc
    cfg = struct('component', 1:nComp, 'model', 'moving', 'elec', elec, 'headmodel', headmodel, ...
        'resolution', 10, 'feedback', 'no', ...
        'dipfit', struct('display', 'off', 'optimfun', optimiser())); %#ok<NASGU> used in evalc
    [~, source] = evalc('ft_dipolefitting(cfg, components);');

    rv = nan(nComp, 1);
    for k = 1:nComp
        % Without a residual variance this is the grid search's best point.
        if isfield(source.dip, 'rv') && ~isempty(source.dip(k).rv)
            rv(k) = source.dip(k).rv;
        end
    end
end

function name = optimiser()
%OPTIMISER  fminunc with the Optimization Toolbox and fminsearch without it.
%   That is FieldTrip's own rule, but FieldTrip takes any fminunc for the
%   toolbox, and MATLAB R2026a has one without it that ends many searches with
%   "Unable to load a message catalog".
    if isempty(ver('optim'))
        name = 'fminsearch';
    else
        name = 'fminunc';
    end
end
