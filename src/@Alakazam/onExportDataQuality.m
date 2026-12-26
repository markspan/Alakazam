function onExportDataQuality(this)
%ONEXPORTDATAQUALITY  Ribbon action (Export/Report tab): assess per-subject
%   data quality across the whole workspace and write a Quarto report on it,
%   alongside the ERP/Spectral/Cluster reports.
%
%   Same "CSV export + generateXReport + renderQuartoReport +
%   persistReportNode" flow onExportMeasurements/onExportSpectral/
%   onClusterStats already use, with one difference: there is no
%   user-facing CSV to save. The two CSVs this writes are intermediate
%   inputs to the report rather than something a user would open
%   themselves (they are per-trial and per-channel diagnostics, not
%   measurements), so they go straight into the Reports folder next to the
%   .qmd, and there is no uiputfile step at all.
%
%   See also COLLECTDATAQUALITYENTRIES, DATAQUALITYMETRICS,
%   EXPORTDATAQUALITYCSVS, GENERATEDATAQUALITYREPORT.
    % Which analysis, asked before anything is loaded: a recording averaged
    % in two ways would otherwise be described twice, as two subjects.
    averages = this.subjectAverageFiles();
    [keep, cancelled] = this.chooseAnalysisBranches(averages, 'average');
    if cancelled
        return;
    end

    % Held for the WHOLE operation, not just the gathering step: rendering
    % the .qmd shells out to quarto and R, which is by far the slowest
    % phase here (and on a first run installs R packages, taking a minute
    % or more). Dropping the indicator before it left that entire stretch
    % with no feedback at all, which reads as the app having hung.
    [restoreBusy, setBusy] = beginBusy(this.MainFigure, 'Assessing data quality...');
    [entries, leftOut] = this.collectDataQualityEntries(averages(keep));

    if isempty(entries)
        clear restoreBusy;   % dismiss the spinner BEFORE the dialog, not behind it
        infoDialog(['There is nothing to assess yet. A data-quality report is built from each ' ...
            'subject''s Average and the segmented data behind it, so run Average on at ' ...
            'least one segmented dataset first.' leftOutNote(leftOut)], 'Nothing to assess');
        return;
    end

    restoreDir = this.enterRepoRoot(); %#ok<NASGU>
    try
        setBusy(sprintf('Writing quality data for %d subject(s)...', numel(entries)));
        reportsDir = this.Workspace.reportsDirectory();
        if ~exist(reportsDir, 'dir')
            mkdir(reportsDir);
        end
        stamp = datetime('now');
        stampTxt = char(string(stamp, 'yyyyMMdd_HHmmss'));
        stem = fullfile(reportsDir, ['data_quality_' stampTxt]);

        [summaryCsv, trialCsv, smeCsv, provCsv, blinkCsv, veogCsv] = exportDataQualityCSVs(entries, stem);
        [~, summaryName] = fileparts(summaryCsv);
        [~, trialName]   = fileparts(trialCsv);
        [~, smeName]     = fileparts(smeCsv);
        [~, provName]    = fileparts(provCsv);
        [~, blinkName]   = fileparts(blinkCsv);
        [~, veogName]    = fileparts(veogCsv);

        % Generated before the .qmd is opened, for the same reason
        % onExportMeasurements does it in that order: opening (and so
        % truncating) the file first would leave an empty, unexplained
        % .qmd behind if generation throws.
        % THE PER-TRIAL MEASURE VALUES, when any node carries them. These are
        % a different quantity from this report's own per-trial export: that
        % one holds pre-stimulus noise per trial, this one holds the scored
        % amplitude of each trial, and only the second can decompose variance
        % into between-person and within-person parts. Best effort, like the
        % other companions: a workspace that never ran Measure on epoched
        % data simply gets a report that says so.
        measureName = '';
        try
            measureEntries = this.collectEntriesWithField('trialMeasurements');
            if ~isempty(measureEntries)
                measureCsv = [stem '_measures.csv'];
                exportTrialMeasurementsCSV(measureEntries, measureCsv);
                [~, base] = fileparts(measureCsv);
                measureName = [base '.csv'];
            end
        catch err
            measureName = '';
            leftOut{end + 1} = ['the scores of single trials: ' err.message];
        end

        qmdText = generateDataQualityReport(entries, [summaryName '.csv'], ...
            [trialName '.csv'], [smeName '.csv'], measureName, [provName '.csv'], ...
            {[blinkName '.csv'], [veogName '.csv']}, leftOut);
        qmdFile = [stem '.qmd'];
        writeQmdFile(qmdFile, qmdText, 'Alakazam:onExportDataQuality');

        % The long one: quarto shells out to R, and on a first run R
        % installs the report's own packages before it can render anything.
        setBusy('Rendering the report (quarto + R). The first run also installs R packages, which can take a minute.');
        [htmlFile, renderError] = renderQuartoReport(qmdFile);

        if ~isempty(htmlFile)
            setBusy('Adding the report to the workspace...');
            reportLabel = sprintf('Data Quality (%d subjects) - %s', ...
                numel(entries), string(stamp, 'dd-MMM-yyyy HH:mm'));
            this.persistReportNode(reportLabel, htmlFile, qmdFile);
            this.Plotter.plotCurrent();
            if ~isempty(leftOut)
                clear restoreBusy;
                infoDialog(sprintf('The report is in the Reports tree: "%s".%s', reportLabel, leftOutNote(leftOut)), ...
                    'Not everything is in the report', 'warning');
            end
        else
            clear restoreBusy;
            infoDialog(sprintf(['The data-quality report (.qmd) was written to the Reports folder but ' ...
                'could not be rendered automatically: %s\n\nRender it yourself with:\nquarto render "%s"%s'], ...
                renderError, qmdFile, leftOutNote(leftOut)), 'Report not rendered', 'warning');
        end
    catch ME
        clear restoreBusy;
        infoDialog(sprintf('I wasn''t able to build the data-quality report: %s', ME.message), ...
            'Could not generate report', 'warning');
    end
end
