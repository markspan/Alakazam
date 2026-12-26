function block = descriptiveSection(windowLabel, measureType, binLabel)
%DESCRIPTIVESECTION  Exactly one ordinary bin: nothing to compare, so just
%   a descriptive-statistics table and a plot, both clustered ACROSS every
%   channel in this window/measure block rather than repeated once per
%   channel: one table with a Channel column is easier to scan than a
%   subsection for each of 32 channels. No test here (nothing to compare), so
%   there is nothing that can fail per-channel the way a statistical test can
%   -- the channel grouping is one vectorised summarise(), not a loop with its
%   own tryCatch.
    lines = ReportDoc.template('descriptive-section.qmd');
    text = strjoin(lines, newline);
    text = strrep(text, '__CHUNKLABEL__', ReportSections.chunkLabel('desc', windowLabel, measureType));
    text = strrep(text, '__YLABEL__', ReportSections.yAxisLabel(measureType));
    text = strrep(text, '__BLOCKMATCHDIAGNOSTIC__', ReportSections.blockMatchDiagnosticText());
    block = ReportSections.fillCommonTokens(text, windowLabel, measureType, binLabel, '');
end
