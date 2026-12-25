classdef UserHomeFolderTest < matlab.unittest.TestCase
%USERHOMEFOLDERTEST  Where src/userHomeFolder.m finds the home folder that
%   every install folder and every home-relative workspace path is under.
%
%   The order is the contract: USERPROFILE (which tests set to keep
%   installs out of the real home folder), then HOME (macOS and Linux),
%   and Java's user.home only after both, so that a MATLAB without Java
%   still finds a home folder wherever either is set. Each case changes
%   the two variables and puts them back after.
%
%   Run with: runtests('tests/UserHomeFolderTest.m').
%
%   See also USERHOMEFOLDER, PINNEDINSTALLTEST.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function restoreTheVariablesAfter(testCase)
            for name = {'USERPROFILE', 'HOME'}
                testCase.addTeardown(@setenv, name{1}, getenv(name{1}));
            end
        end
    end

    methods (Test)
        function userProfileComesFirst(testCase)
            setenv('USERPROFILE', fullfile(tempdir, 'profile'));
            setenv('HOME', fullfile(tempdir, 'home'));
            testCase.verifyEqual(userHomeFolder(), fullfile(tempdir, 'profile'));
        end

        function homeAnswersWithoutAUserProfile(testCase)
        %HOMEANSWERSWITHOUTAUSERPROFILE  macOS and Linux: USERPROFILE is
        %   unset there, and HOME must answer before Java is asked.
            setenv('USERPROFILE', '');
            setenv('HOME', fullfile(tempdir, 'home'));
            testCase.verifyEqual(userHomeFolder(), fullfile(tempdir, 'home'));
        end

        function javaIsTheLastResort(testCase)
            testCase.assumeTrue(usejava('jvm'), 'Needs Java to ask it.');
            setenv('USERPROFILE', '');
            setenv('HOME', '');
            testCase.verifyEqual(userHomeFolder(), ...
                char(java.lang.System.getProperty('user.home')));
        end

        function theAnswerIsAlwaysText(testCase)
            testCase.verifyClass(userHomeFolder(), 'char');
        end

        function noLookupIsLeftThatSkipsHome(testCase)
        %NOLOOKUPISLEFTTHATSKIPSHOME  The reason this function exists: four
        %   copies of the lookup went from USERPROFILE straight to Java.
        %   Any new copy should call userHomeFolder instead.
            root = fileparts(fileparts(mfilename('fullpath')));
            files = dir(fullfile(root, 'src', '**', '*.m'));
            offenders = {};
            for k = 1:numel(files)
                file = fullfile(files(k).folder, files(k).name);
                if strcmp(files(k).name, 'userHomeFolder.m')
                    continue;
                end
                if contains(fileread(file), 'user.home')
                    offenders{end + 1} = file; %#ok<AGROW>
                end
            end
            testCase.verifyEmpty(offenders, ['These look up the home folder themselves; ' ...
                'call userHomeFolder() instead: ' strjoin(offenders, ', ')]);
        end
    end
end
