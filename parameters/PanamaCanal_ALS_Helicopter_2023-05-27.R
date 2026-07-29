# GEO-TREES site-specific ALS processing parameters

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# DIRECTORY STRUCTURE ##########################################################
# user-defined dataset name, input and output directories

# dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/

# site: The location of a dataset, at the scale for which ALS can be acquired, and a single model for contiguous forest could reasonably be fitted.
site = "PanamaCanal"
# type: the dataset type; ALS, TLS, or plot data.
type = "ALS"
# platform: the aircraft; Airplane, Helicopter, DroneMultiRotor, or DroneFixedWing.
platform = "Helicopter"
# date: The date of the acquisition in yyyymmdd format; if acquired over multiple days, the last day.
date = "2023-05-27"
# subsite: For sites covering spatially disjunct data acquisitions, the name of the area of spatially continuous data.
subsites = #c("AguaSalud",
             "BarroColorado"
             # "AguaSalud", "PanamaPacifico", "ParqueMetropolitano", "SanLorenzo", "SantaRita", "Soberania")

# dir_input: The location of the input LAS or LAZ files to be processed. 
# for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# for local processing, the full pathname of the dataset
dir_input = paste0(site, "/", type, "/", platform, "_", date, "/_02_input/")
  #paste0(site, "/", type, "/", platform, "_", date, "/_02_input_TEST/")

# base pathname for the output directory where the data product structure should be created
dir_output = paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_03_output") 
  #paste0("./ALS_output/", site, "/", type, "/", platform, "_", date, "/_03_output_TEST") 

# dir_output_sync: A directory for long-term storage of outputs, the geo-trees bucket on MAAP. 
# For buckets on MAAP, this is an s3 path. For local processing, this can be NULL.
dir_output_sync = paste0(site, "/", type, "/", platform, "_", date, "/_03_output")
  #paste0(site, "/", type, "/", platform, "_", date, "/_03_output_TEST")

# the location of the AGBD output quadrats from the plot workflow
# can be several files for different quadrat dimensions 
# can also be NULL
path_quadrats = #NULL
  c(
    # "./ALS_output/PanamaCanal/PDA/2023-03-22/v1/v0-1/L3/PanamaCanal_PDA_2023-03-22_v1_v0-1_L3_quad_BCI_TEST_50.gpkg"
    # "./ALS_output/PanamaCanal/PDA/2023-03-22/v3/v0-1/L3/PanamaCanal_PDA_2023-03-22_v3_v0-1_L3_quad_BCI_TEST_100.gpkg"
    
  "my-team-buckets/nasa-maap-geotrees/PanamaCanal/PDA/2023-03-22/v1/v0-1/L3/PanamaCanal_PDA_2023-03-22_v1_v0-1_L3_quad.gpkg",
  # "my-team-buckets/nasa-maap-geotrees/PanamaCanal/PDA/2023-03-22/v2/v0-1/L3/PanamaCanal_PDA_2023-03-22_v2_v0-1_L3_quad.gpkg",
  "my-team-buckets/nasa-maap-geotrees/PanamaCanal/PDA/2023-03-22/v3/v0-1/L3/PanamaCanal_PDA_2023-03-22_v3_v0-1_L3_quad.gpkg"
  )
  

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# PROCESSING OPTIONS ###########################################################
# user-defined options for automatic processing 

# option, the number of cores to run in parallel processing
opt_cores = 12
# # option, whether to write the normalized points (the main files will contain height-above-ground as a separate attribute)
# opt_normalized = TRUE
# option, the name of the scan angle column to use, sometimes ScanAngle, sometimes ScanAngleRank
opt_scan = "ScanAngle"
# option, the 'angle' parameter for the PTD algorithm; 
# 20 for gentle or flat terrain, 30 for moderate terrain, 40 for extremely steep terrain
opt_slope = 30
# the resolution for fine-scale raster products, usually 1 m
opt_res = 1
# # option, specify whether running s3 paths on MAAP (TRUE), or running on a local machine (FALSE)
opt_s3 = TRUE
# option, whether to overwrite output files in dir_output
opt_overwrite = TRUE
# option, the chunk size, in m
opt_chunk = 500
# option, raster resolution for biomass mapping; 50 & 100 for high biomass systems
opt_resos = c(50, 100)
# option, the attributes to read in
opt_attributes = "xyzitanrcwp"
# option, filtering to perform on the point cloud before classification
opt_filter = "-thin_with_voxel .1 
              -drop_return 0
              -drop_number_of_returns 0
              -drop_xyz 622000 1002000 -200 632000 1016000 23
              -drop_xyz 660121 994534 106 660183 994597 300
              -drop_xyz 660165 994546 57 660171 994549 300
              -drop_xyz 612590 1026079 186 612639 1026136 220
              -drop_xyz 612627 1026089 155 612630 1026093 220
              -drop_xyz 626337 1010752 35 626396 1010807 300"
# option, whether to reset the provider's noise classification and reclassify noise
opt_reset_noise = FALSE
# set the coordinate reference system for the site
CRS_site = 32617
# an exisiting reference DTM, if ground points should be classified from a previous terrain classification
DTM_reference = NULL #"../ALS_output/PanamaCanal/ALS/Helicopter_20230526/SantaRita/output/_02_DTM_raster/dtm.tif"