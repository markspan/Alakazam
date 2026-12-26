classdef TemplateHeadTest < matlab.unittest.TestCase
%TEMPLATEHEADTEST  The electrodes stand where they belong on the head model.
%
%   Run with: runtests('tests/TemplateHeadTest.m').
%
%   See also TRANSTOOLS.TEMPLATEHEAD.

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            for p = {fullfile(root, 'src'), fullfile(root, 'src', 'Support'), fullfile(root, 'src', 'Transformations')}
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
            end
            FieldTripFixtures.require(testCase);
        end
    end

    methods (Test)
        function theElectrodesStandOnTheSkin(testCase)
        %   Turned by 90 degrees, as EEGLAB's positions are, they stand 17 mm
        %   from it on average.
            [elec, headmodel] = TransTools.TemplateHead({'Fz', 'Cz', 'Pz', 'C3', 'C4', 'O1', 'O2', 'F7', 'F8'}, 'Alakazam:Test');

            [~, outer] = max(arrayfun(@(b) max(b.pos(:, 3)), headmodel.bnd));
            skin = headmodel.bnd(outer).pos;
            gap = arrayfun(@(k) min(vecnorm(skin - elec.elecpos(k, :), 2, 2)), 1:numel(elec.label));
            testCase.verifyLessThan(mean(gap), 8);
        end

        function theNoseIsInFrontAndLeftIsLeft(testCase)
            elec = TransTools.TemplateHead({'Fz', 'Pz', 'C3', 'C4'}, 'Alakazam:Test');

            at = @(name) elec.elecpos(strcmp(elec.label, name), :);
            testCase.verifyGreaterThan(at('Fz') * [0 1 0]', 40);
            testCase.verifyLessThan(at('Pz') * [0 1 0]', -40);
            testCase.verifyLessThan(at('C3') * [1 0 0]', -40);
            testCase.verifyGreaterThan(at('C4') * [1 0 0]', 40);
        end

        function anElectrodeIsFoundInAnySpellingAndAnUnknownOneLeftOut(testCase)
            elec = TransTools.TemplateHead({'OZ', 'EOG1', 'fp1'}, 'Alakazam:Test');

            testCase.verifyEqual(elec.label(:)', {'Fp1', 'Oz'});
            testCase.verifySize(elec.elecpos, [2 3]);
            testCase.verifySize(elec.chanpos, [2 3]);
        end

        function noElectrodeAtAllIsAnErrorOfTheCaller(testCase)
            testCase.verifyError(@() TransTools.TemplateHead({'EOG1', 'EOG2'}, 'Alakazam:Test'), 'Alakazam:Test');
        end
    end
end
