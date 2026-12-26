function [id, matfilename, rawfilename] = resolveCachePaths(this, name)
%RESOLVECACHEPATHS  The cache-id / cached-.mat-path / raw-source-path
%   triple every per-format loader (loadBVAFile/loadSETFile/loadMATFile/
%   loadERPFile) derives from a raw filename the same way.
%
%   Shared by all four loaders. Uses fullfile, not strcat: RawDirectory and
%   CacheDirectory end in a path separator only when they come from a .wksp
%   file that happened to store them that way, not when they are WorkSpace's
%   own defaults. Joined without one, a path is wrong without an error (e.g.
%   "...\Data\EEGexample1.vhdr" instead of "...\Data\EEG\example1.vhdr"),
%   nothing matches it, and the tree opens empty.
    [~, id, ~] = fileparts(name);
    matfilename = fullfile(this.CacheDirectory, [id '.mat']);
    rawfilename = fullfile(this.RawDirectory, name);
end
