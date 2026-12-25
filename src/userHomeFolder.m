function home = userHomeFolder()
%USERHOMEFOLDER  The current user's home folder, found without needing Java.
%   HOME = userHomeFolder() returns the folder that Documents/MATLAB sits
%   in: USERPROFILE on Windows (C:\Users\<name>), HOME on macOS and Linux.
%
%   WHY ONE FUNCTION. Every folder Alakazam installs into or stores paths
%   relative to is under this one: EEGLAB and the pinned toolkits
%   (EEGLabEnvironment), the plugins (Plugins.folder), GEDAI
%   (ensureLatestGEDAI) and a workspace's home-relative folders
%   (WorkSpace.userHome). Each used to look it up itself, and four of them
%   skipped HOME, so on macOS and Linux they asked Java, which a MATLAB
%   started without it (startAlakazam's "Start without Java") does not
%   have. Asked here, they cannot disagree or fall behind one another.
%
%   THE ORDER. USERPROFILE first, on every system: tests point it at a
%   temporary folder to keep installs out of the real home folder
%   (PinnedInstallTest), and outside Windows it is normally unset, so HOME
%   answers there. Java's user.home is asked only when neither is set and
%   MATLAB has Java. With none of the three there is nowhere to install
%   to, and that is said rather than guessed at.
%
%   See also EEGLABENVIRONMENT, PLUGINS, JAVASUPPORT.
    home = getenv('USERPROFILE');
    if isempty(home)
        home = getenv('HOME');
    end
    if isempty(home) && usejava('jvm')
        home = char(java.lang.System.getProperty('user.home'));
    end
    if isempty(home)
        error('Alakazam:noHomeFolder', ...
            ['I could not find your home folder, I''m afraid: neither USERPROFILE ' ...
             'nor HOME is set. Please set one of them to your home folder and try again.']);
    end
    home = char(home);
end
