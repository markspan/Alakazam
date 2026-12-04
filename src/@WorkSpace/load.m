function load(this, file, ~)
%LOAD  Read a .wksp file (JSON) and open the workspace it describes.
%   LOAD(THIS) asks for the file, as Open WorkSpace does. LOAD(THIS, FILE)
%   opens FILE without asking, for a caller that made it: the guided tour
%   opens its own workspace this way (Alakazam.onTour). A callback's
%   (source, event) arguments are not a file, and are ignored as before.
    if nargin >= 2 && (ischar(file) || isstring(file)) && ~isempty(file)
        [Path, name, ext] = fileparts(char(file));
        this.Name = [name ext];
    else
        [this.Name, Path] = uiextras.uigetfile2('*.wksp');
        if (this.Name == 0) %% Cancel
            return;
        end
    end

    workspace = jsondecode(fileread(fullfile(Path, this.Name)));

    % Expand any home-relative ("~/...") directories to absolute paths for this
    % machine; absolute paths (other drives, network mounts) pass through.
    this.RawDirectory     = this.fromStoredPath(workspace.RawDirectory);
    this.CacheDirectory   = this.fromStoredPath(workspace.CacheDirectory);
    this.ExportsDirectory = this.fromStoredPath(workspace.ExportsDirectory);

    % Per-transformation remembered options this workspace was last saved
    % with (see TransformSettings); absent on an older-format .wksp file,
    % which TransformSettings.loadFrom treats as "none stored".
    if isfield(workspace, 'TransformSettings')
        TransformSettings.loadFrom(workspace.TransformSettings);
    else
        TransformSettings.reset();
    end

    % Between-subjects group assignment (see editSubjects); absent on an
    % older-format .wksp file, which -- like TransformSettings above --
    % just means "none stored".
    if isfield(workspace, 'Groups')
        this.Groups = this.groupsFromStored(workspace.Groups);
    else
        this.Groups = struct('subject', {}, 'group', {});
    end

    this.openOrAsk();
end
