# functions for the GEO-TREES ALS processing pipeline 

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate metrics describing scan quality #####################################
metrics_scan_quality = function(z = Z, 
                                a = ScanAngle, 
                                rn = ReturnNumber, 
                                nr = NumberOfReturns, 
                                #Classification, 
                                #quantiles = c(.25, .5, .75, 1), 
                                res = 5) {

    # define all variables as NA to start
    a_min = NA_real_
    a_max = NA_real_
    a_mean = NA_real_
    a_median = NA_real_
    a_iqr = NA_real_
    n_points = NA_real_
    n_1st = NA_real_
    # density_ground = NA_real_
    # density_vox_q25 = NA_real_
    # density_vox_q50 = NA_real_
    # density_vox_q75 = NA_real_
    p_1st = NA_real_
    p_single = NA_real_
    p_intermediate = NA_real_
    # p_ground = NA_real_

    a = as.numeric(a)
    a = a[rn > 0 & nr > 0 & rn <= nr & !is.na(a) & is.finite(a)]
    
    # if there are scan angle values, compute scan angle metrics
    if (length(a) > 0) {
        
        # absolute scan angle
        a_abs = abs(as.numeric(a))
    
        # descriptive statistics of scan angle
        a_min = min(a_abs)
        a_max = max(a_abs)
        a_mean = mean(a_abs)
        a_median = median(a_abs)
        a_iqr = IQR(a_abs)
        }
    
    # area of each grid cell in meters (res squared)
    res_area = res * res

    # retain only valid returns
    z = z[rn > 0 & nr > 0 & rn <= nr]

    # if there are valid z values
    if (length(z) > 0) {
    
        # the number of points
        n_points = length(z)
        n_1st = length(z[rn == 1])
        # n_ground = length(z[Classification %in% c(2, 9)])
    
        # the proportion of 1st, single, and intermediate returns
        p_1st = (n_1st / n_points) * 100
        p_single = (length(z[nr == 1]) / n_points) * 100 
        p_intermediate = (length(z[rn > 1 & rn < nr]) / n_points) * 100
        # proportion of points classified as ground or water (classes 2 and 
        # p_ground = (n_ground / n_points) * 100 
        
        # # density of points
        # density_points = n_points / res_area
        # # density of pulses (1st returns) 
        # density_1st = n_1st / res_area
        # # density of ground retruns
        # # density_ground = n_ground / res_area
        
        # # assign all values to a vertical bin (voxel), starting from the maximum value
        # z_integers = ceiling(z)
        # 
        # # drop voxels containing only a single point
        # z_integers_duplicated = z_integers[duplicated(z_integers)]
        # 
        # # vector of vertical bins
        # z_unique = unique(z_integers_duplicated)
        }
    
    # # if there are less than 4 vertical bins, don't compute quartiles
    # if (length(z_unique) >= 4) {
    # 
    #     # quartiles of the vertical bins
    #     z_quantiles = quantile(z_unique, quantiles)
    #     
    #     # counts below quartiles, number of points in bottom quarter, bottom half, bottom three quarters of voxel
    #     density_vox_q25 = length(z[z < z_quantiles[1]]) / res_area
    #     density_vox_q50 = length(z[z < z_quantiles[2]]) / res_area
    #     density_vox_q75 = length(z[z < z_quantiles[3]]) / res_area
    # }
    
    return(list(a_min = as.numeric(a_min),
                a_max = as.numeric(a_max),
                a_mean = as.numeric(a_mean),
                a_median = as.numeric(a_median),
                a_iqr = as.numeric(a_iqr), 
                n_points = as.integer(n_points),
                n_1st = as.integer(n_1st),
                # density_ground = density_ground,
                # density_vox_q25 = density_vox_q25,
                # density_vox_q50 = density_vox_q50,
                # density_vox_q75 = density_vox_q75,
                p_1st = as.integer(p_1st),
                p_single = as.integer(p_single),
                p_intermediate = as.integer(p_intermediate)#,
                # p_ground = p_ground
                ))
                
}



#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# return the bincentile, the proportion of points below a percentile of the range of point heights ####
# x is a vector of values, y is a vector of percentiles
bincentiles = function(x, y) {

    # produce a bincentile value from a vector of Z values and a percentile
    f = function(y) { return( 
        (length(x[x < y]) / length(x)) * 100
    )}

    # apply the bincentile function for each percentile
    lapply(y, FUN = f)
}

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# The same metrics are produced from the CHM and from the point cloud: 
#   type = "names" returns the names of the metrics (the same for the CHM and the point cloud), followed by the suffix
#   type = "chm" computes the metrics from a vector of CHM values (returns a numeric vector, for terra)
#   type = "las" computes the metrics from a vector of point heights (HAG; returns a list, for lidR)
# z0 is the canopy threshold: only values above z0 are used; NA to use all values >= 0
metrics_canopy = function (z, z0 = 0, type = c("las", "chm", "names"), suffix = NULL) 
{
  
  type = match.arg(type)
  
  # names of the metrics, identical for the CHM and the point cloud
  metric_names = c("zq99", "zq95", "zq90", "zq75", "zq50", "zq25", "zq10",
                   "zb90", "zb75", "zb50", "zb25", "zb10",
                   "zmean", "zmax", "zsd", "zcvrobust", "zskew", "zkurt", "crr",
                   "pzabove2", "pzabove5", "pzabove10", "vci")
  
  if (type == "names") return(paste0(metric_names, suffix))
  
  # start with all metrics missing
  m = stats::setNames(rep(NA_real_, length(metric_names)), metric_names)
  
  # drop NA and belowground values
  z = z[!is.na(z) & z >= 0]
  
  # for a canopy threshold, retain only values above the threshold
  if (!is.na(z0)) {
    z = z[z > z0] 
  }
  
  zn = length(z)
  
  if (zn > 0) {
    
    zmax = max(z)
    zmin = min(z)
    zmean = mean(z)
    zsd = if (zn > 1) sd(z) else NA_real_
    zcv = zsd / zmean
    
    # percentiles
    probs = c(0.99, 0.95, 0.9, 0.75, 0.5, 0.25, 0.1)
    m[paste0("zq", probs * 100)] = stats::quantile(z, probs, names = FALSE)
    
    # bincentiles: the percentage of values below a percentile of the range of heights (0 to zmax)
    probs_b = c(0.9, 0.75, 0.5, 0.25, 0.1)
    m[paste0("zb", probs_b * 100)] = vapply(probs_b * zmax, 
                                            function(b) mean(z < b) * 100, 
                                            numeric(1))
    
    # dispersion
    m["zmean"] = zmean
    m["zmax"] = zmax
    m["zsd"] = zsd
    m["zcvrobust"] = sqrt(zcv^2 / (1 + zcv^2))
    m["zskew"] = (sum((z - zmean)^3) / zn) / (sum((z - zmean)^2) / zn)^(3/2)
    m["zkurt"] = zn * sum((z - zmean)^4) / (sum((z - zmean)^2)^2)
    m["crr"] = (zmean - zmin) / (zmax - zmin)
    
    # percentage of values above 2, 5, and 10 m
    m["pzabove2"] = mean(z > 2) * 100
    m["pzabove5"] = mean(z > 5) * 100
    m["pzabove10"] = mean(z > 10) * 100
    
    # vertical complexity index: lidR::entropy normalizes to the local maximum height
    m["vci"] = tryCatch(lidR::entropy(z = z, by = 1, zmax = NULL), 
                        error = function(e) NA_real_)
  }
  
  # undefined values (e.g., crr when all values are equal) are returned as NA
  m[!is.finite(m)] = NA_real_
  
  # terra::aggregate and terra::extract need a vector; lidR needs a list
  if (type == "chm") return(m)
  return(as.list(m))
  
}

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # canopy metrics, partially relying on lidRmetrics ###########################
# metrics_canopy = function (z, zmin = 2, type = "las")
# {
# 
#     # drop NA and belowground points
#     z = z[!is.na(z) & z >= 0]
# 
# 
#     m_lad = c(lidRmetrics::metrics_lad(z = z, dz = 1, k = 0.5, z0 = 1),
#               lidRmetrics::metrics_percabove(z = z, threshold = c(1, 2, 3, 5, 10)))
# 
#     # for a canopy threshold, retain only points above the threshold
#     if (!is.na(zmin)) {
#         z = z[z >= zmin]
#     }
# 
#     z_min = NA_real_
#     z_mean = NA_real_
#     z_max = NA_real_
#     z_sd = NA_real_
#     z_cv = NA_real_
#     # z_entropy = NA_real_
#     VCI = NA_real_
#     CRR = NA_real_
#     z_skew = NA_real_
#     z_kurt = NA_real_
# 
#     z_n = length(z)
# 
#     if (z_n > 0) {
# 
#         z_max = max(z)
#         z_min = min(z)
#         z_mean = mean(z)
#         z_sd = sd(z)
#         z_cv = z_sd / z_mean
# 
#         z_skew = (sum((z - z_mean)^3)/z_n)/(sum((z -
#             z_mean)^2)/z_n)^(3/2)
#         z_kurt = z_n * sum((z - z_mean)^4)/(sum((z -
#             z_mean)^2)^2)
# 
#         # within a pixel, lidR::entropy returns VCI, as it is normalized to the local max
#         VCI = lidR::entropy(z, by = 1)
#         CRR = (z_mean - z_min)/(z_max - z_min)
# 
# 
#         }
# 
#     m_disp = as.list(c(z_mean = z_mean,
#                        z_sd = z_sd,
#                        z_cv = z_cv,
#                        z_skew = z_skew,
#                        z_kurt = z_kurt,
#                        VCI = VCI,
#                        CRR = CRR))
# 
#     probs = c(0.1, 0.25, 0.5, 0.75, .9, 0.95, 0.99)
#     m_zq = as.list(stats::quantile(z, probs))
#     names(m_zq) = paste0("zq", probs * 100)
# 
#     # bincentiles
#     probs_b = c(0.1, 0.25, 0.5, 0.75, .9)
#     b = probs_b * z_max
#     # zq <- as.list(dplyr::cume_dist(z, b)
# 
#     m_zb = as.list(bincentiles(z, b))
#     names(m_zb) = paste0("zb", probs_b * 100)
# 
#     m = c(m_zq,
#              m_zb,
#              m_disp,
#             m_lad
#          )
# 
#     # for CHM metrics, names must be unlisted
#     if (type == "chm") {
# 
#         return(unlist(m))
# 
#         } else {
# 
#         # only produce zmax from the CHM
#         return(m)
# 
#         }
# 
# }

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# aggregate topographic values to a coarser resolution #########################
# performed on a raster with names elevation, slope, eastness, northness, TPI, SA
aggregate_metrics_terrain = function(x, reso) {

    
    # mean, sd, min, and max values for all variables 
    m_mean = x |> 
        aggregate(fact = reso, fun = "mean", na.rm = TRUE)
    names(m_mean) = paste0(names(m_mean), "_mean.dtm")

    # m_sd = x |> 
    #     aggregate(fact = reso, fun = "sd", na.rm = TRUE)
    # names(m_sd) = paste0(names(m_sd), "_sd.dtm")
    # 
    # m_min = x |> 
    #     aggregate(fact = reso, fun = "min", na.rm = TRUE)
    # names(m_min) = paste0(names(m_min), "_min.dtm")
    # 
    # m_max = x |> 
    #     aggregate(fact = reso, fun = "max", na.rm = TRUE)
    # names(m_max) = paste0(names(m_max), "_max.dtm")

    # reorder the columns to go elevation, slope, eastness, northness, TPI, SA
    m = c(m_mean#, m_sd, m_min, m_max
          ) |>    
        dplyr::relocate(starts_with("SA")) |>
        dplyr::relocate(starts_with("TPI")) |>
        dplyr::relocate(starts_with("northness")) |>
        dplyr::relocate(starts_with("eastness")) |>
        dplyr::relocate(starts_with("slope")) |>
        dplyr::relocate(starts_with("elevation"))
    
    return(m)

    }

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# produce canopy_metrics from a chm ################################
# performed on a chm with a single layer
aggregate_metrics_chm = function(x, reso) {

    m_max = x |> 
            aggregate(fact = reso, fun = "max", na.rm = TRUE)
    names(m_max) = "z_max.chm"
    
    m_rumple = x |> 
            MultiscaleDTM::SurfaceArea() |>
            aggregate(fact = reso, fun = "mean", na.rm = TRUE)
    names(m_rumple) = "rumple.chm"

    m_rumple_norm = m_rumple / m_max
    names(m_rumple_norm) = "rumple_norm.chm"

    m = c(m_max, m_rumple, m_rumple_norm)

    return(m)
}




# #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # generate quality layers describing the scan ##################################
# f.quality_scan = function(path_quality_scan,
#                           path_02_input,
#                           CRS_site,
#                           opt_chunk,
#                           opt_res,
#                           opt_filter) {
# 
# 
#   # # write LAX files if they don't exist
#   # exec(write_lax(), on = path_02_input)
# 
#   # read in the input files as a LAScatalog
#   CTG = suppressMessages(lidR::readLAScatalog(path_02_input))
#   # drop empty chunks
#   CTG = CTG[CTG$Number.of.point.records > 0]
#   # set the coordinate reference system
#   lidR::st_crs(CTG) = CRS_site
# 
#   # # set the chunk size to something memory safe
#   # opt_chunk_size(CTG) = opt_chunk
#   # opt_chunk_buffer(CTG) = opt_res
#   opt_select(CTG) = "xyzanr"
#   opt_filter(CTG) = opt_filter
# 
#   # run in parallel
#   future::plan(multisession, workers = opt_cores)
# 
#   # generate the metrics for each subset of points
#   m = suppressWarnings(
#     lidR::pixel_metrics(CTG,
#                        ~metrics_scan_quality(z = Z,
#                                              a = get(opt_scan),
#                                              rn = ReturnNumber,
#                                              nr = NumberOfReturns,
#                                              #Classification = Classification,
#                                              res = opt_res),
#                        res = opt_res)
#   ) 
#   # |>
#   #   # convert to a spatraster; grid_metrics returns a rasterstack from the raster package; names won't be written correctly to TIF format
#   #   terra::rast()
#   
#   # define a circular window with a 15 m radius
#   window = terra::focalMat(m,
#                            d = 15,
#                            type = "circle",
#                            fillNA = TRUE)
# 
#   d = m %>%
#     tidyterra::select(n_1st, n_points) %>%
#     terra::ifel(is.na(.), 0, .) %>%
#     terra::focal(w = window,
#                  fun = "sum",
#                  na.policy = "omit",
#                  na.rm = TRUE,
#                  fillvalue = 0) %>%
#     tidyterra::rename("d_1st" = "n_1st",
#                       "d_points" = "n_points")
# 
#   quality_scan = c(m, d)
# 
#   # save the metrics
#   terra::writeRaster(quality_scan, filename = path_quality_scan,
#                      filetype = "COG", 
#                      datatype = "FLT4S",
#                      gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#                      overwrite = TRUE)
# }



# #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# produce the outline of the acquisition, as a gpkg ############################
f.outline = function(
    path_outline_localCRS,
    path_outline_WGS84,
    path_quality_scan
) {
    
  quality_scan = terra::rast(path_quality_scan)
  
  # # old method. very slow for larger areas!!
  # # the number of points layer
  # outline = quality_scan$n_points %>%
  #   # add a buffer to make sure that edge cells are not eliminated in the next step
  #   terra::extend(c(1, 1, 1, 1)) %>%
  #   # to reduce size, only boundary pixels, where NA and non-NA meet
  #   terra::boundaries(inner = FALSE) %>%
  #   # drop non-boundary pixels
  #   tidyterra::filter(n_points == 1) %>%
  #   # convert the pixels to points
  #   terra::as.points(na.rm=TRUE, values=FALSE) %>%
  #   # produce a concave hull of the points, without holes
  #   terra::hull(type = "concave_length", param = 50, allowHoles = FALSE) %>%
  #   # convert to an sf object
  #   sf::st_as_sf()
  
  # outline of areas with at least 4 pulses per m2
  outline_localCRS = quality_scan$d_1st %>%
    # # round values up
    # ceiling() %>%
    # all non-zero values to 1
    terra::clamp(lower = 4, values = FALSE) %>% 
    terra::clamp(upper = 4, values = TRUE)  %>%
    # convert to polygons
    terra::as.polygons(aggregate = TRUE) %>% 
    # convert to sf
    sf::st_as_sf(crs = CRS_site) %>% 
    # # make sure you have a multipolygon and not a geometrycollection
    sf::st_collection_extract("POLYGON") |>
    sf::st_cast("MULTIPOLYGON")
  
  # save the GPKG of the study area
  sf::st_write(obj = outline_localCRS,
               dsn = path_outline_localCRS,
               delete_dsn = TRUE)
  
  outline_WGS84 = outline_localCRS %>% 
    st_transform(crs = 4326)
  
  # save the GPKG of the study area
  sf::st_write(obj = outline_WGS84,
               dsn = path_outline_WGS84,
               delete_dsn = TRUE)
  }


#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate rasters from the provider's classification ##########################
f.rasters_initial = function(
    input_pipeline = NULL,
    path_02_input,
    path_dtm,
    # CRS_site,
    path_classification_provider,
    path_quality_scan,
    # opt_chunk,
    # opt_select,
    opt_cores,
    opt_filter
) {
  PIPELINE = lasR::reader_las(filter = opt_filter) +
  if (!is.null(input_pipeline)){
    initial_step = input_pipeline
  }
  else{
    initial_step = lasR::reader_las(filter = opt_filter) 
  }
  
  PIPELINE = initial_step +

    # lasR::set_crs(CRS_site) +
    
    # lasR::dtm(res = 1, ofile = path_dtm_provider) +
    
    (tri = triangulate(max_edge = 100, filter = lasR::keep_ground_and_water())) +
    
    # dtm_provider, RUN$rasterize
    lasR::rasterize(res = 1, operators = tri, ofile = path_dtm) +
    
    # # write COG, ready to be implemented when JR releases it
    # lasR::write_cog(dtm, ofile = path_dtm_provider, resampling = "bilinear") +
    
    # quality_scan metrics, RUN$rasterize.1
    lasR::rasterize(1, operators = c("|a|_min", "|a|_max", "|a|_mean", "|a|_median",
                                     "z_count"),
                    filter = "") +
    
    # # quality_scan metrics (use i so that the)
    # lasR::rasterize(c(1, 15), operators = c("i_count")) +

    # quality_scan metrics, RUN$rasterize.2
    lasR::rasterize(1, operators = c("z_count"),
                            filter = lasR::keep_first()) +

    # number of ground, RUN$rasterize.3, count to be divided later
    lasR::rasterize(1, operators = c("z_count"),
                              filter = lasR::keep_ground_and_water()) +
    
    # count the number of low noise points in each cell, RUN$rasterize.4
    # from the PTD classification OR from provider's, which has a different meaning
    lasR::rasterize(1, "z_count",
                    filter = keep_class(7)) +
    
    # retain the highest point for classification raster
    lasR::filter_with_grid(1, operator = "max") +
    
    # classification_provider, RUN$rasterize.5
    lasR::rasterize(1, operators = "c_max", filter = "", ofile = path_classification_provider)
  
    # # write COG
    # lasR::write_cog(c_max, ofile = path_classification_provider, resampling = "bilinear")
  
  CTG = suppressMessages(lidR::readLAScatalog(path_02_input))
  # # drop empty chunks
  CTG = CTG[CTG$Number.of.point.records > 0]
  
  # # chunk size
  # opt_chunk_size(CTG) = opt_chunk
  # read in only classification
  opt_select(CTG) = "xyzc"
  
  # run the pipeline
  RUN = lasR::exec(PIPELINE,
                   on = CTG,
                   ncores = concurrent_files(opt_cores),
                   progress = TRUE)
  
  # rename layers before combining
  names(RUN$rasterize.1) = c("a_min", "a_max", "a_mean", "a_median", "n_points")
  names(RUN$rasterize.2) = c("n_1st")
  names(RUN$rasterize.3) = c("n_ground")
  names(RUN$rasterize.4) = c("n_lownoise")
  # replace NaN with 0
  RUN$rasterize.3[is.nan(RUN$rasterize.3) & RUN$rasterize.1$n_points >= 0] <- 0
  RUN$rasterize.4[is.nan(RUN$rasterize.4) & RUN$rasterize.1$n_points >= 0] <- 0
  
  # define a circular window with a 15 m radius
  window = terra::focalMat(RUN$rasterize.1,
                           d = 15,
                           type = "circle",
                           fillNA = TRUE)
  
  # p_lownoise = RUN$rasterize.4 / (RUN$rasterize.3 + RUN$rasterize.4)
  # names(p_lownoise) = "p_lownoise"
  
  d = c(RUN$rasterize.1, RUN$rasterize.2, RUN$rasterize.3, RUN$rasterize.4) %>%
    tidyterra::select(n_1st, n_points, n_ground, n_lownoise) %>%
    terra::ifel(is.na(.), 0, .) %>%
    terra::focal(w = window,
                 fun = "sum",
                 na.policy = "omit",
                 na.rm = TRUE,
                 fillvalue = 0) %>%
    tidyterra::rename("d_1st" = "n_1st",
                      "d_points" = "n_points",
                      "d_ground" = "n_ground",
                      "d_lownoise" = "n_lownoise")
  
  d = terra::mask(d, d[["d_points"]] > 0, maskvalues = FALSE)
  
  quality_scan = c(RUN$rasterize.1, RUN$rasterize.2, RUN$rasterize.3, RUN$rasterize.4, d)

  quality_scan$p_lownoise = quality_scan$d_lownoise / (quality_scan$d_ground + quality_scan$d_lownoise)
  
  # add the range of scan angles
  quality_scan$a_range = quality_scan$a_max - quality_scan$a_min
  
  # add proportion of 1st returns
  quality_scan$p_1st = quality_scan$n_1st / quality_scan$n_points
  
  
  # reorder layers (replaces relocate)
  quality_scan = quality_scan[[c("a_min", "a_max", "a_mean", "a_median", "a_range",
                                 "n_points", "n_1st", "p_1st", "d_points", "d_1st", "d_ground", 
                                 "d_lownoise", "p_lownoise")]]
  
  # save the metrics
  terra::writeRaster(quality_scan, filename = path_quality_scan,
                     filetype = "COG", 
                     datatype = "FLT4S",
                     gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                     overwrite = TRUE)
}


#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# classify the point cloud and produce L1 and L2 outputs #######################
f.dsm = function(
    resolution,
    path_L1_tiles,
    # CRS_site,
    # opt_ivf,
    # opt_ptd,
    path_dtm,
    path_dsm_highest,
    path_dsm_tin,
    path_dsm_lspikefree,
    # path_classification,
    # opt_attributes,
    opt_cores,
    # path_quality_scan,
    path_chm_highest,
    path_chm_tin,
    path_chm_lspikefree
) {
  
  PIPELINE = lasR::reader_las(filter = c(lasR::keep_first(), lasR::drop_noise())) + 
    
    # dsm_highest.tif; the maximum Z value in each cell
    lasR::rasterize(res = resolution, operators = "max") +
    
    # generate a triangulation of first returns
    (tri = lasR::triangulate()) +
    
    # dsm_tin.tif; the maximum Z value in each cell
    lasR::rasterize(resolution, operators = tri) +
    
    # dsm_lspikefree.tif: triangulation of Z values from spike-free algorithm
    lasR::spikefree(
      res = resolution,
      # locally adaptive from Fischer et al.
      freeze_distance = 0,
      height_buffer = 0.5)
    
    # # retain the highest point for the classification raster
    # lasR::filter_with_grid(1, operator = "max") +
    # 
    # # classification.tif; workflow classification of each cell
    # lasR::rasterize(1, operators = "c_mode",
    #                 filter = "",
    #                 ofile = path_classification)
    
    
  CTG = suppressMessages(lidR::readLAScatalog(path_L1_tiles))
  # drop empty chunks
  CTG = CTG[CTG$Number.of.point.records > 0]
  
  # run the pipeline         
  RUN = lasR::exec(PIPELINE,
                   on = CTG,
                   ncores = concurrent_files(opt_cores),
                   progress = TRUE)
  
  dtm = terra::rast(path_dtm)
  
  # crop the DSMs to areas with pulse density >= 2
  dsm_highest = RUN$rasterize %>% 
    terra::crop(dtm, mask = TRUE, extend=T)
  # fix the name of the raster layer
  terra::set.names(dsm_highest, "dsm_highest")
  # write the raster to the _L2 folder
  terra::writeRaster(dsm_highest,
                     filename =  path_dsm_highest,
                     filetype = "COG", 
                     datatype = "FLT4S",
                     gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                     overwrite = TRUE)
  
  dsm_tin = RUN$rasterize.1 %>% 
    terra::crop(dtm, mask = TRUE, extend=T)
  # fix the name of the raster layer
  terra::set.names(dsm_tin, "dsm_tin")
  # write the raster to the _L2 folder
  terra::writeRaster(dsm_tin,
                     filename =  path_dsm_tin,
                     filetype = "COG", 
                     datatype = "FLT4S",
                     gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                     overwrite = TRUE)
  
  dsm_lspikefree = RUN$spikefree %>% 
    terra::crop(dtm, 
                mask = TRUE, 
                extend=T)
  # fix the name of the raster layer
  terra::set.names(dsm_lspikefree, "dsm_lspikefree")
  # write the raster to the _L2 folder
  terra::writeRaster(dsm_lspikefree,
                     filename =  path_dsm_lspikefree,
                     filetype = "COG", 
                     datatype = "FLT4S",
                     gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                     overwrite = TRUE)
  
  # chm_highest.tif; the maximum normalized Z value (HAG) in each cell
  chm_highest = (dsm_highest - dtm) %>% 
    terra::clamp(lower = 0, values = TRUE)
  # fix the name of the raster layer
  terra::set.names(chm_highest, "chm_highest")
  # write the raster to the _L2 folder
  writeRaster(chm_highest, 
              filename =  path_chm_highest,
              filetype = "COG", 
              datatype = "FLT4S",
              gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
              overwrite = TRUE)
  
  # chm_tin; triangulation of 1st-return HAG values in each cell
  chm_tin = (dsm_tin - dtm) %>% 
    terra::clamp(lower = 0, values = TRUE)
  # fix the name of the raster layer
  terra::set.names(chm_tin, "chm_tin")
  # write the raster to the _L2 folder
  writeRaster(chm_tin, 
              filename = path_chm_tin,
              filetype = "COG", 
              datatype = "FLT4S",
              gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
              overwrite = TRUE)
  
  # chm_lspikefree.tif; triangulation of HAG from spike-free algorithm
  chm_lspikefree = (dsm_lspikefree - dtm) %>% 
    terra::clamp(lower = 0, values = TRUE)
  # fix the name of the raster layer
  terra::set.names(chm_lspikefree, "chm_lspikefree")
  # write the raster to the _L2 folder
  writeRaster(chm_lspikefree, 
              filename = path_chm_lspikefree,
              filetype = "COG", 
              datatype = "FLT4S",
              gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
              overwrite = TRUE)
}



# #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # classify the point cloud and produce L1 and L2 outputs #######################
# f.classify = function(
#     path_L1_tiles,
#     opt_filter,
#     # CRS_site,
#     opt_ivf,
#     opt_ptd,
#     path_dtm,
#     path_dsm_highest,
#     path_dsm_tin,
#     path_dsm_lspikefree,
#     path_classification,
#     path_02_input,
#     opt_chunk,
#     opt_attributes,
#     opt_cores,
#     path_quality_scan,
#     path_chm_highest,
#     path_chm_tin,
#     path_chm_lspikefree
# ) {
# 
#     
#   ###############################################
#   # reset or keep provider's noise classification
#   if (opt_reset_noise == TRUE) {
#     opt_noise = 
#       # reset provider's classification to 1
#       lasR::edit_attribute(filter = "Classification %in% 7 18", attribute = "Classification", value = 1)
#     } else {
#     opt_noise = 
#       # set provider's noise classification to class 19 (high noise)
#       edit_attribute(filter = "Classification %in% 7 18", attribute = "Classification", value = 19)
#   }
#   
#   PIPELINE = lasR::reader_las(filter = opt_filter_read) + 
#     
#     # either keep provider's noise classification or reset it to class 1
#     opt_noise +
#     
#     # reset points not classified as water or built environment
#     lasR::edit_attribute(filter = lasR::drop_class(c(6, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18)),
#                          attribute = "Classification", 
#                          value = 1) +
#     
#     
#     # # classify points far below sea level as noise
#     # # sometimes very dense clumps of noise can appear below ground
#     # edit_attribute(filter = "Z < -10", attribute = "Classification", value = 18) +
#     
#     # classify points as noise if there are fewer than 100 points within their 27 adjacent
#     # thin slice voxels; this filter is for persistent, dense, high and belowground noise.
#     # classify as 19 because two subsequent noise classification steps produce empty tiles in lasR
#     lasR::classify_with_ivf(res = opt_ivf[[1]], n = opt_ivf[[2]], class = 18L) +
#     
#     # # classify points as noise with the statistical outlier filter
#     lasR::classify_with_sor(k = 48, m = 12, class = 18L) +
#     
#     # change class 19 (provider's noise classification) to class 18 (high noise)
#     edit_attribute(filter = "Classification == 19", attribute = "Classification", value = 18) +
#     
#     # classify ground returns with the progressive TIN densification
#     lasR::classify_with_ptd(
#       res = opt_ptd[[1]], #25,
#       angle = opt_ptd[[2]],
#       distance = opt_ptd[[3]],
#       filter = drop_noise(),
#       spacing = opt_ptd[[4]], #0.25,
#       class = 2L
#     ) +
#     
#     # add HAG, the height above ground for all points
#     lasR::hag() +
#     
#     # classify impossibly tall points as high noise
#     # sometimes very dense clumps of noise can appear high above the ground
#     # 115 m, world's tallest trees
#     edit_attribute(filter = "HAG > 115", attribute = "Classification", value = 18) +
#     
#     # write the point clouds with ground and noise points classified
#     lasR::write_copc(path_L1_tiles #paste0(path_L1_tiles, "/*.copc.laz")
#     ) +
#     
#     # scan_quality raster again, for filtered points, angle and pulse density 
#     # scan_quality
#     # classification
#     # dtm
#     # d_ground
#     
#     # # dtm_provider; terrain Z values from triangulation of data provider’s classification
#     # lasR::dtm(res = 1
#     # ) +
#     
#     # dsm_highest.tif; the maximum Z value in each cell
#     lasR::rasterize(res = 1,
#                     operators = "max",
#                     filter = c(lasR::keep_first()#, lasR::drop_noise()
#                                )
#     ) +
#     
#     # generate a triangulation of first returns
#     (tri = lasR::triangulate(filter = c(lasR::keep_first()#, lasR::drop_noise()
#                                         ))) +
#     
#     # dsm_tin.tif; the maximum Z value in each cell
#     lasR::rasterize(1,
#                     operators = tri
#                     ) +
#     
#     # dsm_lspikefree.tif: triangulation of Z values from spike-free algorithm
#     lasR::spikefree(
#       res = 1,
#       # locally adaptive from Fischer et al.
#       freeze_distance = 0,
#       height_buffer = 0.5,
#       filter = c(lasR::keep_first(), lasR::drop_noise())
#     ) +
#     
#     # # retain the highest point for the classification raster
#     # lasR::filter_with_grid(1, operator = "max") +
#     # 
#     # # classification.tif; workflow classification of each cell
#     # lasR::rasterize(1, operators = "c_mode",
#     #                 filter = "",
#     #                 ofile = path_classification)
#   
#   
#   CTG = suppressMessages(lidR::readLAScatalog(path_02_input))
#   # drop empty chunks
#   CTG = CTG[CTG$Number.of.point.records > 0]
# 
#   # # chunk size
#   # opt_chunk_size(CTG) = opt_chunk
#   # # read in only selected attributes
#   # opt_select(CTG) = opt_attributes
#   # # buffer size
#   # opt_chunk_buffer(CTG) = 25
#   
#   # run the pipeline         
#   RUN = lasR::exec(PIPELINE,
#                    on = CTG,
#                    ncores = concurrent_files(opt_cores),
#                    progress = TRUE)
#   
#   # read in the scan quality raster, retain pixels with local pulse density >= 2
#   quality_scan_mask = terra::rast(path_quality_scan, lyrs = "d_1st") %>% 
#     terra::clamp(lower = 4, values = FALSE)
#   
#   # crop the DTM to areas with pulse density >= 2
#   dtm = RUN$rasterize %>% 
#     terra::crop(quality_scan_mask, 
#                 mask = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(dtm, "dtm")
#   # write the raster to the _L2 folder
#   writeRaster(dtm,
#               filename =  path_dtm,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
#   # crop the DSMs to areas with pulse density >= 2
#   dsm_highest = RUN$rasterize.1 %>% 
#     terra::crop(quality_scan_mask, 
#                 mask = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(dsm_highest, "dsm_highest")
#   # write the raster to the _L2 folder
#   writeRaster(dsm_highest,
#               filename =  path_dsm_highest,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
#   dsm_tin = RUN$rasterize.2 %>% 
#     terra::crop(quality_scan_mask, 
#                 mask = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(dsm_tin, "dsm_tin")
#   # write the raster to the _L2 folder
#   writeRaster(dsm_tin,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
#   dsm_lspikefree = RUN$spikefree %>% 
#     terra::crop(quality_scan_mask, 
#                 mask = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(dsm_lspikefree, "dsm_lspikefree")
#   # write the raster to the _L2 folder
#   writeRaster(dsm_lspikefree, 
#               filename =  path_dsm_lspikefree,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
#   # chm_highest.tif; the maximum normalized Z value (HAG) in each cell
#   chm_highest = (dsm_tin - dtm) %>% 
#     terra::clamp(lower = 0, values = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(chm_highest, "chm_highest")
#   # write the raster to the _L2 folder
#   writeRaster(chm_highest, 
#               filename =  path_chm_highest,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
#   # chm_tin; triangulation of 1st-return HAG values in each cell
#   chm_tin = (dsm_tin - dtm) %>% 
#     terra::clamp(lower = 0, values = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(chm_tin, "chm_tin")
#   # write the raster to the _L2 folder
#   writeRaster(chm_tin, 
#               filename = path_chm_tin,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
#   # chm_lspikefree.tif; triangulation of HAG from spike-free algorithm
#   chm_lspikefree = (dsm_lspikefree - dtm) %>% 
#     terra::clamp(lower = 0, values = TRUE)
#   # fix the name of the raster layer
#   terra::set.names(chm_lspikefree, "chm_lspikefree")
#   # write the raster to the _L2 folder
#   writeRaster(chm_lspikefree, 
#               filename =  path_chm_lspikefree,
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   }
# 
# 
# #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# # produce ground quality raster ################################################
# 
# f.quality_ground = function (
#     path_quality_ground,
#     path_L1_tiles,
#     path_classification,
#     opt_buffer,
#     opt_select,
#     opt_cores
# ) {
#   
#   PIPELINE = lasR::reader_las(filter = opt_filter) +
#     
#     # count the number of ground points in each cell
#     # from the PTD classification
#     lasR::rasterize(1, "z_count",
#                     filter = keep_class(c(2, 9))) +
#     # count the number of low noise points in each cell
#     # from the PTD classification
#     lasR::rasterize(1, "z_count",
#                     filter = keep_class(7))
#   
#   # read in the L1 processed point clouds
#   CTG = suppressMessages(lidR::readLAScatalog(path_L1_tiles))
#   # drop empty chunks
#   CTG = CTG[CTG$Number.of.point.records > 0]
#   
#   # chunk size
#   lidR::opt_chunk_buffer(CTG) = 1
#   
#   # read in only classification
#   opt_select(CTG) = "xyzc"
#   
#   # run the pipeline
#   RUN = lasR::exec(PIPELINE,
#                    on = CTG,
#                    ncores = concurrent_files(opt_cores),
#                    progress = TRUE)
#   
#   # define a circular window with a 25 m radius
#   window = terra::focalMat(RUN[[1]], 
#                            d = 15, 
#                            type = "circle", 
#                            fillNA = TRUE)
#   
#   window[!is.na(window)] = 1
#   # get the area of the focal window
#   window_area = sum(window, na.rm = TRUE)
#   
#   quality_ground = RUN[[1]] %>%
#     tidyterra::rename("n_ground" = "z_count") %>%
#     c(RUN[[2]]) %>%
#     tidyterra::rename("n_lownoise" = "z_count") %>%
#     # reaplce NA values with zeros
#     terra::ifel(is.na(.), 0, .) %>% 
#     terra::focal(w = window, 
#                  fun = "sum", 
#                  na.policy = "omit", 
#                  na.rm = TRUE,
#                  fillvalue = 0) %>% 
#     # compute the proportion of low noise points
#     tidyterra::mutate(d_ground = n_ground / window_area,
#                       d_lownoise = n_lownoise / window_area,
#                       p_lownoise = n_lownoise / (n_ground + n_lownoise)) 
#   
#   # write a raster with the ground quality metrics
#   writeRaster(quality_ground, 
#               filename = paste0(dir_output_list[2], "/quality_ground.tif"),
#               filetype = "COG", 
#               datatype = "FLT4S",
#               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
#               overwrite = TRUE)
#   
# } 

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate masks layer #########################################################

f.masks = function (
    path_masks,
    path_chm_lspikefree,
    path_quality_scan,
    path_classification
) {
  
  # load in the clean CHM to match extents to
  chm = rast(path_chm_lspikefree)
  
  quality_scan = rast(path_quality_scan)
  mask_ground = c(terra::as.int(quality_scan$d_ground == 0),
                  terra::as.int(quality_scan$p_lownoise > (1/3)))
  names(mask_ground) = c("mask_noground", "mask_unstabledtm")
  mask_ground = terra::crop(mask_ground, chm, extend = TRUE)
  
  classification = rast(path_classification)
  mask_built = as.int(classification$c_max %in% c(6, 13, 14, 15, 16, 17))
  mask_built[is.na(classification$c_max)] = NA
  names(mask_built) = "mask_built"
  mask_built = terra::crop(mask_built, chm, extend = TRUE)

  mask_pd = c(terra::as.int(quality_scan$d_1st < 2),
              terra::as.int(quality_scan$d_1st < 4))
  names(mask_pd) = c("mask_pd02", "mask_pd04")
  mask_pd = terra::crop(mask_pd, chm, extend = TRUE)
  
  # combined all masks
  mask_combined = max(c(mask_ground, mask_built, mask_pd), na.rm = TRUE)
  names(mask_combined) = "mask_combined"
  # combine into one spatraster
  masks = c(mask_ground, mask_built, mask_pd, mask_combined)
  
  # write a raster with the terrain metrics
  writeRaster(masks, 
              filename = path_masks,
              filetype = "COG", 
              datatype = "INT1U",
              gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
              overwrite = TRUE)
}

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
f.canopy = function(
    mode = c("chm", "las"),   # "chm": metrics from a CHM raster; "las": metrics from point clouds
    path_L3,
    path_masks,
    path_chm,                 # the CHM raster (e.g., chm_lspikefree.tif); required in both modes, 
    # as the metrics (mode "chm") and chm_coverage (both modes) come from it
    path_las = NULL,          # mode "las": a folder of LAZ/LAS files (or a vector of file paths) with HAG;
    # can be NULL for mode "chm"
    opt_cores,
    opt_resos = c(50, 100),
    crs_scan,
    z0 = 0,                   # canopy threshold (m): only CHM values or points above z0 are used
    suffix = NULL,            # suffix added to the names of the metrics (the layers); NULL for no suffix
    name = "",                # name of the output files, metrics_canopy_{name}_{res}m.tif; 
    # "" gives metrics_canopy_{res}m.tif
    write_outline = TRUE      # FALSE to skip the outline of the usable pixels (outline_{name}_{res}m.gpkg)
) {
  
  mode = match.arg(mode)
  
  # the stem of the output files, with or without a name
  stem = if (nzchar(name)) paste0("_", name, "_") else "_"
  
  if (is.null(path_chm)) stop("path_chm is required: chm_coverage is calculated from the CHM in both modes")
  if (mode == "las" && is.null(path_las)) stop('path_las is required for mode = "las"')
  
  # # prevent GDAL from writing a separate metadata file
  # terra::setGDALconfig("GDAL_PAM_ENABLED", "FALSE")
  
  # load in the mask_combined layer
  mask_combined = rast(path_masks,
                       lyrs = "mask_combined")
  
  # load in the clean CHM
  chm = rast(path_chm)
  
  if (mode == "las") {
    
    # read in the L1 processed point clouds
    CTG = suppressMessages(lidR::readLAScatalog(path_las))
    # drop empty chunks
    CTG = CTG[CTG$Number.of.point.records > 0]
    
    # keep non-noise 1st returns
    lidR::opt_filter(CTG) = "-drop_withheld -drop_class 18 -keep_first -thin_with_voxel 1"
    
    future::plan(future::multisession, workers = opt_cores)
    on.exit(future::plan(future::sequential), add = TRUE)
  }
  
  for (i in seq_along(opt_resos)) {
    
    reso = opt_resos[i]
    
    #-----------------------------------------------------------------
    
    if (mode == "las") {
      
      # set the buffer to the resolution of the raster
      lidR::opt_chunk_buffer(CTG) = reso
      
      # generate the metrics from the point cloud
      metrics = lidR::pixel_metrics(CTG, 
                                    ~metrics_canopy(z = HAG, z0 = z0, type = "las"), 
                                    res = reso)
      names(metrics) = metrics_canopy(type = "names", suffix = suffix)
      
      # match the extent of the chm to the metrics layer
      chm_use = chm %>% 
        terra::crop(metrics, extend = TRUE)
      
    } else {
      
      # extend the CHM to a grid with cells aligned to multiples of the resolution, as in lidR::pixel_metrics
      e = as.vector(terra::ext(chm))
      chm_use = chm %>% 
        terra::crop(terra::ext(floor(e[["xmin"]] / reso) * reso, ceiling(e[["xmax"]] / reso) * reso,
                               floor(e[["ymin"]] / reso) * reso, ceiling(e[["ymax"]] / reso) * reso),
                    extend = TRUE)
      
      # generate the metrics from the CHM
      metrics = terra::aggregate(chm_use, fact = reso, fun = metrics_canopy, z0 = z0, type = "chm")
      # because the names don't transfer with the aggregate function, produce the names separately
      names(metrics) = metrics_canopy(type = "names", suffix = suffix)
      
    }
    
    # set any empty mask pixels within the canopy metrics cells to 1 (mask)
    mask_use = mask_combined %>% 
      terra::crop(chm_use, extend = TRUE) %>%
      terra::ifel(is.na(.), 1, .) 
    
    # the proportion of pixels masked
    metrics_mask = terra::aggregate(mask_use, fact = reso, fun = mean)
    names(metrics_mask) = "mask_combined"
    
    # calculate the percentage of each grid cell that has CHM values (in both modes)
    chm_coverage = chm_use %>%
      # convert to values of 1 or NA
      clamp(lower=1, upper=1, values=TRUE) %>%
      terra::ifel(is.na(.), ., 1) |> 
      # count the non-NA CHM values in each grid cell
      terra::resample(metrics, method = "sum") %>% 
      # divide by the total area of each cell to get proportion of cells filled
      `/`(reso * reso) %>%
      # multiple by 100 to get percent
      `*` (100)
    
    names(chm_coverage) = "chm_coverage"
    
    m = c(metrics, metrics_mask, chm_coverage)
    
    # save the metrics
    terra::writeRaster(m, filename = paste0(path_L3, "/metrics_canopy", stem, reso, "m.tif"),
                       filetype = "COG", 
                       datatype = "FLT4S",
                       gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                       overwrite = TRUE)
    
    if (write_outline) {
      # outline of the usable pixels of the canopy metrics raster
      # pixels where the area masked is < 1 %
      outline_metrics = m$mask_combined %>%
        tidyterra::filter(mask_combined < .01) %>% 
        # convert to polygons
        terra::as.polygons(aggregate = TRUE) |>
        # convert to sf
        sf::st_as_sf(crs = crs_scan) |>
        # # make sure you have a multipolygon and not a geometrycollection
        sf::st_collection_extract("POLYGON") |>
        sf::st_cast("MULTIPOLYGON")
      
      # save the GPKG of the study area
      sf::st_write(obj = outline_metrics,
                   dsn = paste0(path_L3, "/outline", stem, reso, "m.gpkg"),
                   delete_dsn = TRUE)
    }
  }
  
}

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate terrain rasters #####################################################
f.terrain = function(
    res_grid,
    path_terrain,
    path_dtm,
    path_L3,
    opt_resos = c(50, 100))
{
  
  # ~~~ TERRAIN  
  # load in the DTM
  dtm = terra::rast(path_dtm) |>
    terra::resample(res_grid)
  
  # rename it 'elevation' so that this variable is named in the output raster
  names(dtm) = "elevation"
  
  # produce the topographic position index (TPI)
  # using a moving window size of 25 m
  tpi = MultiscaleDTM::TPI(r = dtm, w = 25, shape = "rectangle", na.rm = TRUE)
  names(tpi) = "tpi"
  
  # calculate the surface area of each cell, as the area of the 8 triangles formed with its neighbors
  sa = MultiscaleDTM::SurfaceArea(
    r = dtm,
    na.rm = TRUE) %>%
    # divide by the total area of each cell to get surface area per area (rumple)
    `/`(res_grid * res_grid)
  
  # produce slope and aspect information, using planes fit within a moving window size of 25 m
  terrain = MultiscaleDTM::Pfit(r = dtm,
                                w = 5, # 25 m radius
                                unit = "radians",
                                # method = "queen",
                                metrics = c("slope", "eastness", "northness"),
                                na.rm = TRUE) |>
    # scale eastness and northness by the sin of slope,
    tidyterra::mutate(eastness = sin(pslope) * peastness,
                      northness = sin(pslope) * pnorthness,
                      # recalculate slope in degrees
                      slope = pslope * (180 / base::pi)) |>
    # add the DTM values
    c(dtm) |>
    tidyterra::select(elevation, slope, eastness, northness) |>
    # add the TPI and SA layers
    c(tpi, sa)
  
  # write a raster with the terrain metrics
  terra::writeRaster(terrain, 
                     filename = path_terrain,
                     filetype = "COG", 
                     datatype = "FLT4S",
                     gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                     overwrite = TRUE)
  
  # ~~~ AGGREGATE
  # generate aggregated terrain metrics at the resolution of the canopy metrics
  
  for (i in seq_along(opt_resos)) {
    
    reso = opt_resos[i]
    
    metrics_canopy_i = rast(paste0(path_L3, "/metrics_canopy_", reso, "m.tif"))
    
    # load the terrain raster and crop it to the extent of the canopy metrics
    terrain_use = terrain |>
      terra::crop(metrics_canopy_i, extend = TRUE) 
    
    # get the resolution for proper aggregation
    res_terrain = terra::res(terrain_use)
    
    # aggregate terrain metrics
    metrics_terrain = aggregate_metrics_terrain(x = terrain_use, reso = reso / res_terrain[1])
    
    # save the terrain metrics
    write = terra::writeRaster(metrics_terrain, 
                               filename = file.path(paste0(path_L3, "/metrics_terrain_", reso, "m.tif")), 
                               filetype = "COG", 
                               datatype = "FLT4S",
                               gdal = c("OVERVIEW_RESAMPLING=BILINEAR"),
                               overwrite = TRUE)
    
  }
  }

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# clip the point cloud for the plot and each quadrat and generate quadrat-level canopy metrics ####
f.quadrats = function(
    path_quadrats,
    CRS_site,
    path_chm_lspikefree,
    path_terrain_tif,
    path_masks,
    path_outline,
    path_L1_plots,
    path_L1_tiles,
    path_L1_quadrats,
    path_metrics_quadrats
    ) {
  
  read_quadrats = function(x) {
    sf::read_sf(x) %>%
      sf::st_transform(crs = CRS_site)
  }
  
  # read in the quadrat polygons, output from plot data processing workflow
  quadrats = purrr::map_dfr(path_quadrats, read_quadrats) %>% 
    # keep quadrats that match the selected AGBD mapping resolutions
    dplyr::filter(Quadrat_dim_x %in% opt_resos)
  
  # recombine the quadrats into plots for clipping by plot ID
  plots = quadrats %>% 
    dplyr::group_by(Plot_name) %>% 
    dplyr::summarise() %>% 
    # add a buffer for point cloud clipping
    sf::st_buffer(200)
  
  # check with John about this
  # get a list of quadrat resolutions; must be exact
  resos = quadrats$Quadrat_dim_x %>% factor() %>% levels()
  
  # load in the clean CHM
  chm = rast(path_chm_lspikefree)
  
  # load in the terrain metrics, if they exist
  if(!is.null(path_terrain_tif)) {
    terrain = rast(path_terrain_tif)
  }
  
  # load in the mask_combined layer
  mask_combined = rast(path_masks,
                       lyrs = "mask_combined")
  
  # the outline of the subsite
  outline = read_sf(path_outline)
  
  # find which plots are within the subsite
  plots_i = plots %>% 
    sf::st_intersection(outline) %>% 
    dplyr::arrange(Plot_name)
  
  # ~~~ PLOTS
  # if the plot points clouds do not exist yet
  if (length(list.files(path_L1_plots)) == 0){
    
    # if there are quadrats to clip at this subsite
    if (nrow(plots_i) > 0) {
      
      future::plan(multisession, workers = opt_cores)
      
      # read in the tiles that intersect with the plots
      CTG = lidR::readLAScatalog(path_L1_tiles) %>% 
        catalog_intersect(plots_i)
      
      opt_laz_compression(CTG) = TRUE
      opt_output_files(CTG) = paste0(path_L1_plots, "/{Plot_name}")
      
      # clip the point cloud by quadrat
      clip_roi(CTG, plots_i) 
    }
  }
  
  # ~~~ QUADRATS
  
  for (k in seq_along(resos)) {
    
    reso = resos[k]
    
    quadrats_k = quadrats %>%  
      # only quadrats of the current resolution
      filter(Quadrat_dim_x == reso) %>% 
      # only quadrats within the subsite
      st_intersection(outline) %>% 
      dplyr::arrange(Quadrat_name)
    
    # if the quadrat points clouds do not exist yet
    if (length(list.files(path_L1_quadrats)) == 0 & nrow(quadrats_k) > 0) {
        
        future::plan(multisession, workers = opt_cores)
        
        # read in the tiles that intersect with the quadrats
        CTG = lidR::readLAScatalog(path_L1_tiles) %>% 
          catalog_intersect(quadrats)
        
        # keep non-noise 1st returns
        lidR::opt_filter(CTG) = "-drop_withheld -drop_class 18 -keep_first -thin_with_voxel 1"
        
        # must be .las for plot_metrics
        opt_laz_compression(CTG) = FALSE
        opt_output_files(CTG) = paste0(path_L1_quadrats, "/{Quadrat_name}_", reso, "m")
        
        # clip the point cloud by quadrat
        lidR::clip_roi(CTG, quadrats_k) 
      }
    
    # produce the metrics if they haven't been produced yet
    if (!(file.exists(paste0(path_metrics_quadrats, "/metrics_canopy_quadrats_", reso, "m.gpkg"))) & nrow(quadrats_k) > 0) {
        # ~~~ METRICS
        # read in the tiles that intersect with the quadrats
        CTG = lidR::readLAScatalog(path_L1_quadrats) %>% 
          catalog_intersect(quadrats)
        
        # produce the metrics
        # point cloud metrics
        metrics_vox = lidR::plot_metrics(CTG,
                                         geometry = quadrats_k,
                                         ~metrics_canopy(z = HAG, z0 = 0, type = "las")) %>%
          # rename the metric column names to specify voxelized points
          rename_with(.cols = c(pzabove2, pzabove5, pzabove10, vci), ~ paste0(.x, "_vox"))
        
        # get the names of the chm metrics
        chm_names = metrics_canopy(z = NULL, z0 = NULL, type = "chm_names")
        
        # CHM metrics
        metrics_chm = terra::extract(chm, terra::vect(quadrats_k), fun = metrics_canopy, type = "chm", bind = TRUE) |> 
          as.data.frame() %>% 
          rename_with(.cols = dplyr::contains("chm_lspikefree"), ~paste(chm_names)) 
        
        # terrain metrics
        if(!is.null(path_terrain_tif)) {
          metrics_terrain = terra::extract(terrain, terra::vect(quadrats_k), fun = mean, bind = TRUE) |> 
            as.data.frame() %>% 
            rename_with(.cols = c(elevation, slope, eastness, northness, tpi, SA), ~paste0(., "_mean.dtm")) 
        }
        
        # CHM metrics
        metrics_mask = terra::extract(mask_combined, terra::vect(quadrats_k), fun = mean, bind = TRUE) |> 
          as.data.frame()
        
        metrics_canopy_quadrats = metrics_vox %>% 
          dplyr::left_join(metrics_chm) %>% 
          dplyr::left_join(metrics_mask) %>% 
          # move the columns to be in the standard order
          dplyr::relocate(dplyr::all_of(chm_names), .before = pzabove2_vox)
        
        # if terrain metrics were run, join them
        if(!is.null(path_terrain_tif)) {
          metrics_canopy_quadrats = metrics_canopy_quadrats %>% 
            left_join(metrics_terrain)
        }
        
        # save the GPKG of the metrics
        sf::st_write(obj = metrics_canopy_quadrats,
                     dsn = paste0(path_metrics_quadrats, "/metrics_canopy_quadrats_", reso, "m.gpkg"),
                     delete_dsn = TRUE)
        
      }
    }
  }