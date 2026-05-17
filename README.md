A place to maintain code for processing ALS data for GEO-TREES sites and for integrating plot data and TLS data inputs. 
Also a place to keep notebooks demonstrating data and processing appraoches. 

To run the ALS processing pipeline on a local system:
1. Clone the repository.
2. Find the correct parameters file for your site in the ./parameters folder; these files are named Site_ALS_platform_yyyy-mm-dd.R. If it does not exist, you may to have to create it by duplicating and editing one of these files from a different site.
3. Specify the dir_input and dir_output folders for your local filing system.
4. Open GEO-TREES_process_ALS.R; under # ACQUISITION PROCESSING PARAMETERS, replace the source file with the correct parameters file.
5. Ensure that the pathname is correct for ALS_processing_functions.R.
6. Run GEO-TREES_process_ALS.R.

__TO DO:__

<ins> MAAP </ins>
- [ ] Implement code (copy_ALS_to_local_with_paws.R or Rajat's python script) to copy selected files from /_01_raw to /_02_input:
  > * read in a specified collection of LAZ files or a single file from /_01_raw and write to /_02_input.
  > * Optionally, read only selected attributes, to reduce size when there are many user-defined attributes related to provider post-processing.
  > * Optionally, filter the point cloud, e.g. keeping 1 point per n-by-n-by-n m voxel.
  > * Write to COPC, tiled to a given size (ideally 250 m).
  > * If possible, rename files to {site}_{Xmin}_{Ymin}.copc.laz.
- [ ] DPS jobs for ALS pipeline.
- [ ] Sync between NASA and ESA buckets. Is it working as intended?
- [ ] Thorough documentation for ALS data uploads to MAAP buckets.
- [ ] Meet with ESA MAAP side to discuss Nextcloud and third-party backup / upload cloud options. 

<ins> lasR </ins>
- [ ] Review code with JR or others to optimize processing speed.
- [ ] Convert all lidR functions to lasR:
  > * Convert functions metrics_scan_quality, f.quality_scan to lasR, requiring lasR metrics for proportion of return numbers, e.g. p_intermediate.
  > * Convert metrics_canopy to lasR, requiring lasR metrics for zcvrobust and VCI.
  > * Convert f.quadrats to lasR, requiring lasR replacement for lidR::plot_metrics. 

<ins> Pipeline </ins>
- [ ] Generate cropped DTM and CHM products within the extent of usable (non-masked) L3 products.
- [ ] Systematic benmarking for optimal noise classification parameters:
  > * Currently, combination SOR (low noise) and IVF (high, dense noise).
- [ ] Systematic benmarking and recommendations for optimal PTD angle parameters.
- [ ] Pipeline versioning. 
