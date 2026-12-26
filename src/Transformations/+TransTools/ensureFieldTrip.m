function ensureFieldTrip(featureLabel)
%ENSUREFIELDTRIP  Make sure FieldTrip is on the path, with consent.
%   FEATURELABEL names the calling feature in the consent dialog (default
%   'Source-estimate mode', Brain3DView's own wording). FieldTrip is a
%   single shared dependency, so this is one function for every caller: the
%   source estimates (TransTools.BuildSourceForwardModel), both cluster
%   statistics (ClusterStats, SourceClusterStats) and the region names
%   (TransTools.AtlasVertexLabels).
%
%   Like AutoGEDAI's GEDAI (ensureLatestGEDAI), this is installed lazily on
%   first use, only after the user explicitly agrees: unlike the small EEGLAB
%   registry plugins EEGLabEnvironment installs quietly at startup, this is a
%   ~400 MB download every user should get to decline.
%
%   The FULL FieldTrip release (fieldtrip-<date>.zip, ~400 MB) is used,
%   NOT the "lite" build (~90 MB): lite strips out exactly the template
%   head models and source models (template/headmodel, template/
%   sourcemodel) BuildSourceForwardModel depends on, since it needs no
%   per-subject MRI -- installing lite would silently break source mode.
%
%   The download URL below is a dated release
%   (https://download.fieldtriptoolbox.org/, no permanent "always latest"
%   alias exists there unlike EEGLAB's own currentversion/ URL) -- pinned
%   deliberately, the same reasoning GEDAI's own version pin uses: a
%   fixed, once-verified version keeps source-modeling results
%   reproducible across a project's lifetime rather than silently
%   shifting under a user whenever a new FieldTrip snapshot appears.
%   Move the pin (fieldTripRelease) by hand when a refresh is actually wanted.
    if nargin < 1 || isempty(featureLabel)
        featureLabel = 'Source-estimate mode';
    end

    if ~isempty(which('ft_defaults'))
        return; % already available this session
    end

    % addpath (inside installFromZip) is deliberately session-only, so a
    % previous install is not back on the path in a fresh MATLAB session
    % even though it is still on disk -- reattach it quietly here instead
    % of re-asking for consent (already given) and re-downloading
    % (unnecessary) every single time this is needed. Only the pinned
    % build counts (fieldTripRelease): an older one is not used.
    release = TransTools.fieldTripRelease();
    existing = EEGLabEnvironment.findInstalled('fieldtrip', 'ft_defaults.m', release);
    if ~isempty(existing)
        addpath(existing);
        ft_defaults;
        return;
    end

    fieldTripUrl = ['https://download.fieldtriptoolbox.org/' release '.zip'];

    % An older build installed beside it is not used; say so, so the
    % question does not read as though FieldTrip were missing altogether.
    older = '';
    previous = EEGLabEnvironment.findInstalled('fieldtrip', 'ft_defaults.m');
    if ~isempty(previous)
        older = [newline, newline, 'The FieldTrip installed in ', previous, ...
            ' is not the build Alakazam uses now; it stays where it is.'];
    end

    install = confirmAction([], [ ...
        featureLabel ' needs FieldTrip ', strrep(release, 'fieldtrip-', ''), ...
        ', which was not found on the MATLAB path.', older, newline, newline, ...
        'FieldTrip is free, open-source (GPLv2/v3) research software from the ', ...
        'Donders Institute. This downloads the full release (about 400 MB, ', ...
        'including its template head/source models) into your Documents/MATLAB ', ...
        'folder.', newline, newline, ...
        'Download and install FieldTrip now?'], ...
        'FieldTrip not found', ...
        'Download and install', 'Cancel');

    if ~install
        throw(MException('Alakazam:FieldTripMissing', sprintf([ ...
            'I''m afraid FieldTrip is required for %s, and could not be found ' ...
             'on the MATLAB path. As its installation was declined, please install it ' ...
             'manually from https://www.fieldtriptoolbox.org/download/ (add the ' ...
             'unzipped folder to your MATLAB path, then run ft_defaults once), or ' ...
             'try again and accept the download prompt.'], featureLabel)));
    end

    EEGLabEnvironment.installFromZip(fieldTripUrl, 'fieldtrip', 'ft_defaults.m', release);
    ft_defaults;
end
