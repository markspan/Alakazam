function wksp = prepareDemoWorkspace(tour, repoRoot, varargin)
%PREPAREDEMOWORKSPACE  A workspace of its own for a guided tour: copies of the
%   tour's recordings in a scratch folder, with the example data downloaded
%   first when it is not on this computer and the user agrees.
%
%   WKSP = prepareDemoWorkspace(TOUR, REPOROOT) returns the path of the
%   tour's .wksp file, or '' when the user declined the download. TOUR is one
%   element of demoTours; REPOROOT is the repository root.
%
%   NOTHING OF THE USER'S IS TOUCHED. The recordings are copied, never moved
%   or written, into <Folder>/raw, and the workspace's Intermediate and
%   Exports folders are beside them, so every node the tour makes, and every
%   report, lands in the scratch folder. The folder is made afresh each time
%   a tour starts: a tour that found the steps already done would have
%   nothing left to show.
%
%   WHERE THE DATA IS LOOKED FOR, as the manual's screenshot tool looks
%   (captureManualImages): <repo>/Data/Luck, where downloadLuckData puts it
%   and DATA.md describes, then <ALAKAZAM_DATA>/Luck for a data folder kept
%   elsewhere. A folder counts only when it holds as many of the tour's
%   recordings as the tour needs (TOUR.dataCount), so a partial copy is not
%   mistaken for the data.
%
%   Name-value options, for tests and for callers with a window:
%     'Folder'    the scratch workspace (default <tempdir>/alakazam-tour/<id>)
%     'DataRoot'  the folder holding Luck's data, instead of looking for it
%     'Ask'       @(message) true when the user agrees to download the data
%                 (default: a question dialog)
%     'Download'  @() fetching the data into DataRoot, or into <repo>/Data/Luck
%                 (default: downloadLuckData, which must then be on the path
%                 or in the current folder: the repository root)
%
%   See also DEMOTOURS, ALAKAZAMTOUR, DOWNLOADLUCKDATA, CAPTUREMANUALIMAGES.
    parsed = inputParser();
    parsed.addParameter('Folder', fullfile(tempdir, 'alakazam-tour', tour.id), @isTextScalar);
    parsed.addParameter('DataRoot', '', @isTextScalar);
    parsed.addParameter('Ask', @askToDownload, @(f) isa(f, 'function_handle'));
    parsed.addParameter('Download', @() downloadLuckData(), @(f) isa(f, 'function_handle'));
    parsed.parse(varargin{:});
    opts = parsed.Results;

    candidates = {char(opts.DataRoot)};
    if isempty(candidates{1})
        candidates = {fullfile(repoRoot, 'Data', 'Luck'), fullfile(getenv('ALAKAZAM_DATA'), 'Luck')};
    end
    files = recordingsIn(candidates, tour);
    if isempty(files)
        if ~opts.Ask(downloadQuestion(tour))
            wksp = '';
            return;
        end
        opts.Download();
        files = recordingsIn(candidates, tour);
        if isempty(files)
            throw(MException('Alakazam:prepareDemoWorkspace', ...
                ['I''m afraid the tour''s recordings are still not there after the download: ' ...
                 'it needs %d file(s) matching %s in %s. downloadLuckData does nothing when ' ...
                 'that folder already has files in it, so a partial copy has to be moved ' ...
                 'aside first. See DATA.md.'], tour.dataCount, tour.dataPattern, ...
                fullfile(candidates{1}, tour.dataFolder)));
        end
    end

    folder = char(opts.Folder);
    if isfolder(folder)
        rmdir(folder, 's');
    end
    for sub = {'raw', 'cache', 'exports'}
        mkdir(fullfile(folder, sub{1}));
    end
    for k = 1:numel(files)
        copyRecording(files{k}, fullfile(folder, 'raw'));
    end

    % The same shape as a saved workspace (WorkSpace.save), with forward
    % slashes and a trailing one, which is what the app writes itself.
    slash = @(p) [strrep(p, '\', '/') '/'];
    spec = struct('RawDirectory', slash(fullfile(folder, 'raw')), ...
        'CacheDirectory', slash(fullfile(folder, 'cache')), ...
        'ExportsDirectory', slash(fullfile(folder, 'exports')), ...
        'TransformSettings', struct(), 'Groups', []);
    wksp = fullfile(folder, [tour.id '.wksp']);
    fid = fopen(wksp, 'w');
    if fid < 0
        throw(MException('Alakazam:prepareDemoWorkspace', ...
            'I''m afraid I could not write the tour''s workspace file, %s.', wksp));
    end
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, '%s', jsonencode(spec));
end

% ======================================================================= %
function files = recordingsIn(candidates, tour)
%RECORDINGSIN  The tour's recordings in the first candidate data folder that
%   holds enough of them, as full paths; {} when none does.
    files = {};
    for c = 1:numel(candidates)
        if isempty(candidates{c})
            continue;
        end
        listing = dir(fullfile(candidates{c}, tour.dataFolder, tour.dataPattern));
        listing = listing(~[listing.isdir]);
        if numel(listing) >= tour.dataCount
            files = cellfun(@fullfile, {listing.folder}, {listing.name}, 'UniformOutput', false);
            return;
        end
    end
end

function copyRecording(file, rawFolder)
%COPYRECORDING  FILE into RAWFOLDER, with the files EEGLAB keeps beside a
%   .set (its .fdt data, when the data is not inside the .set itself).
    copyfile(file, rawFolder);
    [folder, stem] = fileparts(file);
    for ext = {'.fdt', '.FDT'}
        companion = fullfile(folder, [stem ext{1}]);
        if isfile(companion)
            copyfile(companion, rawFolder);
        end
    end
end

function question = downloadQuestion(tour)
    question = sprintf(['The tour "%s" uses the example data of Luck''s Applied ERP Data ' ...
        'Analysis, which is not on this computer yet. Download it now? It goes into the ' ...
        'Data/Luck folder of Alakazam, is a large download, and is needed only once.'], tour.title);
end

function ok = askToDownload(question)
%ASKTODOWNLOAD  The question, for a caller without a window of its own.
    % LEGACY-JAVA-GUI: questdlg is a classic Java/AWT dialog, not a uifigure;
    % see migration.md. There is no Alakazam window yet to put a uiconfirm in.
    answer = questdlg(question, 'Example data', 'Download', 'Cancel', 'Download');
    ok = strcmp(answer, 'Download');
end

function tf = isTextScalar(value)
    tf = (ischar(value) && (isrow(value) || isempty(value))) || (isstring(value) && isscalar(value));
end
