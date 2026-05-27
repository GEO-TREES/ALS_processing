# this script reads in the selected directory in _01_raw on MAAP and writes the point cloud to 
# _02_input, in tiles, as COPC, possibly performing some thinning or filtering
# step 1: with lidR, retile the point cloud to the tmp directpry, renaming {subsite}_{Xmin}_{Ymin}.laz
# step 2: with lasR, write the tiles as COPC
# step 3: with paws, copy the files to _02_inout

library(lidR)
library(lasR)
library(paws)
library(future)

# dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/subsite
subsite = "Amacayacu"

# for AWS buckets, this is an s3 path starting after the bucket name, ending with a slash
# dir_raw: The location of the LAS or LAZ files to be tiled and saved as COPC in _02_input 
dir_raw = "Amacayacu/ALS/Airplane_2025-03-28/_01_raw/01_NUBE_LAZ/01_FLIGHT_LINES"
# dir_input: The location of the input COPC LAZ files to be processed. 
dir_input = paste0("Amacayacu/ALS/Airplane_2025-03-28/_02_input_test/", subsite)

dir_tmp = "tmp/geotrees/TILES"

# option, number of cores
opt_cores = 12
# option, the chunk size, in m
opt_chunk = 500
# option, filtering to perform on the point cloud
opt_filter = "-filter_with_voxel .05"
################################################################################
# RETILE the point cloud

CTG = lidR::readALScatalog(paste0("my-team-buckets/nasa-maap-geotrees/", dir_raw), 
                           recursive = TRUE)

CTG = CTG[CTG$"Max.Y" < 1136500]
plot(CTG)

opt_chunk_buffer(CTG) = 0
opt_filter(CTG) = opt_filter
opt_chunk_size(CTG) = opt_chunk
opt_laz_compression(CTG) = TRUE
opt_output_files(CTG) = paste0(dir_tmp, "/", subsite, "/LAZ/", subsite, "_{XLEFT}_{YBOTTOM}")


# create the directory
if (!(file.exists(paste0(dir_tmp, "/", subsite)))) {
  dir.create(paste0(dir_tmp, "/", subsite, "/LAZ"), recursive=TRUE)
  dir.create(paste0(dir_tmp, "/", subsite, "/COPC"), recursive=TRUE)
}
  
# initiate multiple cores
plan(multisession, workers = opt_cores)
   
lidR::catalog_retile(CTG)

################################################################################
# COPY COPC to _02_input

PIPELINE = lasR::reader_las() +
  lasR::write_copc(ofile =  paste0(dir_tmp, "/", subsite, "/COPC/*.copc.laz"))

# run the pipeline         
RUN = lasR::exec(PIPELINE,
                 on = paste0(dir_tmp, "/", subsite, "/LAZ"),
                 ncores = opt_cores,
                 progress = TRUE)

################################################################################
# COPY COPC to _02_input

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
  s3$put_object(
    # local path to a file
    Body = files[i],
    # bucket to sync the products to
    Bucket = bucket,
    # destination in s3 bucket
    # replace dir_output (local) with dir_output_sync (s3 bucket)
    Key = sub(paste0(dir_tmp, "/", subsite, "/COPC/"),
                     dir_input, 
                     files[j])
  )
}

################################################################################
# remove the tmp folders

unlink(dir_tmp, recursive = TRUE)
