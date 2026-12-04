function setupDirectories(this)
%SETUPDIRECTORIES  Put the authored source tree on the path.
%   All paths are resolved absolutely, so the app does not depend on the
%   current working directory. RootDir (src) holds the app code and the
%   +uiextras package (added by putting src on the path); the plot View
%   classes live in src/Views (added explicitly, since src itself is added
%   non-recursively); the Transformations are added with their subfolders.
    warning("off", "MATLAB:ui:javacomponent:FunctionToBeRemoved");
    addpath(this.RootDir, '-end');
    % Authored source is grouped into folders under src (added explicitly, since
    % src itself is added non-recursively so the @class / +package folders are
    % not put on the path directly): the plot View classes, the uifigure
    % Dialogs, IO (import/export/format conversion), Reports (the Quarto/R
    % report generators and the CSV exporters that feed them, including the
    % +ReportDoc/+ReportSections packages -- IO's own name stopped describing
    % most of what lived there once this grew past three files), Support
    % helpers, and Demo, the guided tour (AlakazamTour).
    for sub = {'Views', 'Dialogs', 'IO', 'Reports', 'Support', 'Demo'}
        addpath(fullfile(this.RootDir, sub{1}), '-end');
    end
    addpath(genpath(fullfile(this.RootDir, 'Transformations')));
    % Installed plugins, after everything of the application's own (see
    % Plugins): a plugin cannot take the name of a function already here.
    Plugins.addToPath();
end
