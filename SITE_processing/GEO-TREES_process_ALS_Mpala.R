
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

################################################################################
# if _02_input is empty, copy the correct files over from _01_raw,
# using lasR to tile and write as COPC
# this step is completely user controlled

# if (!(file.exists(dir_input))) {
# 
#   # unlink(file.path(paste0(dir_input, "/Mpala")), recursive = TRUE)
#   
#   # create _02_output
#   dir.create(paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_02_input/Mpala"), recursive = TRUE)
#   
#   # PIPELINE = lasR::reader_las() +
#   # 
#   #   # write the point clouds to COPC
#   #   lasR::write_copc(ofile = paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_02_input/Mpala/*.copc.laz"))
#   # 
#   # 
#   
# 
#   
#   CTG = lidR::readALScatalog(paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_01_raw"))
#   CTG@output_options$drivers$LAS$param = list(index = TRUE)
#   lidR::opt_chunk_size(CTG) = 250
#   lidR::opt_output_files(CTG) = paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_02_input/Mpala/Mpala_{XLEFT}_{YBOTTOM}")
#   opt_laz_compression(CTG) = TRUE
#   
#   lidR::catalog_retile(CTG)
#   
#   # exec(PIPELINE,
#   #      on = paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_01_raw"),
#   #      with = list(progress = TRUE, chunk = 250))
# 
# }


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


# STAGE 1 ######################################################################

# run stage 1 for each subsite
for (x in seq_along(subsites)) {
  
  subsite = subsites[x]
  
  source("./ALS_processing/GEO-TREES_process_STAGE_1.R")
}


# STAGE 2 ######################################################################

source("./ALS_processing/GEO-TREES_process_STAGE_2.R")

# COPY outputs MAAP ############################################################

# # MAAP: copy the outputs to permanent storage in S3 buckets
# 
# if (opt_overwrite == TRUE) {
#   
#   # ---
#   # first, clear the contents of dir_output
#   # get object list from s3
#   s3 = paws::s3(region = "us-west-2")
#   # the s3 bucket where the user directories are
#   bucket = "maap-ops-workspace"
#   # identify the files within dir_output
#   s3_response = s3$list_objects_v2(Bucket = bucket, Prefix = dir_output)
#   
#   # the s3 paths from the bucket output
#   shared_objects = sapply(s3_response$Contents, function(s3_object) s3_object$Key)
#   
#   # a function to delete s3 files to a directory
#   delete = function(client, item) {
#     # Construct the new key in the destination folder, by replacing dir_input with dir_input_tmp
#     destination_key = sub(dir_input, dir_input_tmp, item)
#     # download the file
#     client$delete_object(Bucket = bucket, Key = item)
#     return(destination_key)
#   }
#   
#   # delete all files
#   catch = lapply(shared_objects, delete, client=s3)
#   
#   # ---
#   # copy the outputs of each folder to their storage destination in an S3 bucket
#   
#   for (i in seq_along(dir_output_list)) {
#     
#     folder = dir_output_list[i]
#     files = list.files(folder, recursive = TRUE, full.names = TRUE)
#     # do not copy .lax files
#     files = files[stringr::str_detect(files, ".lax", negate = TRUE)]
#     
#     print(files)
#     # copy each file in the output to the destination bucket
#     for (j in seq_along(files)) {
#       # Upload file to s3
#       s3$put_object(
#         # local path to a file
#         Body = files[i],
#         Bucket = bucket,
#         # desitination in s3 bucket
#         Key = sub(paste0(dir_output_root, "output"), dir_output, files[j])
#       )
#     }
#   }
# }


# COPY outputs MOUNT ###########################################################
# copy the outputs to the geo-trees bucket

if (opt_overwrite == TRUE) {
  
  # delete the synced output folder
  unlink(dir_output_sync, recursive = TRUE)
  
  file.copy(from = dir_output,
            # drop the last folder level from the string to prevent incorrect nesting
            # (Sam doesn't know why this nesting gets moved up a level)
            to = str_remove(dir_output_sync, "/[^/]+$"),
            recursive = TRUE,
            overwrite = TRUE)
}

################################################################################


# 
# # make the subdirectories if they don't exist
# for (i in seq_along(dir_output_list)) {
#   
#   dir_path = stringr::str_replace(
#     dir_output_list[i],
#     dir_output,
#     dir_output_sync)
#   
#   ifelse(!dir.exists(file.path(dir_path)),
#          dir.create(file.path(dir_path), recursive = TRUE), 
#          FALSE)
#   
# }
# 
# f = list.files(dir_output, recursive = TRUE, full.names = FALSE)

# f_sync = stringr::str_replace(
#   f,
#   dir_output,
#   dir_output_sync)