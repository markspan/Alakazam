function lines = apaHelpers()
%APAHELPERS  The shared R helpers every Alakazam report defines: the APA
%   formatters apa_p, apa_num and apa_gt, and the figure look (alz_theme,
%   alz_theme_map and the palette), as R source lines.
%
%   ONE COPY FOR EVERY REPORT. Copies in each generator would drift apart
%   without a sign: with apa_gt rounding to three places in one report and to
%   two in another, the same table reads differently depending on which was
%   opened.
%
%   THREE DECIMALS is the settled figure, in every report.
%
%   Not shared here: apa_bf (Bayes factors) and violin_layers, which only
%   the statistical report uses, and which it still defines itself. A
%   helper used once belongs where it is used.
%
%   ONE THEME, FOR THE SAME REASON, so figures a page apart in one document
%   have the same axis weights, type sizes and colours for the same roles.
%
%   TWO THEMES, NOT ONE, because a grid helps a line plot and hurts a
%   heatmap: alz_theme for data plots, alz_theme_map for rasters and
%   topographies, differing only in the panel grid and the legend.
%
%   THE R ITSELF IS rscripts/apa-helpers.R, read and inlined here: it is a
%   library of R functions with nothing for MATLAB to decide, so it belongs
%   in a file an R editor understands rather than in string literals. See
%   ReportDoc.template for why the R is inlined rather than sourced.
%
%   See also REPORTDOC.TEMPLATE, REPORTDOC.YAMLHEADER, REPORTDOC.PACKAGEBOOTSTRAP.
    lines = ReportDoc.template('apa-helpers.R');
end
