# THE GEO-TREES PIPELINE
The GEO-TREES airborne laser scanning (ALS) processing pipeline consists of open-source code to processes LAS/LAZ files to produce GEO-TREES data products.
It is based on the Global Canopy Atlas (GCA, https://doi.org/10.1111/2041-210X.14416), relying heavily on lasR (https://r-lidar.github.io/lasR/index.html), lidR (https://r-lidar.github.io/lidRbook/), and terra (https://rspatial.github.io/terra/). It can be run locally or on the NASA/ESA Multi-Mission Algorithm and Analysis Platform (MAAP).

## STAGES
The pipeline is organized into three stages, which should be run in order. 

### <ins>STAGE_1_processing</ins>

STAGE_1 is an adaptation of the GCA. It takes raw point clouds as input and produces L1 products (processed point clouds), L2 products (derived rasters), and metadata. 

### <ins>STAGE_2_assessment</ins>

After initial processing is complete, the user uses STAGE_2 to perform three steps to assess the acquisition and processing: 

produce an automated __scan quality report__ to assess the scan characteristics (pulse density, scan angle, and overlap) of the ALS acquisition against GEO-TREES standards.

### <ins>STAGE_3_metrics</ins>

STAGE_3 produces L3 products (aggregated metrics describing canopy structure at the spatial resolution of biomass mapping). 

### <ins>STAGE_4_sync</ins>

STAGE_4 is only for users running the pipeline on NASA-ESA MAAP. It syncs selected folders of each acquisition from the local ALS_output directory to the same relative location in the GEO-TREES bucket, e.g.
```/home/jovyan/ALS_output/PanamaCanal/ALS/Helicopter_2023-05-27/_03_output/...```
to
```s3://nasa-maap-geotrees/PanamaCanal/ALS/Helicopter_2023-05-27/_03_output/...```

## RUNNING THE PIPELINE

1. **Clone the repository.** Clone or download the repository. You should have these files in the same folder:
   - `STAGE_1_processing.R`
   - `STAGE_2_assessment.R`
   - `STAGE_3_metrics.R`
   - `ALS_processing_functions_als2canopy.R`
   - `ALS_processing_functions_geotrees.R`

2. **Install the packages** (first time only). In the R console, run:

   ```r
   install.packages(c("lidR", "terra", "sf", "data.table", "rstudioapi"))
   install.packages("lasR", repos = c("https://r-lidar.r-universe.dev",
                                      "https://cloud.r-project.org"))
   ```

   If R later says a package is missing, install it with `install.packages()`.

3. **Organize and check your data.**
   - Make sure that the input `.laz` or `.las` files are all in one folder, that all come from the same acquisition, and that they share the same coordinate system.
   - Optionally, prepare a `_metadata.csv` (citation, website, contact, EPSG code, first and last acquisition dates), following the example supplied with the test data.

4. **Set key processing parameters.** Open `STAGE_1_processing.R` and change these under "Processing parameters":

   | Setting | What to enter |
   |---|---|
   | `name_job` | A short name for the run |
   | `type_file` | `"laz"` or `"las"` |
   | `dir_dataset` | The folder of the raw ALS data to process; _01_raw for GEO-TREES |
   | `dir_preprocessed_tiles` | The folder where the dataset will be tiled; _02_input for GEO-TREES  |
   | `dir_processed` | The folder where outputs will be written; _03_output for GEO-TREES  |
   | `tmpdir_processing` | A temporary folder on a local, unsynced drive |
   | `n_cores` | No more than your number of physical cores |

5. **Run STAGE_1_processing.** The run is finished when the `>` prompt returns without an error.

6. **Check the results.** In `dir_processed`, look for:
   - `summary.csv`
   - `_L1/` (point clouds)
   - `_L2/` (rasters)

   Open `dtm.tif` and `chm_lspikefree.tif` and look for holes or spikes.

7. **Run STAGE_2_assessment.** 

9. **Check the quality_scan_assessment document.** 

   Open `quality_scan_assessment_{site}.pdf` and see if the scan meets GEO-TREES standards.

10. **Run STAGE_3_metrics.** 

11. **Check the metrics.** 

   Open `L3/metrics_canopy_50m.tif` and see if values fall within expected ranges.

GENERAL TIPS FOR PROCESSING:
- A metadata file (_metadata.csv) should be provided: this file will be used
to update information that can not be directly extracted from the scan. Key
information is: data citation/website/contact + coordinate reference system
(EPSG code) + temporal acquisition range (minimum and maximum date). An
example is provided with the test data.

- The folder structure in which las/laz files are stored should reflect
the structure of the underlying acquisitions, i.e., a folder should only
contain las/laz files that have been acquired at the same site and during the
same time period and in the same coordinate system. The pipeline will separate
spatially distinct geo-units, but not check temporal ranges.

- None of the data files (laz/las) should have path lengths > 260 characters,
particularly when using multiple nested folders. Oddly, copy operations will
fail on Windows when this limit is exceeded, and there does not seem to be an
easy work-around.

- The temporary folder (tmpdir) where data are processed should never be on a
synchronized drive or external hard drive, otherwise processing might be slow

- When multi-processing, the maximum number of cores should be determined by
the number of physical cores, not logical ones. The script will check this and
throw a warning if not true. However, this warning can be safely ignored in
some cases where (virtual machines, cloud processing)

## DATA PRODUCTS
### <ins>DATA LEVELS</ins>

__L1 data__ are processed point clouds; tiled, classified LAZ files with normalized height stored in an attribute HAG (height above ground).  
__L2 data__ are rasters produced from the processed point cloud; digital surface models (DSM), digital terrain models (DTM), canopy height models (CHM), and layers describing characteristics of the scan (e.g. pulse density, scan angle).  
__L3 data__ are aggregated metrics describing canopy structure and topography, typically produced at the spatial resolution of aboveground biomass density mapping. 

### <ins>OUTPUT STRUCTURE</ins>

```
.
├── _INFO_.txt                    # pipeline description and version
├── _INFO_products.csv            # data dictionary for products
├── _INFO_summary_processing.csv  # data dictionary for summary_processing.csv
├── summary_processing.csv        # metadata, parameters and summary statistics
├── outline_localCRS.shp          # outline of the ALS acquisition, local CRS
├── outline_WGS84.shp             # outline of the ALS acquisition, WGS84
├── _L1/                          # Level 1: point clouds
│   ├── tiles/
│   │   └── {Xcenter}_{Ycenter}.laz         # classified points with HAG
│   ├── plots/
│   │   └── {Plot_name}.laz                 # points clipped to plots with 200 m buffer
│   └── quadrats/
│       └── {Quadrat_name}_{res}m.las       # voxel-thinned 1st returns, clipped to quadrats
├── _L2/                          # Level 2: rasters
│   ├── chm_highest.tif           # maximum normalized height in each cell
│   ├── chm_tin.tif               # dsm_tin - dtm, negative values set to 0
│   ├── chm_lspikefree.tif        # dsm_lspikefree - dtm, negative values set to 0
│   ├── dsm_highest.tif           # maximum 1st-return Z value in each cell
│   ├── dsm_tin.tif               # triangulation of 1st-return Z values
│   ├── dsm_lspikefree.tif        # spike-free surface from 1st-return Z values
│   ├── dtm.tif                   # terrain Z values from PTD ground classification
│   ├── classification.tif        # highest class value in each cell (layer c_max)
│   ├── quality_scan_initial.tif  # scan quality of the input data (see below)
│   ├── quality_scan.tif          # scan quality of the processed data (see below)
│   └── masks.tif                 # all masks combined, 1 m (see below)
├── _L3/                          # Level 3: derived metrics
│   ├── terrain_5m.tif                      # terrain variables, 5 m (see below)
│   ├── metrics_canopy_{res}m.tif           # canopy metrics, res = 50 and 100 m
│   ├── metrics_terrain_{res}m.tif          # terrain metrics, res = 50 and 100 m
│   ├── outline_{res}m.gpkg                 # outline of pixels with < 1% masked area
│   └── metrics_canopy_quadrats_{res}m.gpkg # metrics by quadrat of size res
└── custom/
    └── GCA/
        ├── dtm_provider.tif                # DTM from the supplied classification
        └── classification_provider.tif     # supplied classification
```

### <ins>MULTILAYER FILES</ins>

#### `_L2/quality_scan.tif` and `_L2/quality_scan_initial.tif`

| Layer | Description |
|-------|-------------|
| `a_min` | Minimum absolute scan angle (degrees) |
| `a_max` | Maximum absolute scan angle (degrees) |
| `a_mean` | Mean absolute scan angle (degrees) |
| `a_median` | Median absolute scan angle (degrees) |
| `a_range` | Range of absolute scan angles (degrees) |
| `n_points` | Number of points per 1 m cell |
| `n_1st` | Number of 1st returns per 1 m cell |
| `p_1st` | Proportion of 1st returns (0–1) |
| `d_points` | Point density within a 15 m radius (points / m²) |
| `d_1st` | Pulse (1st-return) density within a 15 m radius (pulses / m²) |
| `d_ground` | Ground and water return density within a 15 m radius (points / m²) |
| `d_lownoise` | Low noise density within a 15 m radius (points / m²) |
| `p_lownoise` | Low noise as a proportion of ground + low noise (0–1) |

#### `_L2/masks.tif`

| Layer | Description |
|-------|-------------|
| `mask_noground` | Areas with no ground points within a 15 m radius |
| `mask_unstabledtm` | Areas where `p_lownoise` > 1/3 |
| `mask_built` | Areas containing buildings or power infrastructure (classes 6, 13–17) |
| `mask_pd02` | Areas with < 2 pulses per m² |
| `mask_pd04` | Areas with < 4 pulses per m² |
| `mask_combined` | Areas flagged by any of the masks above |

#### `_L3/terrain_5m.tif`

| Layer | Description |
|-------|-------------|
| `elevation` | Elevation (m) |
| `slope` | Slope (degrees) |
| `eastness` | Slope-weighted eastness |
| `northness` | Slope-weighted northness |
| `tpi` | Topographic position index |
| `SA` | Ratio of surface area to planar area |

#### `_L3/metrics_terrain_{res}m.tif`

| Layer | Description |
|-------|-------------|
| `elevation_mean.dtm` | Mean elevation (m) |
| `slope_mean.dtm` | Mean slope (degrees) |
| `eastness_mean.dtm` | Mean slope-weighted eastness |
| `northness_mean.dtm` | Mean slope-weighted northness |
| `tpi_mean.dtm` | Mean topographic position index |
| `SA_mean.dtm` | Mean ratio of surface area to planar area |

#### `_L3/metrics_canopy_{res}m.tif`

| Layer | Description |
|-------|-------------|
| `zq99_chm` | 99th percentile of CHM values |
| `zq95_chm` | 95th percentile of CHM values |
| `zq90_chm` | 90th percentile of CHM values |
| `zq75_chm` | 75th percentile of CHM values |
| `zq50_chm` | Median of CHM values |
| `zq25_chm` | 25th percentile of CHM values |
| `zq10_chm` | 10th percentile of CHM values |
| `zmean_chm` | Mean of CHM values |
| `zmax_chm` | Maximum of CHM values |
| `zsd_chm` | Standard deviation of CHM values |
| `zcvrobust_chm` | Robust coefficient of variation of CHM values |
| `zskew_chm` | Skewness of CHM values |
| `zkurt_chm` | Kurtosis of CHM values |
| `crr_chm` | Canopy relief ratio of CHM values |
| `pzabove2_vox` | Percentage of voxelized 1st returns above 2 m |
| `pzabove5_vox` | Percentage of voxelized 1st returns above 5 m |
| `pzabove10_vox` | Percentage of voxelized 1st returns above 10 m |
| `vci_vox` | Vertical complexity index of voxelized 1st returns |
| `mask_combined` | Proportion of the cell that is masked (0–1) |
| `chm_coverage` | Percentage of the cell with CHM data |

<!--
#### `_L3/metrics_canopy_quadrats_{res}m.gpkg`

Contains the quadrat attributes, the `_chm` and `_vox` metrics above, `mask_combined`, and (if a terrain raster is supplied) the terrain metrics.
-->

DEVELOPERS:

  Fabian Jörg Fischer, Karl Montalban, Samuel Grubinger, Tommaso Jucker

ADDITIONAL CONTRIBUTORS TO DEVELOPMENT:

  Toby Jackson, Greg Vincent, Becky Morgan, Nicolas Labriere,
  Andres Gonzalez-Moreno, Jerome Chave, Maxime Rejou-Mechain,
  Jean-Romain Roussel

<!-- 
CITATION:

  Fischer, F. J., Jackson, T., Vincent, G., & Jucker, T. 2024.,
  Robust characterisation of forest structure from airborne laser",
  scanning — A systematic assessment and sample workflow for ecologists.",
  Methods in Ecology and Evolution. https://doi.org/10.1111/2041-210"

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
-->
