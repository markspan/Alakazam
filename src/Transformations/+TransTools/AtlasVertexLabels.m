function [vertexLabel, labels] = AtlasVertexLabels(sourcemodel, atlasName)
%ATLASVERTEXLABELS  Which anatomical region each cortical vertex sits in.
%   [VERTEXLABEL, LABELS] = AtlasVertexLabels(SOURCEMODEL, ATLASNAME)
%   returns an nVertex x 1 index into LABELS, with 0 for vertices the atlas
%   does not label.
%
%   THE MAPPING IS FIELDTRIP'S OWN: ft_sourceinterpolate with interpmethod
%   'nearest' and parameter 'tissue', as its parcellation tutorials put an
%   atlas on a source model. Every template atlas is a labelled MRI volume
%   and the source model a cortical sheet, so each vertex takes the label of
%   the voxel it lies in. Both are in MNI space, which is what makes this
%   legitimate rather than a coincidence, and it was checked: against
%   cortex_20484 and AAL, 100% of vertices land inside the atlas volume and
%   87.8% carry a non-zero label. Alakazam once read the voxels itself, and
%   gave the same label at every vertex (checked 2026-10-09 for AAL and
%   Brainnetome on the 5124- and 20484-vertex sheets).
%
%   UNLABELLED VERTICES STAY UNLABELLED (0). The ~12% that miss are mostly
%   midline and boundary vertices falling in unlabelled voxels. Assigning
%   them to a nearest labelled neighbour would silently widen every region
%   by an unprincipled amount, so they are dropped instead: a smaller,
%   honest region beats a larger, invented one.
%
%   CACHED, because this is pure geometry. Both the template source model
%   and the template atlas are the same for every subject and every
%   session, so the lookup is computed once per (atlas, vertex count) and
%   reused -- reading and transforming a whole MRI volume for every cluster
%   being named would be absurd for a result that cannot change.
%
%   WHAT IT IS USED FOR. Source cluster statistics use it only to name
%   locations ("peak in Temporal_Mid_L" rather than a vertex index). Source
%   Regions uses it to compute: it is the parcellation ft_sourceparcellate
%   averages each region over.
%
%   See also SOURCECLUSTERSTATS, TRANSTOOLS.ATLASREGIONSAT,
%   TRANSTOOLS.DESCRIBECLUSTER, TRANSTOOLS.BUILDSOURCEFORWARDMODEL.
    persistent cache
    if isempty(cache)
        cache = struct('key', {}, 'vertexLabel', {}, 'labels', {});
    end

    TransTools.ensureFieldTrip('Anatomical region labels');

    if ~isstruct(sourcemodel) || ~isfield(sourcemodel, 'pos')
        throw(MException('Alakazam:AtlasVertexLabels', ...
            'Problem in AtlasVertexLabels: I need a source model with vertex positions.'));
    end

    key = sprintf('%s|%d', lower(atlasName), size(sourcemodel.pos, 1));
    hit = find(strcmp({cache.key}, key), 1);
    if ~isempty(hit)
        vertexLabel = cache(hit).vertexLabel;
        labels      = cache(hit).labels;
        return;
    end

    atlas = ft_convert_units(ft_read_atlas(atlasFile(atlasName)), 'mm');
    sm    = ft_convert_units(sourcemodel, 'mm');
    labels = atlas.tissuelabel(:);

    % Only the sheet's geometry goes in: a source model can carry a
    % leadfield or filters, which have nothing to do with the lookup.
    sheet = struct('pos', sm.pos, 'unit', 'mm');
    if isfield(sm, 'tri')
        sheet.tri = sm.tri; %#ok<STRNU> used in evalc
    end
    cfg = struct('interpmethod', 'nearest', 'parameter', 'tissue'); %#ok<NASGU> used in evalc
    onSheet = [];
    evalc('onSheet = ft_sourceinterpolate(cfg, atlas, sheet);');   % quiet: it prints
    % A vertex outside the atlas volume comes back NaN: unlabelled, as a
    % vertex in an unlabelled voxel (0) is.
    vertexLabel = double(onSheet.tissue(:));
    vertexLabel(~isfinite(vertexLabel)) = 0;

    cache(end + 1) = struct('key', key, 'vertexLabel', vertexLabel, 'labels', {labels});
end

% ======================================================================= %
function f = atlasFile(name)
%ATLASFILE  The atlas volume for NAME, under FieldTrip's own template/atlas.
%   Only atlases actually verified against the cortical sheet are offered:
%   naming a file that exists is not the same as knowing its labels land on
%   cortex, and an atlas that mapped onto nothing would produce an empty
%   report rather than an error.
    known = struct( ...
        'aal',         fullfile('aal', 'ROI_MNI_V4.nii'), ...
        'brainnetome', fullfile('brainnetome', 'BNA_MPM_thr25_1.25mm.nii'));

    field = lower(char(string(name)));
    if ~isfield(known, field)
        throw(MException('Alakazam:AtlasVertexLabels', ...
            ['Problem in AtlasVertexLabels: I do not have a verified mapping for an atlas ' ...
             'called "%s". I know about: %s.'], field, strjoin(fieldnames(known)', ', ')));
    end

    ftRoot = fileparts(which('ft_defaults'));
    f = fullfile(ftRoot, 'template', 'atlas', known.(field));
    if ~isfile(f)
        throw(MException('Alakazam:AtlasVertexLabels', ...
            ['Problem in AtlasVertexLabels: this FieldTrip install has no atlas file at ' ...
             '%s, so I cannot name any regions.'], f));
    end
end
