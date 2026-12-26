classdef IndividualFrequencySectionTest < matlab.unittest.TestCase
%INDIVIDUALFREQUENCYSECTIONTEST  The report's table of the frequencies each
%   recording's peak() and cog() fundamentals found
%   (ReportSections.individualFrequencySection), and that the spectral report
%   carries it exactly when there is something to show.
%
%   Run with: runtests('tests/IndividualFrequencySectionTest.m').

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src'), 'IncludingSubfolders', true));
        end
    end

    methods (Test)
        function nothingWhenNoFrequencyWasReadFromTheData(testCase)
            entries = [entry('S01', [], 'subject'), entry('S02', [], 'subject')];
            testCase.verifyEmpty(ReportSections.individualFrequencySection(entries));
        end

        function everyRecordingIsAPeakOrAFallback(testCase)
            entries = [entry('S01', peak('iaf', 9.2, 276.6, false), 'subject'), ...
                       entry('S02', peak('iaf', 11.4, 30.2, false), 'subject'), ...
                       entry('S03', peak('iaf', 10, 1.1, true), 'subject')];
            text = ReportSections.individualFrequencySection(entries);
            testCase.verifySubstring(text, '## Individual frequencies');
            testCase.verifySubstring(text, 'Recording = c("S01", "S02", "S03")');
            testCase.verifySubstring(text, '`Frequency (Hz)` = c("9.20", "11.40", "10.00")');
            testCase.verifySubstring(text, '`Height (x background)` = c("276.6", "30.2", "1.1")');
            testCase.verifySubstring(text, '`Width (Hz)` = c("2.4", "2.4", "")');
            testCase.verifySubstring(text, '"middle of range: peak below 1.5"');
            testCase.verifySubstring(text, '2 peaks were found, at 10.30 Hz on average');
            testCase.verifySubstring(text, 'was used for S03 (iaf): this recording was measured');
            testCase.verifySubstring(text, 'alpha at iaf-2 to iaf+2');
        end

        function aGrandAverageIsNotARecording(testCase)
            entries = [entry('S01', peak('iaf', 9.2, 276.6, false), 'subject'), ...
                       entry('GA', peak('iaf', 10.1, 50, false), 'grand_average')];
            text = ReportSections.individualFrequencySection(entries);
            testCase.verifySubstring(text, 'Recording = c("S01")');
            testCase.verifySubstring(text, 'One peak was found, at 9.20 Hz.');
        end

        function theBinsAPeakWasReadFromAreNamed(testCase)
            p = peak('iaf', 10.2, 40, false);
            p.bins = {'Rest'};
            text = ReportSections.individualFrequencySection(entry('S01', p, 'subject'));
            testCase.verifySubstring(text, 'read from the trials of bin "Rest"');
        end

        function aCentreOfGravityHasNoHeight(testCase)
            p = peak('c', 10.31, NaN, false);
            p.kind = 'cog';
            text = ReportSections.individualFrequencySection(entry('S01', p, 'subject'));
            testCase.verifySubstring(text, '`Height (x background)` = c("")');
            testCase.verifySubstring(text, 'Used = c("centre of gravity")');
            testCase.verifySubstring(text, '*c* is the centre of gravity');
        end

        function aCentreOfGravityThatFellBackIsSaidSo(testCase)
            p = peak('c', 10, NaN, true);
            p.kind = 'cog';
            text = ReportSections.individualFrequencySection(entry('S01', p, 'subject'));
            testCase.verifySubstring(text, '"middle of range: no peak"');
        end

        function noPeakAtAllIsSaidSo(testCase)
            text = ReportSections.individualFrequencySection(entry('S01', peak('iaf', 10, NaN, true), 'subject'));
            testCase.verifySubstring(text, '"middle of range: no peak"');
            testCase.verifySubstring(text, 'No recording had a peak high enough');
        end

        function theSpectralReportCarriesTheSection(testCase)
            withPeaks = [entry('S01', peak('iaf', 9.2, 276.6, false), 'subject'), ...
                         entry('S02', peak('iaf', 11.4, 30.2, false), 'subject')];
            testCase.verifySubstring(generateQuartoReport(withPeaks, 'x.csv'), '## Individual frequencies');
            without = [entry('S01', [], 'subject'), entry('S02', [], 'subject')];
            testCase.verifyEmpty(strfind(generateQuartoReport(without, 'x.csv'), 'Individual frequencies'));
        end
    end
end

% ======================================================================= %
function p = peak(name, hz, height, fallback)
    p = struct('name', name, 'kind', 'peak', 'range', [7 13], 'channels', 'O1 Oz O2', ...
        'hz', hz, 'height', height, 'above', 1.5, 'fallback', fallback, 'fwhm', 2.4, ...
        'exponent', 1.1, 'r2', 0.98, 'bins', {{}}, 'trials', 60);
end

function e = entry(subject, peaks, datasetType)
%ENTRY  A report entry for one recording with an alpha band row, its peak log
%   PEAKS ([] for a result with no frequency read from the data).
    band = struct('label', 'alpha', 'freq', 0, 'channels', {{'{O1+Oz+O2}'}}, 'refChannel', '', ...
        'power', nan(1, 2), 'amplitude', nan(1, 2), 'snr', nan(1, 2), 'itc', nan(1, 2), ...
        'phase', nan(1, 2), 'coherence', nan(1, 2), 'phaselag', nan(1, 2), ...
        'band', [8 12], 'inducedPower', [2 1]);
    options = struct('rows', {{struct('label', 'alpha', 'freq', 'iaf-2 .. iaf+2', 'channels', '{O1 Oz O2}')}});
    EEG = struct('bindesc', struct('index', {1, 2}, 'label', {'Closed', 'Open'}, 'trials', {1, 2}), ...
        'spectralMeasures', {{band}}, 'srate', 250);
    EEG.etc.alz.spectralMeasure = struct('options', options, 'peaks', peaks);
    e = struct('subject', subject, 'datasetType', datasetType, 'group', '', 'person', subject, ...
        'session', '', 'EEG', EEG);
end
