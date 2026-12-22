# STAGE_2 is to be run after the core ALS processing pipeline is complete; 
# it produces an automatic report assessing scan characteristics (pulse density, scan angle, and overlap) against GEO-TREES standards

# STAGE 2: assessment of the acquisition and processing
#
# Run AFTER STAGE_1_processing.R has finished. The script renders the scan
# quality report (quality_scan_assessment.qmd) for every subsite processed in
# STAGE_1 and writes one PDF per subsite to the output folder (_03_output):
#
#   quality_scan_assessment_{subsite}.pdf
#
# The report assesses the scan characteristics (scan angle range, minimum scan
# angle, pulse density) against GEO-TREES standards.
#
# Required inputs (from STAGE_1):
#   _L2/quality_scan.tif             (layers a_min, a_max, n_1st, d_1st)
#   summary_processing.csv           (optional; used to fill in site, date, platform)
#
# Required software: Quarto (https://quarto.org) with a LaTeX installation 
# (e.g., quarto install tinytex), and the R packages quarto, tidyverse, terra, 
# tidyterra, sf, ggh4x, gt, data.table.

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

# helper functions (same file as in STAGE_1)
source("./ALS_processing_functions_als2canopy.R")   # make.paths() + packages
library(quarto)

# the generic Quarto code for generating the report
file_report = normalizePath("./quality_scan_assessment.qmd", mustWork = TRUE)

#-------------------------------------------------------------------------------
# PARAMETERS
#-------------------------------------------------------------------------------
dir_processed =  "/home/jovyan/ALS_output/PanamaCanal_TEST/ALS/Helicopter_2023-05-27/_03_output/Gigante"
tmpdir_processing = "/tmp/geotrees"

# GEO-TREES scenario, which sets the thresholds for the maximum scan angle and 
# the minimum pulse density:
#   1 = savanna                                    (no angle limit, 10 pulses / m2)
#   2 = closed-canopy forest                       (30 degrees,     15 pulses / m2)
#   3 = very tall canopy and/or complex topography (20 degrees,     15 pulses / m2)
#   4 = flooded forest and/or extreme topography   (15 degrees,     25 pulses / m2)
scenario = 3

# find the site, platform, and date from the GEO-TREES folder structure
# these can be set by the user

parts = strsplit(dir_processed, "/")[[1]]

site     = parts[which(parts == "ALS") - 1]
platform = sub("_[0-9]{4}-[0-9]{2}-[0-9]{2}$", "", parts[which(parts == "ALS") + 1])
date     = sub(".*_", "", parts[which(parts == "ALS") + 1])

#-------------------------------------------------------------------------------
# FIND STAGE_1 OUTPUT FOLDERS
#-------------------------------------------------------------------------------
# STAGE_1 writes to dir_processed directly, or to subfolders when the dataset 
# has several clusters (subsites in GEO-TREES). 
# Process every folder that holds an _L2/quality_scan.tif.
files_quality = list.files(dir_processed, 
                           pattern = "^quality_scan_initial\\.tif$", 
                           recursive = TRUE, 
                           full.names = TRUE)
files_quality = files_quality[basename(dirname(files_quality)) == "_L2"]
dirs_output = dirname(dirname(files_quality))

if(length(dirs_output) == 0) {
  stop("No STAGE_1 outputs (_L2/quality_scan_initial.tif) found in ", dir_processed)
}
cat("Found", length(dirs_output), "output folder(s) to process\n")

# # returns the first non-empty value (x, then fallback)
# first_value = function(x, fallback) {
#   if(is.null(x) || length(x) == 0 || is.na(x[1]) || as.character(x[1]) == "") return(fallback)
#   as.character(x[1])
# }

#-------------------------------------------------------------------------------
# RENDER THE SCAN QUALITY REPORTS
#-------------------------------------------------------------------------------
for(i in seq_along(dirs_output)) {
  
  path_output = dirs_output[[i]]
  
  cat("\nRender the scan quality report:", path_output, "\n")
  
  subsite  = basename(path_output)
  
  paths = make.paths(path_input = path_output,   # not used by the geotrees format
                     path_output = path_output, 
                     format = "geotrees")
  
  # # metadata from the STAGE_1 summary
  # summary_stage1 = NULL
  # file_summary = file.path(path_output, "summary_processing.csv")
  # if(file.exists(file_summary)) summary_stage1 = data.table::fread(file_summary)
  # 
  # site_current = first_value(site, first_value(summary_stage1$site, basename(dir_processed)))
  # date_current = first_value(date, first_value(summary_stage1$acq_mindt, 
  #                                              first_value(summary_stage1$mindt, "")))
  # platform_current = first_value(platform, first_value(summary_stage1$acq_type, ""))
  
  # the subsite is the name of the cluster folder, or the site if there is only one
  is_subfolder = normalizePath(path_output) != normalizePath(dir_processed)
  subsite_current = if(is_subfolder) basename(path_output) else site
  
  tryCatch({
    
    # render in a temporary copy, so that no intermediate files are left behind
    dir_render = file.path(tempdir(), paste0("report_", subsite_current))
    dir.create(dir_render, recursive = TRUE, showWarnings = FALSE)
    file_render = file.path(dir_render, "quality_scan_assessment.qmd")
    file.copy(file_report, file_render, overwrite = TRUE)
    
    quarto::quarto_render(
      input = file_render,
      output_format = "pdf",
      output_file = "quality_scan_assessment.pdf",
      execute_params = list(path_output = normalizePath(path_output),
                            subsite = subsite_current,
                            site = site,
                            date = date,
                            platform = platform,
                            scenario = scenario))
    
    # write the PDF to the output folder
    file_pdf = file.path(path_output, 
                         paste0("quality_scan_assessment_", subsite_current, ".pdf"))
    ok = file.copy(file.path(dir_render, "quality_scan_assessment.pdf"), 
                   file_pdf, overwrite = TRUE)
    if(!ok || !file.exists(file_pdf)) stop("Could not write ", file_pdf)
    cat("Report written to", file_pdf, "\n")
    
  }, error = function(e) {
    message("ERROR in ", path_output, ": ", conditionMessage(e))
    writeLines(conditionMessage(e), 
               con = file.path(path_output, "_ERROR_STAGE_2.txt"))
  })
}

cat("\nSTAGE 2 finished\n")

