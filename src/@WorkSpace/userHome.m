function home = userHome(~)
%USERHOME  Absolute path to the current user's home directory.
%   Used to store and expand home-relative workspace directories (see
%   toStoredPath / fromStoredPath). The lookup itself is userHomeFolder's,
%   shared with every install folder, so a workspace and the installs agree
%   on where home is.
    home = userHomeFolder();
end
