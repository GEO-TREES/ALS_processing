# -*- coding: utf-8 -*-
# INTRO COPIED FROM GCA code, has to be changed
#
# Processing pipeline for Airborne Laser Scanning (ALS) 
#
# Produces standardized sets of digital terrain models (DTMs), digital surface
# models (DSMs), canopy height models (CHMs). The latter include rasterizations 
# of highest returns (chm_highest.tif), Delaunay-triangulation (chm_tin.tif), 
# and a locally adaptive spikefree algorithm that provides the most robust
# representation of top canopy height (chm_lspikefree.tif). The script also
# generates ancillary rasters for data quality control (pulse density, 
# scan angle, laser penetration), and outline shapefiles with data set 
# information. The script will run through a set of directories, process 
# multiple data sets and write them back to the output directory in the same 
# structure as in the input directory.
#
#
# DEVELOPERS: 
#
#   Fabian Jörg Fischer, Tommaso Jucker, Karl Montalban, Samuel Grubinger",
#
# ADDITIONAL CONTRIBUTORS TO DEVELOPMENT:",
#
#   Toby Jackson, Greg Vincent, Becky Morgan, Nicolas Labriere",
#   Andres Gonzalez-Moreno, Jerome Chave, Maxime Rejou-Mechain",
#
# CITATION:
#
#   Fischer, F. J., Jackson, T., Vincent, G., & Jucker, T. 2024.",
#   Robust characterisation of forest structure from airborne laser",
#   scanning — A systematic assessment and sample workflow for ecologists.",
#   Methods in Ecology and Evolution. https://doi.org/10.1111/2041-210"
#
# GENERAL TIPS FOR PROCESSING:
#
# 1. A metadata file (_metadata.csv) should be provided: this file will be used 
# to update information that can not be directly extracted from the scan. Key 
# information is: data citation/website/contact + coordinate reference system
# (EPSG code) + temporal acquisition range (minimum and maximum date). An 
# example is provided with the test data.
#
# 2. The folder structure in which las/laz files are stored should reflect 
# the structure of the underlying acquisitions, i.e., a folder should only 
# contain las/laz files that have been acquired at the same site and during the 
# same time period and in the same coordinate system. The pipeline will separate
# spatially distinct geo-units, but not check temporal ranges.
#
# 3. None of the data files (laz/las) should have path lengths > 260 characters, 
# particularly when using multiple nested folders. Oddly, copy operations will 
# fail on Windows when this limit is exceeded, and there does not seem to be an 
# easy work-around.
#
# 4. The temporary folder (tmpdir) where data are processed should never be on a 
# synchronized drive or external hard drive, otherwise processing might be slow
#
# 5. When multi-processing, the maximum number of cores should be determined by 
# the number of physical cores, not logical ones. The script will check this and
# throw a warning if not true. However, this warning can be safely ignored in 
# some cases where (virtual machines, cloud processing)
#
#
#
# FOR MORE INFORMATION check _INFO_ files produced at the end of processing and
# the reference publication cited above.

# %%%%%%%%%%%%%%%%%%#
# #### 1. Setup #####
# %%%%%%%%%%%%%%%%%%#
# use up-to-date versions of R version, R packages and LAStools! 
# update.packages()

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# temporary fix to install lasR 0.23 to fix segfault error
local({
  min_version <- "0.23.0"
  lib <- path.expand(file.path("~/R/lasr-lib", as.character(getRversion())))
  src <- path.expand("~/R/src")
  for (d in c(lib, src)) dir.create(d, recursive = TRUE, showWarnings = FALSE)
  
  works <- function() tryCatch({
    stopifnot(packageVersion("lasR", lib.loc = lib) >= min_version)
    loadNamespace("lasR", lib.loc = lib)
    TRUE
  }, error = function(e) { message(conditionMessage(e)); FALSE })
  
  if (!works()) {
    tarball <- file.path(src, paste0("lasR_", min_version, ".tar.gz"))
    if (!file.exists(tarball)) {
      got <- download.packages("lasR", destdir = src, type = "source",
                               repos = "https://r-lidar.r-universe.dev")
      tarball <- got[1, 2]
    }
    # no conda, no startup profiles
    status <- system2("env", c(
      "-i", paste0("HOME=", shQuote(path.expand("~"))),
      "PATH=/usr/local/bin:/usr/bin:/bin",
      "R_PROFILE=/dev/null", "R_PROFILE_USER=/dev/null",
      "R_ENVIRON=/dev/null", "R_ENVIRON_USER=/dev/null",
      paste0("R_LIBS=", shQuote(paste(.libPaths(), collapse = ":"))),
      shQuote(file.path(R.home("bin"), "R")), "CMD", "INSTALL",
      "-l", shQuote(lib), shQuote(tarball)))
    if (status != 0 || !works()) stop("lasR build or load failed, see messages above.")
  }
  
  .libPaths(c(lib, .libPaths()))
  Sys.setenv(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
})

library(lasR)
message("Using lasR ", packageVersion("lasR"))
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# set working directory
this_file = grep("^--file=", commandArgs(), value = TRUE)
this_file = gsub("^--file=", "", this_file)
if (length(this_file) == 0) this_file = unlist(lapply(sys.frames(), `[[`, "ofile"))
if (length(this_file) == 0 && requireNamespace("rstudioapi", quietly = TRUE) && rstudioapi::isAvailable()) {
  this_file = rstudioapi::getSourceEditorContext()$path
}

if (length(this_file) > 0 && nzchar(this_file[1])) {
  setwd(dirname(this_file[1]))
}

# load helper function
file_helperfunctions = "./ALS_processing_functions_als2canopy.R"
source(file_helperfunctions)

geotrees_helperfunctions = "./ALS_processing_functions_geotrees.R"
source(geotrees_helperfunctions)

system(paste("taskset -cp", Sys.getpid()))

#%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%#
##### 2. Processing parameters (fixed tile size) #####
#%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%#
# standard processing script, using a fixed tile size
name_job = "TEST"
type_file = "laz"

# ### Misiones
# dir_dataset = "/home/jovyan/my-team-buckets/nasa-maap-geotrees/Misiones/ALS/Airplane_2025-02-05/_01_raw"
# dir_preprocessed_tiles = "/home/jovyan/ALS_output/Misiones/ALS/Airplane_2025-02-05/_02_input"
# dir_processed =  "/home/jovyan/ALS_output/Misiones/ALS/Airplane_2025-02-05/_03_output"

# ### PanamaCanal
# dir_dataset = "/home/jovyan/my-team-buckets/nasa-maap-geotrees/PanamaCanal/ALS/Helicopter_2023-05-27/_01_raw"
# dir_preprocessed_tiles = "/home/jovyan/ALS_output/PanamaCanal/ALS/Helicopter_2023-05-27/_02_input"
# dir_processed =  "/home/jovyan/ALS_output/PanamaCanal/ALS/Helicopter_2023-05-27/_03_output"

### PanamaCanal_TEST
dir_dataset = "/home/jovyan/my-team-buckets/nasa-maap-geotrees/PanamaCanal_TEST/ALS/Helicopter_2023-05-27/_01_raw/Gigante"
dir_preprocessed_tiles = "/home/jovyan/ALS_output/PanamaCanal_TEST/ALS/Helicopter_2023-05-27/_02_input/Gigante"
dir_processed =  "/home/jovyan/ALS_output/PanamaCanal_TEST/ALS/Helicopter_2023-05-27/_03_output/Gigante"

tmpdir_processing = "/tmp/geotrees"
path_lastools = ""
resolution = 1.0
n_cores = 10
size_tile = 250
size_buffer = 50 # also now sets max_edge for PTD

# Not all parameters are useful with regards to the new open source version, has to be checked

force.utm = "from_metadata"          # force reprojection of system into UTM (and meter) coordinates; necessary for all files that are registered in feet, otherwise output will be in feet
force.recompute = T  # Set to TRUE to ignore any checkpoint and reprocess everything from scratch    # force reprocessing; usually set to FALSE, useful when computation has been interrupted for external reasons (power cutofff) and needs to be restarted, because only unprocessed data subsets will be reprocessed
remove.vlr = F    # probably not necessary in most cases, but should be generally activated. The option leads to the removal of all vlrs AFTER the CRS of the first raster product is set. The CRS will be transmitted to all other raster products, so outputs will not be affected. By deactivating vlrs afterwards we prevent problems with further terra or lastools processing due to odd projection information, which sometimes causes an excess of warnings/errors (and shutdown of parallel processing) or blast2dem to fail
remove.evlr = F   # probably not necessary in most cases, but should be generally activated. The option leads to the removal of all evlrs AFTER the CRS of the first raster product is set. The CRS will be transmitted to all other raster products, so outputs will not be affected. By deactivating evlrs afterwards we prevent problems with further terra or lastools processing due to odd projection information, which sometimes causes an excess of warnings/errors (and shutdown of parallel processing) or blast2dem to fail
use.blast2dem = T # should be activated by default as it improves (or makes possible) TIN construction in very dense point clouds, but: not tested on Linux so far
type_architecture = "64" # only needed if 32bit Windows should be forced; 32 can be a bit more permissive, particularly for blast2dem
by_folder = TRUE # Replicate nested folder structure within dir_dataset if TRUE. If FALSE, process all .las/.laz files recursively
find_clusters = FALSE   # TRUE: split disconnected point cloud groups into part_N folders

# COMMENTED OUT BECAUSE CRASHING (empty chunks?)
subsample_voxel_size = .2  # Voxel subsample single returns, NULL if no subsampling needed

# points to filter when reading _02_input
params_filter_read = "-drop_withheld -drop_duplicates -drop_return 0 -drop_number_of_returns 0
                     -drop_xyz 622000 1002000 -200 632000 1016000 23
                     -drop_xyz 660121 994534 106 660183 994597 300
                     -drop_xyz 660165 994546 57 660171 994549 300
                     -drop_xyz 612590 1026079 186 612639 1026136 220
                     -drop_xyz 612627 1026089 155 612630 1026093 220
                     -drop_xyz 626337 1010752 35 626396 1010807 300
                     -drop_xyz 627902 1014512 23 628076 1014658 300 
                     -drop_xyz 628318 1014375 23 628458 1014375 300 
                     -drop_xyz 624411 1014834 23 624725 1014936 300 
                     -drop_xyz 629754 1013106 23 630044 1013366 300" # ships

params_noise = list(
  classify_noise = TRUE,
  overwrite = FALSE,
  adaptive = TRUE, # If FALSE, the user needs to set sor and/or parameters
  sor = list("k" = 8, "m" = 6),
  ivf = list("res" = 5, "n" = 6L)
)

params_ground = list(
  classify_ground = TRUE, # CORRECT classify_GROUND !
  overwrite = TRUE,
  ptd = list("res" = 25, # lastools -- step: 25 
             "angle" = 25, # 25
             "distance" = 3, # 3  
             "filter" = drop_noise(),
             "spacing" = 0.25) # 0.25
)

system(paste("taskset -cp", Sys.getpid()))

results = process.dataset(
  name_job = name_job
  , type_file = type_file
  , dir_dataset = dir_dataset
  , dir_preprocessed_tiles = dir_preprocessed_tiles
  , dir_processed = dir_processed
  , tmpdir_processing = tmpdir_processing
  , path_lastools = path_lastools
  , resolution = resolution
  , n_cores = n_cores
  , size_tile = size_tile
  , size_buffer = size_buffer
  , force.utm = force.utm
  , remove.vlr = remove.vlr
  , remove.evlr = remove.evlr
  , type_architecture = type_architecture
  , use.blast2dem = use.blast2dem
  , cleanup = T
  , retile = T
  , by_folder = by_folder
  , find_clusters = find_clusters
  , params_filter_read = params_filter_read
  , params_noise = params_noise
  , params_ground = params_ground
  , subsample_voxel_size = subsample_voxel_size
  , patterns_skip = c() # skipping the processing of some folders
)

# #%%%%%%%%%%%%%%%%%%#
# ##### 1. Setup #####
# #%%%%%%%%%%%%%%%%%%#
# # use up-to-date versions of R version, R packages and LAStools! 
# # update.packages()
#
# # # set working directory
# this_file = grep("^--file=", commandArgs(), value = TRUE)
# this_file = gsub("^--file=", "", this_file)
# if(length(this_file) == 0) this_file = rstudioapi::getSourceEditorContext()$path
# path = dirname(this_file)
# setwd(path)
#
# # load helper function
# file_helperfunctions = "./ALS_processing_helperfunctions.R"
# source(file_helperfunctions)
#
# #%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%#
# ##### 2. Processing parameters (fixed tile size) #####
# #%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%#
# # standard processing script, using a fixed tile size
# name_job = "gca"
# type_file = "laz"
# dir_dataset = "/mnt/ecodata/LiDAR_fromRawToProc/Africa_CAfrica_CG_AMAP_PPloton_Loundoungou2025/01_raw/"
# dir_processed =  "/home/karl/work/dev/ALS_processing_GCA/03_processed_Loundoungou06112026"
# tmpdir_processing = "/home/karl/work/data/tmp/GCA_open_Loundoungou06112026"
# path_lastools = ""
# resolution = 1.0
# n_cores = 10
# size_tile = 100
# size_buffer = 25
#
# # Not all parameters are useful with regards to the new open source version, has to be checked
#
# force.utm = "from_metadata"          # force reprojection of system into UTM (and meter) coordinates; necessary for all files that are registered in feet, otherwise output will be in feet
# force.recompute = T  # Set to TRUE to ignore any checkpoint and reprocess everything from scratch    # force reprocessing; usually set to FALSE, useful when computation has been interrupted for external reasons (power cutofff) and needs to be restarted, because only unprocessed data subsets will be reprocessed
# remove.vlr = F    # probably not necessary in most cases, but should be generally activated. The option leads to the removal of all vlrs AFTER the CRS of the first raster product is set. The CRS will be transmitted to all other raster products, so outputs will not be affected. By deactivating vlrs afterwards we prevent problems with further terra or lastools processing due to odd projection information, which sometimes causes an excess of warnings/errors (and shutdown of parallel processing) or blast2dem to fail
# remove.evlr = F   # probably not necessary in most cases, but should be generally activated. The option leads to the removal of all evlrs AFTER the CRS of the first raster product is set. The CRS will be transmitted to all other raster products, so outputs will not be affected. By deactivating evlrs afterwards we prevent problems with further terra or lastools processing due to odd projection information, which sometimes causes an excess of warnings/errors (and shutdown of parallel processing) or blast2dem to fail
# use.blast2dem = T # should be activated by default as it improves (or makes possible) TIN construction in very dense point clouds, but: not tested on Linux so far
# type_architecture = "64" # only needed if 32bit Windows should be forced; 32 can be a bit more permissive, particularly for blast2dem
#
# system(paste("taskset -cp", Sys.getpid()))
#
# results = process.dataset(
#   name_job = name_job
#   , type_file = type_file
#   , dir_dataset = dir_dataset
#   , dir_processed = dir_processed
#   , tmpdir_processing = tmpdir_processing
#   , path_lastools = path_lastools
#   , resolution = resolution
#   , n_cores = n_cores
#   , size_tile = size_tile
#   , size_buffer = size_buffer
#   , force.utm = force.utm
#   , remove.vlr = remove.vlr
#   , remove.evlr = remove.evlr
#   , type_architecture = type_architecture
#   , use.blast2dem = use.blast2dem
#   , patterns_skip = c() # skipping the processing of some folders
#   , cleanup = T
#   , retile = T
# )
#
#
# # # other parameters
# # metadata = NULL
# # cleanup = T
# # nbclusters_forced = NULL
# # remove.buffer = F
# # factor_rescale = NULL
# # path_output_lazclean = ""
# # path_output_laznorm = ""
# # types_dsm = c("tin","lspikefree")
# # params_dsmadaptive = data.table(multi = 3.1, slope = 1.75, offset = 2.1) # do not modify, this is calibrated for maximum robustness
# # resolution_sumstatspc = NULL
# # add.timestamp = F
# # estimate.laserpenetration = F
# # type_os = "automatic"
# # by_file = F
# # perturbation_max = 0.1 # do not modify
# # timeout_lspikefree_max = 600 # do not modify
# # overwrite.crs = F
# # is.stdtime = NA
# # height_lim = 125
# # angle_lim = NULL
# # class_rm = c()
# # exclass_rm = c()
# # force.type_point = NULL
# # logfile = ""
# # patterns_skip = c()
# # print.summary_job = F
# # 


