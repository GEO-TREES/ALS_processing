# STAGE 3

# temporary fix for Rstudio
Sys.setenv(
  R_LIBS_USER = "/srv/rlibs",
  R_LIBS_SITE = "/opt/R/4.5.1/lib/R/site-library"
)
.libPaths(c(Sys.getenv("R_LIBS_USER"), Sys.getenv("R_LIBS_SITE"), "/opt/R/4.5.1/lib/R/library"))

# add GEOTREES credentials
Sys.setenv(AWS_PROFILE = "geotrees") # Requires cached aws credentials before running

# this script reads in the selected directory in _01_raw on MAAP and writes the point cloud to 
# _02_input, in tiles, as COPC, possibly performing some thinning or filtering
# step 1: with lidR, retile the point cloud to the tmp directpry, renaming {subsite}_{Xmin}_{Ymin}.laz
# step 2: with lasR, write the tiles as COPC
# step 3: with paws, copy the files to _02_inout

# install.packages("mapview")

library(lidR)
library(lasR)
library(paws)
library(future)
library(mapview)

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
# subsite = "Amacayacu"
# 
# # for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# # dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
# dir_raw = "Amacayacu/ALS/Airplane_2025-03-28/_01_raw/01_NUBE_LAZ/01_FLIGHT_LINES"
# # dir_input: The location of the input COPC LAZ files to be processed.
# dir_input = paste0("Amacayacu/ALS/Airplane_2025-03-28/_02_input_test/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
# subsite = "Pasoh"
# 
# # for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# # dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
# dir_raw = "Pasoh/ALS/Airplane_2026-04-07/_01_raw/DSM_Unclassified/DSM_Unclassified/"
# # dir_input: The location of the input COPC LAZ files to be processed.
# dir_input = paste0("Pasoh/ALS/Airplane_2026-04-07/_02_input_test/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
# subsite = "Wanang"
# 
# # for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# # dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
# dir_raw = "Wanang/ALS/Helicopter_2025-10-17/_01_raw/"
# # dir_input: The location of the input COPC LAZ files to be processed.
# dir_input = paste0("Wanang/ALS/Helicopter_2025-10-17/_02_input/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
# subsite = "Misiones"
# 
# # for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# # dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
# dir_raw = "Misiones/ALS/Airplane_2025-02-05/_01_raw/"
# # dir_input: The location of the input COPC LAZ files to be processed.
# dir_input = paste0("Misiones/ALS/Airplane_2025-02-05/_02_input/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
# subsite = "Mpala"
# 
# # for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# # dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
# dir_raw = "Mpala/ALS/Airplane_2025-02-23/_01_raw/Mpala/"
# # dir_input: The location of the input COPC LAZ files to be processed.
# dir_input = paste0("Mpala/ALS/Airplane_2025-02-23/_02_input/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
subsite = "Paracou"

# for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
dir_raw = "Downloads"#"Paracou/ALS/Airplane_2019-11-15/_01_raw"
# dir_input: The location of the input COPC LAZ files to be processed.
dir_input = paste0("Paracou/ALS/Airplane_2019-11-15/_02_input/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
# subsite = "Bicuar"
# 
# # for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# # dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input
# dir_raw = "ALS_output/Bicuar/ALS/Airplane_2025-04-03/_01_raw/"
# # dir_input: The location of the input COPC LAZ files to be processed.
# dir_input = paste0("Bicuar/ALS/Airplane_2025-04-03/_02_input/", subsite)
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~


dir_tmp = "tmp/TILING"

# option, number of cores
opt_cores = 12
# option, the chunk size, in m
opt_chunk = 500
# option, filtering to perform on the point cloud
opt_filter = "-filter_with_voxel .1 -drop_return 0 -drop_number_of_returns 0 -keep_z 0 150" #-keep_x 0 502000"
# option, the attributes to read in
opt_attributes = "xyzitanrcwp"
  #c("Intensity", "Gpstime", "ScanAngle", "NumberOfReturns", "ReturnNumber", "Classification", "WithheldFlag", "PointSourceID")

################################################################################
# CREATE TMP DIRECTORY

# create the directory
if (!(file.exists(paste0(dir_tmp, "/", subsite)))) {
  # dir.create(paste0(dir_tmp, "/", subsite, "/RAW"), recursive=TRUE)
  dir.create(paste0(dir_tmp, "/", subsite, "/LAZ"), recursive=TRUE)
  dir.create(paste0(dir_tmp, "/", subsite, "/COPC"), recursive=TRUE)
}


################################################################################
# TEMPORARY INPUT DIRECTORY 
# if the input data are on MAAP, copy them to a local folder in tmp

# define the temporary input directory 
dir_input_tmp = paste0(dir_tmp, "/", subsite, "/RAW/") #must end in slash
# # define the subsite-specific input directory
# dir_input_subsite = paste0(dir_input, "/", subsite)

# a function to list and download s3 files to a local directory
download = function(client, item) {
  # Construct the new key in the destination folder, by replacing dir_input with dir_input_tmp
  destination_key = sub(dir_raw, 
                        paste0(dir_tmp, "/", subsite, "/RAW/"), 
                        item)
  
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

# # create the directory
# if (!(file.exists(paste0(dir_input_tmp, "/", subsite)))) {
#   dir.create(paste0(dir_input_tmp, "/", subsite), recursive=TRUE)
# }

# build a list of s3 objects to copy
# the AWS server where the data are stored
s3 = paws::s3(region = "us-west-2")
# the s3 bucket where the user directories are
bucket = "nasa-maap-geotrees"
# identify the files within dir_input
s3_response = s3$list_objects_v2(Bucket = bucket, Prefix = dir_raw)

# the s3 paths from the bucket input
shared_objects = sapply(s3_response$Contents, function(s3_object) s3_object$Key)
# .las or .laz files
shared_objects = shared_objects[grep("\\.la[szx]", shared_objects)]
# # select only the current subsite
# shared_objects = shared_objects[grep(paste0("_02_input/", subsite), shared_objects)]
# print(shared_objects)

# download the s3 files to the tmp directory
catch = lapply(shared_objects, download, client=s3)


################################################################################
# custom function to select attributes within catalog_apply


f.retile <- function(cluster) {
  # manually read the points inside the cluster geometry
  las = readLAS(cluster) 
  if (is.empty(las)) return(NULL) # Fail-safe check
  
  # drop impossible points
  las <- filter_poi(las, ReturnNumber <= NumberOfReturns)
  
  # header(las, "VERSION_MAJOR") <- 1
  # header(las, "VERSION_MINOR") <- 3
  
  return(las)
}




################################################################################
# RETILE the point cloud

# CTG = lidR::readALScatalog(paste0(dir_tmp, "/", subsite, "/RAW/"),
#                            recursive = TRUE)

CTG = lidR::readALScatalog(dir_raw,
                           recursive = TRUE)

# # drop empty chunks
# CTG = CTG[CTG$Number.of.point.records > 0 & CTG$Min.X < 502000]
plot(CTG)

opt_chunk_buffer(CTG) = 0
opt_filter(CTG) = opt_filter
opt_select(CTG) = opt_attributes
opt_chunk_size(CTG) = opt_chunk
opt_laz_compression(CTG) = TRUE
opt_output_files(CTG) = paste0(dir_tmp, "/", subsite, "/LAZ/", subsite, "_{XLEFT}_{YBOTTOM}")
# opt_output_files(CTG) = paste0(dir_tmp, "/", subsite, "/RAW/{*}")


# initiate multiple cores
plan(multisession, workers = opt_cores)
   
# lidR::catalog_retile(CTG)
lidR::catalog_apply(CTG, f.retile)

################################################################################
# COPY COPC to _02_input

CTG = lidR::readALScatalog(paste0(dir_tmp, "/", subsite, "/LAZ/"), 
                           recursive = TRUE)

# drop empty chunks
CTG = CTG[CTG$Number.of.point.records > 0]

PIPELINE = lasR::reader_las(filter = "Z < 100") +
  # lasR::keep_attributes(names = c("Intensity", "Gpstime", "ScanAngle", "NumberOfReturns", "ReturnNumber", "Classification", "WithheldFlag", "PointSourceID")) +
  lasR::write_copc(ofile =  paste0(dir_tmp, "/", subsite, "/COPC/*.copc.laz"))

# run the pipeline         
RUN = lasR::exec(PIPELINE,
                 on = CTG, #paste0(dir_tmp, "/", subsite, "/LAZ"),
                 ncores = opt_cores,
                 progress = TRUE)

################################################################################
# COPY COPC to _02_input

# add GEOTREES credentials
Sys.setenv(AWS_PROFILE = "geotrees") # Requires cached aws credentials before running

# build a list of s3 objects to copy
# the AWS server where the data are stored
s3 = paws::s3(region = "us-west-2")
# the s3 bucket where the user directories are
bucket = "nasa-maap-geotrees"

# dir_output_subsite = paste0(dir_tmp, "/", subsite, "/COPC/")
files = list.files(paste0(dir_tmp, "/", subsite, "/COPC/"), 
                   recursive = TRUE, 
                   full.names = TRUE)
# do not copy .lax files
files = files[stringr::str_detect(files, ".lax", negate = TRUE)]

# copy each file in the output to the destination bucket
for (i in seq_along(files)) {
  # Upload file to s3
  s3$copy_object(
    # local path to a file
    CopySource = files[i],
    # bucket to sync the products to
    Bucket = bucket,
    # destination in s3 bucket
    # replace dir_output (local) with dir_output_sync (s3 bucket)
    Key = sub(paste0(dir_tmp, "/", subsite, "/COPC/"),
                     dir_input, 
                     files[i])
  )
}

################################################################################
# remove the tmp folders

unlink(dir_tmp, recursive = TRUE)
