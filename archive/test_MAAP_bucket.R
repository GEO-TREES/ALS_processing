
# temporary fix for Rstudio
Sys.setenv(
  R_LIBS_USER = "/srv/rlibs",
  R_LIBS_SITE = "/opt/R/4.5.1/lib/R/site-library"
)
.libPaths(c(Sys.getenv("R_LIBS_USER"), Sys.getenv("R_LIBS_SITE"), "/opt/R/4.5.1/lib/R/library"))


# install.packages("lidR", dependencies = TRUE)
# install.packages("future")
# install.packages("tidyterra")
# install.packages("concaveman")
# install.packages("MultiscaleDTM")
# install.packages("paws")

# load the required packages
library(tidyverse)
library(future)
library(sf)
library(concaveman)
# library(paws)
library(MultiscaleDTM)
library(lidR)
library(lasR)
library(terra)
library(tidyterra)
# library(rlas)

# load the GEO-TREES ALS helper functions
source("./ALS_processing/ALS_processing_functions.R")

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# DIRECTORY STRUCTURE: user-defined dataset name, input and output directories

# dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/

# site: The location of a dataset, at the scale for which ALS can be acquired, and a single model for contiguous forest could reasonably be fitted.
site = "Mpala"
# type: the dataset type; ALS, TLS, or plot data.
type = "ALS"
# platform: the aircraft; Airplane, Helicopter, DroneMultiRotor, or DroneFixedWing.
platform = "Airplane"
# date: The date of the acquisition in yyyymmdd format; if acquired over multiple days, the last day.
date = "2025-02-23"
# subsite: For sites covering spatially disjunct data acquisitions, the name of the area of spatially continuous data.
subsites = c("Mpala")

# dir_input: The location of the input LAS or LAZ files to be processed. For AWS buckets, this is an s3 path. 
dir_input = paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_02_input")

# base pathname for the output directory
dir_output = paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_03_output") 

# dir_output_sync: A directory for long-term storage of outputs, the geo-trees bucket on MAAP. For AWS buckets, this is an s3 path. 
dir_output_sync = paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_03_output")


# PROCESSING OPTIONS: user-defined options for automatic processing ------------

# option, the number of cores to run in parallel processing
opt_cores = 12
# option, whether to write the normalized points (the main files will contain height-above-ground as a separate attribute)
opt_normalized = TRUE
# option, the name of the scan angle column to use, sometimes ScanAngle, sometimes ScanAngleRank
opt_scan = "ScanAngleRank"
# option, the 'angle' parameter for the PTD algorithm; 
# 20 for gentle or flat terrain, 30 for moderate terrain, 40 for extremely steep terrain
opt_slope = 25
# the resolution for fine-scale raster products, usually 1 m
opt_res = 1
# # option, specify whether running s3 paths on MAAP (TRUE), or running on a local machine (FALSE)
# opt_s3 = FALSE
# option, whether to overwrite output files in dir_output
opt_overwrite = TRUE
# option, the chunk size, in m
opt_chunk = 250
# option, raster resolution for biomass mapping; 50 & 100 for high biomass systems
opt_resos = c(50, 100)
# option, the attributes to read in
opt_attributes = "xyzitanrcwp"
# # option, the attributes to read in
# opt_filter = "-thin_with_voxel .1"
# set the coordinate reference system for the site
CRS_site = 32637
# an exisiting reference DTM, if ground points should be classified from a previous terrain classification
DTM_reference = NULL #"../ALS_output/PanamaCanal/ALS/Helicopter_20230526/SantaRita/output/_02_DTM_raster/dtm.tif"

# SUBDIRECTORIES ###############################################################
# create subdirectories for pipeline outputs

# run stage 1 for each subsite
for (x in seq_along(subsites)) {
  
  subsite = subsites[x]
  
  # list of directories to create
  # these can be renamed; as long as they are in this order, the pipeline should run using this list of pathnames
  dir_output_list = c(
    paste0(dir_output, "/", subsite, "/_L1"),
    paste0(dir_output, "/", subsite, "/_L2"),
    paste0(dir_output, "/", subsite, "/_L3"),
    paste0(dir_output, "/", subsite, "/custom"),
    #
    paste0(dir_output, "/", subsite, "/_L1/tiles"),
    paste0(dir_output, "/", subsite, "/_L1/plots"),
    paste0(dir_output, "/", subsite, "/_L1/quadrats"),
    paste0(dir_output, "/", subsite, "/custom/GCA"),
    paste0(dir_output, "/", subsite, "/custom/canopy"),
    paste0(dir_output, "/", subsite, "/custom/terrain")
  ) 
  
  # make the subdirectories if they don't exist
  for (i in seq_along(dir_output_list)) {
    
    dir_path = dir_output_list[i]
    
    ifelse(!dir.exists(file.path(dir_path)),
           dir.create(file.path(dir_path), recursive = TRUE), 
           FALSE)
    
  }
}


################################################################################
# function to count the number of points or pulses in the bottom quarter or half of voxel space
metrics_scan_quality = function(z = Z, 
                                a = ScanAngle, 
                                rn = ReturnNumber, 
                                nr = NumberOfReturns, 
                                #Classification, 
                                quantiles = c(.25, .5, .75, 1), 
                                res = 5) {
  
  # define all variables as NA to start
  a_min = NA_real_
  a_max = NA_real_
  a_mean = NA_real_
  a_median = NA_real_
  a_iqr = NA_real_
  density_points = NA_real_
  density_1st = NA_real_
  # density_ground = NA_real_
  # density_vox_q25 = NA_real_
  # density_vox_q50 = NA_real_
  # density_vox_q75 = NA_real_
  p_1st = NA_real_
  p_single = NA_real_
  p_intermediate = NA_real_
  # p_ground = NA_real_
  
  a = as.numeric(a)
  a = a[rn > 0 & nr > 0 & rn <= nr & !is.na(a) & is.finite(a)]
  
  # if there are scan angle values, compute scan angle metrics
  if (length(a) > 0) {
    
    # absolute scan angle
    a_abs = abs(as.numeric(a))
    
    # descriptive statistics of scan angle
    a_min = min(a_abs)
    a_max = max(a_abs)
    a_mean = mean(a_abs)
    a_median = median(a_abs)
    a_iqr = IQR(a_abs)
  }
  
  # area of each grid cell in meters (res squared)
  res_area = res * res
  
  # retain only valid returns
  z = z[rn > 0 & nr > 0 & rn <= nr]
  
  # if there are valid z values
  if (length(z) > 0) {
    
    # the number of points
    n_points = length(z)
    n_1st = length(z[rn == 1])
    # n_ground = length(z[Classification %in% c(2, 9)])
    
    # the proportion of 1st, single, and intermediate returns
    p_1st = (n_1st / n_points) * 100
    p_single = (length(z[nr == 1]) / n_points) * 100 
    p_intermediate = (length(z[rn > 1 & rn < nr]) / n_points) * 100
    # proportion of points classified as ground or water (classes 2 and 
    # p_ground = (n_ground / n_points) * 100 
    
    # # density of points
    # density_points = n_points / res_area
    # # density of pulses (1st returns) 
    # density_1st = n_1st / res_area
    # # density of ground retruns
    # # density_ground = n_ground / res_area
    
    # assign all values to a vertical bin (voxel), starting from the maximum value
    z_integers = ceiling(z)
    
    # drop voxels containing only a single point
    z_integers_duplicated = z_integers[duplicated(z_integers)]
    
    # vector of vertical bins
    z_unique = unique(z_integers_duplicated)
  }
  
  # # if there are less than 4 vertical bins, don't compute quartiles
  # if (length(z_unique) >= 4) {
  # 
  #     # quartiles of the vertical bins
  #     z_quantiles = quantile(z_unique, quantiles)
  #     
  #     # counts below quartiles, number of points in bottom quarter, bottom half, bottom three quarters of voxel
  #     density_vox_q25 = length(z[z < z_quantiles[1]]) / res_area
  #     density_vox_q50 = length(z[z < z_quantiles[2]]) / res_area
  #     density_vox_q75 = length(z[z < z_quantiles[3]]) / res_area
  # }
  
  return(list(a_min = a_min,
              a_max = a_max,
              a_mean = a_mean,
              a_median = a_median,
              a_iqr = a_iqr, 
              n_points = n_points,
              n_1st = n_1st,
              # density_ground = density_ground,
              # density_vox_q25 = density_vox_q25,
              # density_vox_q50 = density_vox_q50,
              # density_vox_q75 = density_vox_q75,
              p_1st = p_1st,
              p_single = p_single,
              p_intermediate = p_intermediate#,
              # p_ground = p_ground
  ))
  
}


################################################################################

# # write LAX files if they don't exist
exec(write_lax(), on = paste0(dir_input, "/", subsite))

# read in the input files as a LAScatalog
CTG = suppressMessages(lidR::readLAScatalog(paste0(dir_input, "/", subsite)))
# drop empty chunks
CTG = CTG[CTG$Number.of.point.records > 0]
# set the coordinate reference system
lidR::st_crs(CTG) = CRS_site

# set the chunk size to something memory safe
opt_chunk_size(CTG) = opt_chunk
opt_chunk_buffer(CTG) = opt_res
opt_select(CTG) = "xyzanr"

# run in parallel
plan(multisession, workers = opt_cores)

# generate the metrics for each subset of points
m = suppressWarnings(
  lidR::grid_metrics(CTG, 
                     ~metrics_scan_quality(z = Z, 
                                           a = get(opt_scan), 
                                           rn = ReturnNumber, 
                                           nr = NumberOfReturns, 
                                           #Classification = Classification, 
                                           res = opt_res), 
                     res = opt_res)
) |> 
  # convert to a spatraster; grid_metrics returns a rasterstack from the raster package; names won't be written correctly to TIF format
  terra::rast()

# define a circular window with a 15 m radius
window = terra::focalMat(m, 
                         d = 15, 
                         type = "circle", 
                         fillNA = TRUE)

d = m %>% 
  tidyterra::select(n_1st, n_points) %>% 
  terra::ifel(is.na(.), 0, .) %>% 
  terra::focal(w = window, 
               fun = "sum", 
               na.policy = "omit", 
               na.rm = TRUE,
               fillvalue = 0) %>% 
  tidyterra::rename("d_1st" = "n_1st",
                    "d_points" = "n_points") 

quality_scan = c(m, d)

# save the metrics
terra::writeRaster(quality_scan, filename = paste0(dir_output_list[2], "/quality_scan.tif"),
                   overwrite = TRUE)