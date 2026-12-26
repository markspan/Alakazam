# The violin distribution layer every per-channel plot below uses. FILL,
# when given, is a literal colour for a single-distribution plot; omitted
# (NULL) so the violin instead inherits the plot's own colour/fill
# aesthetic (e.g. aes(colour = group, fill = group)) for a multi-group plot.
# A RAINCLOUD, not a bare violin. The violin used to sit directly
# behind the individual points, so the density and the observations
# that produced it obscured each other and neither could be read. Here
# the density and a narrow box are nudged aside, leaving the points
# clear: distribution, quartiles and raw data at once, which is what
# lets a reader see bimodality or a single subject carrying an effect.
violin_layers <- function(fill = NULL, nudge = 0.17) {
  shape <- list(alpha = 0.15, trim = FALSE, linewidth = 0.4, width = 0.5,
                position = position_nudge(x = nudge))
  box <- list(alpha = 0.25, width = 0.09, outlier.shape = NA, linewidth = 0.4,
              position = position_nudge(x = nudge))
  if (!is.null(fill)) {
    shape <- c(shape, list(fill = fill, colour = fill))
    box <- c(box, list(fill = fill, colour = fill))
  }
  list(do.call(geom_violin, shape), do.call(geom_boxplot, box))
}

