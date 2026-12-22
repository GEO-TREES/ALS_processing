# -*- coding: utf-8 -*-
#
# STAGE 3: derived metrics (L3 products)
#
# Run AFTER STAGE_1_processing.R has finished. The script takes the L1 and L2
# products written by STAGE_1 and produces the L3 products, written to the 
# locations defined by make.paths(format = "geotrees"):
#
#   _L3/metrics_canopy_{name}_{res}m.tif  canopy metrics, one file per source: chm (CHM raster) 
#                                    and las (L1 point clouds), the same 23 metrics each;
#                                    if name is "", the file is metrics_canopy_{res}m.tif
#   _L3/outline_{name}_{res}m.gpkg   outline of pixels with < 1 % masked area (if write_outline = TRUE)
#   _L3/terrain_5m.tif               terrain variables at 5 m
#   _L3/metrics_terrain_{res}m.tif   terrain metrics aggregated to {res}
#
# Required inputs (from STAGE_1):
#   _L1/tiles/                       processed point clouds with HAG
#   _L2/chm_lspikefree.tif
#   _L2/masks.tif                    (layer mask_combined)
#   _L2/dtm.tif

#-------------------------------------------------------------------------------
# SET UP
#-------------------------------------------------------------------------------
this_file = grep("^--file=", commandArgs(), value = TRUE)
this_file = gsub("^--file=", "", this_file)
if (length(this_file) == 0) this_file = unlist(lapply(sys.frames(), `[[`, "ofile"))
if (length(this_file) == 0 && requireNamespace("rstudioapi", quietly = TRUE) &&
    rstudioapi::isAvailable()) {
  this_file = rstudioapi::getSourceEditorContext()$path
}
if (length(this_file) > 0 && nzchar(this_file[1])) setwd(dirname(this_file[1]))

# helper functions (same files as in STAGE_1)
source("./ALS_processing_functions_als2canopy.R")   # make.paths() + packages
source("./ALS_processing_functions_geotrees.R")     # f.canopy(), f.terrain()
library(magrittr)    # %>% used inside f.canopy()
library(tidyterra)   # used inside f.canopy() and f.terrain()

#-------------------------------------------------------------------------------
# PARAMETERS
#-------------------------------------------------------------------------------
# folder with the STAGE_1 outputs (dir_processed in STAGE_1_processing.R)
dir_processed = "/home/jovyan/ALS_output/PanamaCanal_TEST/ALS/Helicopter_2023-05-27/_03_output"
n_cores = 10         # no more than the number of physical cores
opt_resos = c(50, 100)   # resolutions of the L3 products (m)
res_terrain = 5          # resolution of terrain_5m.tif (m)
z0 = 0                   # canopy threshold (m): CHM values and points above z0 are used for the metrics
modes = c("chm"#, "las"
          )  # sources of the canopy metrics; each is a separate run of f.canopy and a separate file
name = c(chm = ""#, las = "las"
         )         # names of the output files: metrics_canopy_{name}_{res}m.tif ("" = no name)
suffix = c(chm = "_chm", las = "_vox")   # suffixes added to the metric (layer) names, e.g., zq99_chm
write_outline = TRUE     # FALSE to skip the outline of the usable pixels

#-------------------------------------------------------------------------------
# FIND STAGE_1 OUTPUT FOLDERS
#-------------------------------------------------------------------------------
# STAGE_1 writes to dir_processed directly, or to subfolders when the dataset 
# has several clusters or by_folder = TRUE. Process every folder that holds an 
# _L2/chm_lspikefree.tif.
files_chm = list.files(dir_processed, 
                       pattern = "^chm_lspikefree\\.tif$", 
                       recursive = TRUE, 
                       full.names = TRUE)
files_chm = files_chm[basename(dirname(files_chm)) == "_L2"]
dirs_output = dirname(dirname(files_chm))

if(length(dirs_output) == 0) {
  stop("No STAGE_1 outputs (_L2/chm_lspikefree.tif) found in ", dir_processed)
}
cat("Found", length(dirs_output), "output folder(s) to process\n")

#-------------------------------------------------------------------------------
# AGGREGATED METRICS RASTERS
#-------------------------------------------------------------------------------
for(path_output in dirs_output) {
  
  cat("\nProduce derived metrics raster layers:", path_output, "\n")
  
  paths = make.paths(path_input = path_output,   # not used by the geotrees format
                     path_output = path_output, 
                     format = "geotrees")
  
  # check that all inputs exist
  inputs = c(paths$path_chm_lspikefree, paths$path_masks, paths$path_dtm)
  missing = inputs[!file.exists(inputs)]
  if(length(missing) > 0 | !dir.exists(paths$path_L1_tiles)) {
    warning("Skipping ", path_output, ": missing ", 
            paste(c(missing, 
                    if(!dir.exists(paths$path_L1_tiles)) paths$path_L1_tiles), 
                  collapse = ", "))
    next
  }
  
  if(!dir.exists(paths$path_L3)) dir.create(paths$path_L3, recursive = TRUE)
  
  tryCatch({
    
    # canopy metrics + outlines of usable pixels: one run per source, one set of metrics per run
    for (mode in modes) {
      f.canopy(mode = mode,
               path_L3 = paths$path_L3,
               path_masks = paths$path_masks,
               path_chm = paths$path_chm_lspikefree,
               path_las = paths$path_L1_tiles,   # only used in mode "las"
               opt_cores = n_cores,
               opt_resos = opt_resos,
               z0 = z0,
               suffix = suffix[[mode]],
               name = name[[mode]],
               write_outline = write_outline)
    }
    
    # terrain variables + terrain metrics (needs the canopy metrics rasters)
    f.terrain(res_grid = res_terrain,
              path_terrain = paths$path_terrain,
              path_dtm = paths$path_dtm,
              path_L3 = paths$path_L3,
              opt_resos = opt_resos)
    
  }, error = function(e) {
    message("ERROR in ", path_output, ": ", conditionMessage(e))
    writeLines(conditionMessage(e), 
               con = file.path(path_output, "_ERROR_stage3.txt"))
  })
}

cat("\nSTAGE 3 finished\n")