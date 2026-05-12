
# temporary fix for Rstudio on the lasR NASA MAAP hub image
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

# load the GEO-TREES ALS helper functions
source("./ALS_processing/ALS_processing_functions.R")

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# DIRECTORY STRUCTURE ##########################################################
# user-defined dataset name, input and output directories

# dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/

# site: The location of a dataset, at the scale for which ALS can be acquired, and a single model for contiguous forest could reasonably be fitted.
site = "Amacayacu"
# type: the dataset type; ALS, TLS, or plot data.
type = "ALS"
# platform: the aircraft; Airplane, Helicopter, DroneMultiRotor, or DroneFixedWing.
platform = "Airplane"
# date: The date of the acquisition in yyyymmdd format; if acquired over multiple days, the last day.
date = "2025-03-28"
# subsite: For sites covering spatially disjunct data acquisitions, the name of the area of spatially continuous data.
subsites = c("Amacayacu")

# dir_input: The location of the input LAS or LAZ files to be processed. 
# for AWS buckets, this is an s3 path starting after the bucket name
dir_input = #paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_02_input")
  paste0(site, "/", type, "/", platform, "_", date, "/_02_input_TEST")

# base pathname for the output directory
dir_output = paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_03_output_TEST") 

# dir_output_sync: A directory for long-term storage of outputs, the geo-trees bucket on MAAP. For AWS buckets, this is an s3 path. 
dir_output_sync = paste0(site, "/", type, "/", platform, "_", date, "/_03_output_TEST")
# dir_output_sync = paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_03_output_TEST")


# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# PROCESSING OPTIONS ###########################################################
# user-defined options for automatic processing 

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
CRS_site = 9377
# an exisiting reference DTM, if ground points should be classified from a previous terrain classification
DTM_reference = NULL #"../ALS_output/PanamaCanal/ALS/Helicopter_20230526/SantaRita/output/_02_DTM_raster/dtm.tif"

# ------------------------------------------------------------------------------
# SUBDIRECTORIES ###############################################################
# create subdirectories for pipeline outputs, for each subsite

# make nested directory structure by subsite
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

# ------------------------------------------------------------------------------
# TEMPORARY INPUT DIRECTORY ####################################################
# if the input data are on MAAP, copy them to a local folder in tmp
    
# only copy if the inpust are in s3
if (opt_s3 == TRUE) {
  
    library(paws)
    Sys.setenv(AWS_PROFILE = "geotrees")
    # if working with inpout data stored in an s3 bucket on MAAP, copy the files to tmp for processing
    
    # copy input directories by subsite
    for (x in seq_along(subsites)) {
      
      subsite = subsites[x]
    
      # define the temporary input directory 
      dir_input_tmp = paste0("/tmp/geotrees/", subsite, "/") #must end in slash
      # define the subsite-specific input directory
      dir_input_subsite = paste0(dir_input, "/", subsite)
      
      # a function to list and download s3 files to a local directory
      download = function(client, item) {
        # Construct the new key in the destination folder, by replacing dir_input with dir_input_tmp
        destination_key = sub(dir_input_subsite, dir_input_tmp, item)
        
        # copy the files to the tmp directory if they don't exist
        if (!(file.exists(destination_key))) {
          # download the file
          client$download_file(Bucket = bucket, Key = item, Filename = destination_key)
          
          return(destination_key)
        }
      }
      
      # unlink(dir_input_tmp, recursive = TRUE)
      
      # create the directory
      if (!(file.exists(dir_input_tmp))) {
        dir.create(dir_input_tmp, recursive=TRUE)
      }
      
      # copy to local ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
      # build a list of s3 objects to copy
      # the AWS server where the data are stored
      s3 = paws::s3(region = "us-west-2")
      # the s3 bucket where the user directories are
      bucket = "nasa-maap-geotrees"
      # identify the files within dir_input
      s3_response = s3$list_objects_v2(Bucket = bucket, Prefix = dir_input_subsite)
      
      # the s3 paths from the bucket input
      shared_objects = sapply(s3_response$Contents, function(s3_object) s3_object$Key)
      # .las or .laz files
      shared_objects = shared_objects[grep("\\.la[szx]", shared_objects)]
      # print(shared_objects)
      
      # download the s3 files to the tmp directory
      catch = lapply(shared_objects, download, client=s3)
    }
  }

# ------------------------------------------------------------------------------
# STAGE 1 ######################################################################
# generate data products from ALS, not requiring plot data 

# run stage 1 for each subsite
for (x in seq_along(subsites)) {
  
  dir_input = "/tmp/geotrees"
  
  subsite = subsites[x]
  
  source("./ALS_processing/GEO-TREES_process_STAGE_1.R")
}

# ------------------------------------------------------------------------------
# STAGE 2 ######################################################################
# generate data products from ALS, requiring plot data 

source("./ALS_processing/GEO-TREES_process_STAGE_2.R")

# ------------------------------------------------------------------------------
# COPY outputs MAAP ############################################################
# if the input data were copied from s3 on MAAP,
# copy the outputs back to permanent storage in S3 buckets

if (opt_s3 == TRUE & opt_overwrite == TRUE) {
  
  # # get object list from s3
  # s3 = paws::s3(region = "us-west-2")
  # # the s3 bucket where the user directories are
  # bucket = "nasa-maap-geotrees"
  
  # ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
  # copy the outputs of each folder to their storage destination in an S3 bucket
  
  # copy input directories by subsite
  for (x in seq_along(subsites)) {
    
    subsite = subsites[x]
  
    dir_output_subsite = paste0(dir_output, "/", subsite)
    files = list.files(dir_output_subsite, recursive = TRUE, full.names = TRUE)
    # do not copy .lax files
    files = files[stringr::str_detect(files, ".lax", negate = TRUE)]
    
    # copy each file in the output to the destination bucket
    for (j in seq_along(files)) {
      # Upload file to s3
      s3$put_object(
        # local path to a file
        Body = files[i],
        # bucket to sync the products to
        Bucket = bucket,
        # destination in s3 bucket
        # replace dir_output (local) with dir_output_sync (s3 bucket)
        Key = sub(dir_output, dir_output_sync, files[j])
      )
    }
  }
}

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# COPY outputs MOUNT ###########################################################
# copy the outputs to the geo-trees bucket

# if (opt_overwrite == TRUE) {
#   
#   # delete the synced output folder
#   unlink(dir_output_sync, recursive = TRUE)
#   
#   file.copy(from = dir_output,
#             # drop the last folder level from the string to prevent incorrect nesting
#             # (Sam doesn't know why this nesting gets moved up a level)
#             to = str_remove(dir_output_sync, "/[^/]+$"),
#             recursive = TRUE,
#             overwrite = TRUE)
# }

################################################################################
