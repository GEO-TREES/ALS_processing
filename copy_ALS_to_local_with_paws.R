# code to copy input point clouds to a local workspace for processing using AWS paws commands


library(paws)

# if working with inpout data stored in an s3 bucket on MAAP, copy the files to tmp for processing

# # delete the directory if it already exists to avoid conflicting LAS files
# if (dir.exists(dir_input_tmp)) {
#       unlink(dir_input_tmp, recursive = TRUE, force = TRUE)
#     }


if (opt_s3 == TRUE) {
  
  if ((!dir.exists(dir_input_tmp))) {
    # create the directory
    dir.create(dir_input_tmp, recursive=TRUE)
  }
  
  # copy to local -----------------------------------------------------------
  # get object list from s3
  s3 = paws::s3(region = "us-west-2")
  # the s3 bucket where the user directories are
  bucket = "maap-ops-workspace" #"nasa-maap-geotrees"
  # identify the files within dir_input
  s3_response = s3$list_objects_v2(Bucket = bucket, Prefix = dir_input)
  
  # the s3 paths from the bucket input
  shared_objects = sapply(s3_response$Contents, function(s3_object) s3_object$Key)
  # .las or .laz files
  shared_objects = shared_objects[grep("\\.la[sz]", shared_objects)]
  
  # a function to download s3 files to a directory
  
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
  
  # download the s3 files to the tmp directory dir_input
  catch = lapply(shared_objects, download, client=s3)
}