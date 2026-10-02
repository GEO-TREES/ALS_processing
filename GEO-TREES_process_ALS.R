
# temporary fix for Rstudio on the lasR NASA MAAP hub image
Sys.setenv(
  R_LIBS_USER = "/srv/rlibs",
  R_LIBS_SITE = "/opt/R/4.5.1/lib/R/site-library"
)
.libPaths(c(Sys.getenv("R_LIBS_USER"), Sys.getenv("R_LIBS_SITE"), "/opt/R/4.5.1/lib/R/library"))

# library(remotes)
# remotes::install_github("https://github.com/r-lidar/lasR/", force = TRUE)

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
library(paws)
library(MultiscaleDTM)
library(lidR)
library(lasR)
library(terra)
library(tidyterra)

# load the GEO-TREES ALS helper functions
source("./ALS_processing/ALS_processing_functions.R")

# ------------------------------------------------------------------------------
# ACQUISITION PROCESSING PARAMETERS ###############################################################

# load the acquisition-specific processing parameters 

# processed:
# source("./ALS_processing/parameters/Amacayacu_ALS_Airplane_2025-03-28.R")
# source("./ALS_processing/parameters/Pasoh_ALS_Airplane_2026-04-07.R")
# source("./ALS_processing/parameters/Wanang_ALS_Helicopter_2025-10-17.R")
# source("./ALS_processing/parameters/Misiones_ALS_Airplane_2025-02-05.R")
# source("./ALS_processing/parameters/Mpala_ALS_Airplane_2025-02-23.R")
# source("./ALS_processing/parameters/PanamaCanal_ALS_Helicopter_2023-05-27.R")
# source("./ALS_processing/parameters/Paracou_ALS_Airplane_2019-11-15.R")
# source("./ALS_processing/parameters/Tambopata_ALS_Airplane_2025-11-15.R")
# source("./ALS_processing/parameters/IlhaDoCardoso_ALS_Airplane_2026-06-30.R")
# source("./ALS_processing/parameters/Sinharaja_ALS_DroneMultiRotor_2026-07-29.R")
source("./ALS_processing/parameters/Dja_ALS_DroneMultiRotor_2025-05-21.R")
# source("./ALS_processing/parameters/Palanan_ALS_Airplane_2026-04-17.R")

# unprocessed


# run the workflow for each subsite
for (i in seq_along(subsites)) {

  # ------------------------------------------------------------------------------
  # SUBDIRECTORIES ###############################################################
  # create nested subdirectories for pipeline outputs, for each subsite
    
    subsite = subsites[i]
    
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
    for (j in seq_along(dir_output_list)) {
      
      dir_path = dir_output_list[j]
      
      ifelse(!dir.exists(file.path(dir_path)),
             dir.create(file.path(dir_path), recursive = TRUE), 
             FALSE)
    }


  # ------------------------------------------------------------------------------
  # TEMPORARY INPUT DIRECTORY ####################################################
  # if the input data are on MAAP, copy them to a local folder in tmp
    
  # only copy if the inpust are in s3
  if (opt_s3 == TRUE) {
  
    library(paws)
    Sys.setenv(AWS_PROFILE = "geotrees")
    # if working with inpout data stored in an s3 bucket on MAAP, copy the files to tmp for processing
    
    # define the temporary input directory 
    dir_input_tmp = #paste0("/tmp/geotrees/", dir_input) #must end in slash
      paste0("geotrees/", dir_input) #must end in slash
    # # define the subsite-specific input directory
    # dir_input_subsite = paste0(dir_input, "/", subsite)
      
    # and if the _L1 folder is empty
    if (length(list.files(paste0(dir_output_list[1], "/tiles"))) == 0) {
    
      # a function to list and download s3 files to a local directory
      download = function(client, item) {
        # Construct the new key in the destination folder, by replacing dir_input with dir_input_tmp
        destination_key = sub(dir_input, dir_input_tmp, item)
        
        # copy the files to the tmp directory if they don't exist
        if (!(file.exists(destination_key))) {
          # download the file
          client$download_file(Bucket = bucket, Key = item, Filename = destination_key)
          
          return(destination_key)
        }
      }
      
      # unlink(dir_input_tmp, recursive = TRUE)
      
      # copy to local ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
      # copy input directories by subsite
        
      # create the directory
      if (!(file.exists(paste0(dir_input_tmp, "/", subsite)))) {
          dir.create(paste0(dir_input_tmp, "/", subsite), recursive=TRUE)
        }
      
      # build a list of s3 objects to copy
      # the AWS server where the data are stored
      s3 = paws::s3(region = "us-west-2")
      # the s3 bucket where the user directories are
      bucket = "nasa-maap-geotrees"
      # identify the files within dir_input
      s3_response = s3$list_objects_v2(Bucket = bucket, Prefix = paste0(dir_input, subsite))
      
      # the s3 paths from the bucket input
      shared_objects = sapply(s3_response$Contents, function(s3_object) s3_object$Key)
      # .las or .laz files
      shared_objects = shared_objects[grep("\\.la[szx]", shared_objects)]
      # # select only the current subsite
      # shared_objects = shared_objects[grep(paste0("_02_input/", subsite), shared_objects)]
      # print(shared_objects)
      
      # download the s3 files to the tmp directory
      catch = lapply(shared_objects, download, client=s3)
    }
    }


  # ------------------------------------------------------------------------------
  # STAGE 1 ######################################################################
  # generate data products from ALS, not requiring plot data 

  # define if process should be run on the tmp files or from original source
  if (opt_s3 == TRUE) {
    path_02_input = paste0(dir_input_tmp, subsite)
  } else {
    path_02_input = paste0(dir_input)
  }
  
    #---------------------------------------------------------------------------
    # generate quality layers describing the scan
    
    # if this raster layer does not yet exist
    if (!(file.exists(paste0(dir_output_list[2], "/quality_scan.tif")))) {
    
      f.quality_scan(
        path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif"),
        path_02_input = path_02_input,
        CRS_site = CRS_site,
        opt_chunk = opt_chunk,
        opt_res = opt_res,
        opt_filter = opt_filter
        )
    }
    
    #---------------------------------------------------------------------------
    # produce the outline of the acquisition, as a gpkg
    
    # if this raster layer does not yet exist
    if (!(file.exists(paste0(dir_output, "/", subsite, "/outline_", subsite, "_localCRS.gpkg")))) {
    
      f.outline(
        path_outline_localCRS = paste0(dir_output, "/", subsite, "/outline_", subsite, "_localCRS.gpkg"),
        path_outline_WGS84 = paste0(dir_output, "/", subsite, "/outline_", subsite, "_WGS84.gpkg"),
        path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif")
        )
    }
    
    #---------------------------------------------------------------------------
    # generate rasters from the provider's classification
    
    # if this raster layer does not yet exist
    if (!(file.exists(paste0(dir_output_list[4], "/GCA/dtm_provider.tif")))) {
    
      f.rasters_provider(
        path_dtm_provider = paste0(dir_output_list[4], "/GCA/dtm_provider.tif"),
        CRS_site = CRS_site,
        path_classification_provider = paste0(dir_output_list[4], "/GCA/classification_provider.tif"),
        path_02_input = path_02_input,
        opt_chunk = opt_chunk,
        opt_select = opt_select,
        opt_cores = opt_cores
        )
    }
    
    #---------------------------------------------------------------------------
    # classify the point cloud and produce L1 and L2 outputs
    
    # if the _L1 folder is empty
    if (length(list.files(paste0(dir_output_list[1], "/tiles"))) == 0) {
    
      f.classify(
        path_L1_tiles = paste0(dir_output_list[1], "/tiles"),
        opt_filter = opt_filter,
        CRS_site = CRS_site,
        path_dtm = paste0(dir_output_list[2], "/dtm.tif"),
        path_dsm_highest = paste0(dir_output_list[2], "/dsm_highest.tif"),
        path_dsm_tin = paste0(dir_output_list[2], "/dsm_tin.tif"),
        path_dsm_lspikefree = paste0(dir_output_list[2], "/dsm_lspikefree.tif"),
        path_classification = paste0(dir_output_list[4], "/GCA/classification.tif"),
        path_02_input = path_02_input,
        opt_chunk = opt_chunk,
        opt_attributes = opt_attributes,
        opt_cores = opt_cores,
        path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif"),
        path_chm_highest = paste0(dir_output_list[2], "/chm_highest.tif"),
        path_chm_tin = paste0(dir_output_list[2], "/chm_tin.tif"),
        path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif")
        )
    }
    
    #---------------------------------------------------------------------------
    # produce ground quality raster
    
    
    # if this raster layer does not yet exist 
    if (!(file.exists(paste0(dir_output_list[2], "/quality_ground.tif")))) {
    
      f.quality_ground(
        path_quality_ground = paste0(dir_output_list[2], "/quality_ground.tif"),
        path_L1_tiles = paste0(dir_output_list[1], "/tiles"),
        path_classification = paste0(dir_output_list[4], "/GCA/classification.tif"),
        opt_buffer = opt_buffer,
        opt_select = opt_select,
        opt_cores = opt_cores
        )
    }
    
    #---------------------------------------------------------------------------
    # generate masks layer
    
    # if this raster layer does not yet exist 
    if (!(file.exists(paste0(dir_output_list[2], "/masks.tif")))) {
    
      f.masks(
        path_masks = paste0(dir_output_list[2], "/masks.tif"),
        path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif"),
        path_quality_ground = paste0(dir_output_list[2], "/quality_ground.tif"),
        path_classification = paste0(dir_output_list[4], "/GCA/classification.tif"),
        path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif")
        )
    }
    
    #---------------------------------------------------------------------------
    # generate L3 products (canopy metrics)
    
    # if the files don't exist yet
    if (length(list.files(dir_output_list[3])) == 0) {
    
      f.canopy(
        path_L3 = dir_output_list[3],
        path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif"),
        path_masks = paste0(dir_output_list[2], "/masks.tif"),
        path_L1_tiles = paste0(dir_output_list[1], "/tiles")
        )
    }
    
    #---------------------------------------------------------------------------
    # generate terrain rasters
    
    
    # if the terrain raster has not been written yet
    if (length(list.files(paste0(dir_output_list[4], "/terrain"))) == 0) { 
    
      f.terrain(
        res_grid = 5,
        path_terrain = paste0(dir_output_list[4], "/terrain"),
        path_dtm = paste0(dir_output_list[2], "/dtm.tif"),
        path_L3 = dir_output_list[3]
        )
    }


  # ------------------------------------------------------------------------------
  # STAGE 2 ######################################################################
  # generate data products from ALS, requiring plot data 
  
  # do not run this step if path_quadrats set to NULL
  if (!is.null(path_quadrats)) {
    
    # clip the point cloud for the plot and each quadrat and generate quadrat-level canopy metrics
    f.quadrats(
      path_quadrats = path_quadrats,
      CRS_site = CRS_site,
      path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif"),
      path_terrain_tif = paste0(dir_output_list[4], "/terrain/terrain.tif"),
      path_masks = paste0(dir_output_list[2], "/masks.tif"),
      path_outline = paste0(dir_output, "/", subsite, "/outline_", subsite, "_localCRS.gpkg"),
      path_L1_plots = paste0(dir_output, "/", subsite, "/_L1/plots"),
      path_L1_tiles = paste0(dir_output, "/", subsite, "/_L1/tiles"),
      path_L1_quadrats = paste0(dir_output, "/", subsite, "/_L1/quadrats"),
      path_metrics_quadrats = dir_output_list[3]
      ) 
    }

  # ------------------------------------------------------------------------------
  # COPY outputs MAAP ############################################################
  # if the input data were copied from s3 on MAAP,
  # copy the outputs back to permanent storage in S3 buckets
  
  if (opt_s3 == TRUE & opt_overwrite == TRUE) {
    
    # get object list from s3
    s3 = paws::s3(region = "us-west-2")
    # the s3 bucket where the user directories are
    bucket = "nasa-maap-geotrees"
    
    # ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    # copy the outputs of each folder to their storage destination in an S3 bucket
    
      dir_output_subsite = paste0(dir_output, "/", subsite)
      files = list.files(dir_output_subsite, recursive = TRUE, full.names = TRUE)
      # do not copy .lax files
      files = files[stringr::str_detect(files, ".lax", negate = TRUE)]
      
      # copy each file in the output to the destination bucket
      for (j in seq_along(files)) {
        # Upload file to s3
        s3$put_object(
          # local path to a file
          Body = files[j],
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
