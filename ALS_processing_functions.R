# functions for the GEO-TREES ALS processing pipeline 

# generate filing structure based on input files

# produce quality raster
# ├── quality_scan.tif; 1-m cells, multilayer

# produce surface rasters
# ├── chm_highest.tif; the maximum normalized Z value (HAG) in each cell
# ├── chm_tin.tif; triangulation of 1st-return HAG values in each cell
# ├── chm_lspikefree.tif; triangulation of HAG from spike-free algorithm
# ├── dsm_highest.tif; the maximum Z value in each cell
# ├── dsm_tin.tif; triangulation of 1st-return Z values in each cell
# ├── dsm_lspikefree.tif; triangulation of Z values from spike-free algorithm
# ├── dtm.tif; terrain Z values from PTD





#-------------------------------------------------------------------------------
# function to count the number of points or pulses in the bottom quarter or half of voxel space
metrics_scan_quality = function(z = Z, 
                                a = ScanAngle, 
                                rn = ReturnNumber, 
                                nr = NumberOfReturns, 
                                #Classification, 
                                quantiles = c(.25, .5, .75, 1), 
                                res = 5) {

    # define all variables as NA to start
    a_min = NA_real_
    a_max = NA_real_
    a_mean = NA_real_
    a_median = NA_real_
    a_iqr = NA_real_
    density_points = NA_real_
    density_1st = NA_real_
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
        
        # assign all values to a vertical bin (voxel), starting from the maximum value
        z_integers = ceiling(z)
    
        # drop voxels containing only a single point
        z_integers_duplicated = z_integers[duplicated(z_integers)]
    
        # vector of vertical bins
        z_unique = unique(z_integers_duplicated)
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
    
    return(list(a_min = a_min,
                a_max = a_max,
                a_mean = a_mean,
                a_median = a_median,
                a_iqr = a_iqr, 
                n_points = n_points,
                n_1st = n_1st,
                # density_ground = density_ground,
                # density_vox_q25 = density_vox_q25,
                # density_vox_q50 = density_vox_q50,
                # density_vox_q75 = density_vox_q75,
                p_1st = p_1st,
                p_single = p_single,
                p_intermediate = p_intermediate#,
                # p_ground = p_ground
                ))
                
}



#-------------------------------------------------------------------------------
# return the bincentile, the proportion of points below a percentile of the range of point heights
# x is a vector of values, y is a vector of percentiles
bincentiles = function(x, y) {

    # produce a bincentile value from a vector of Z values and a percentile
    f = function(y) { return( 
        (length(x[x < y]) / length(x)) * 100
    )}

    # apply the bincentile function for each percentile
    lapply(y, FUN = f)
}

#-------------------------------------------------------------------------------
# canopy metrics, partially relying on lidRmetrics
# type can be "las", "chm", or "chm_names"
metrics_canopy = function (z, z0 = 0, type = "las") 
{
  
  # names of metrics to be produced from the CHM
  if (type == "chm_names") {
    
    return(
      c("zq99_chm",
        "zq95_chm",
        "zq90_chm",
        "zq75_chm",
        "zq50_chm", 
        "zq25_chm",
        "zq10_chm", 
        "zmean_chm",
        "zmax_chm",
        "zsd_chm",
        "zcvrobust_chm",
        "zskew_chm",
        "zkurt_chm",
        "crr_chm")
      )
  }
    
  # drop NA and belowground points
  z = z[!is.na(z) & z >= 0]
  
  # for a canopy threshold, retain only points above the threshold
  if (!is.na(z0)) {
    z = z[z >= z0] 
  }
  
  zn = length(z)
  
  # metrics to be produced from the CHM
  if (type == "chm") {
    
    zmin = NA_real_
    zmean = NA_real_
    zmax = NA_real_
    zsd = NA_real_
    zcvrobust = NA_real_
    zskew = NA_real_
    zkurt = NA_real_
    crr = NA_real_
    
    if (zn > 0) {
      
      zmax = max(z)
      zmin = min(z)
      zmean = mean(z)
      zsd = sd(z) 
      zcv = zsd / zmean
      zcvrobust = sqrt(zcv^2 / (1 + zcv^2))
      
      zskew = (sum((z - zmean)^3) / zn)/(sum((z - zmean)^2) / zn)^(3/2)
      zkurt = zn * sum((z - zmean)^4)/(sum((z - zmean)^2)^2)
      
      
      crr = (zmean - zmin)/(zmax - zmin)
      
      
    }
    
    m_disp = as.list(c(zmean = zmean,
                       zmax = zmax,
                       zsd = zsd,
                       zcvrobust = zcvrobust,
                       zskew = zskew,
                       zkurt = zkurt,
                       crr = crr))
    
    probs = c(0.99, 0.95, .9, 0.75, 0.5, 0.25, 0.1 )
    m_zq = as.list(stats::quantile(z, probs))
    names(m_zq) = paste0("zq", probs * 100)
    
    m = c(m_zq, 
          m_disp
    )
    
    #for CHM metrics, names must be unlisted
    return(unlist(m))
    
  } else {
    
    # metrics to be produced from the point cloud
    
    zmax = max(z)
    
    # within a pixel, lidR::entropy returns VCI, as it is normalized to the local max 
    vci = lidR::entropy(z = z, by = 1, zmax = NULL)
    names(vci) = "vci"
    
    threshold = c(2, 5, 10)
    
    # function from lidRmetrics package
    m_pzabovex = lapply(threshold, 
                        function(x) {
                          lidR:::fast_countover(z, x)/zn * 100}
    )
    names(m_pzabovex) <- paste0("pzabove", threshold)
    
    m = c(m_pzabovex, 
          vci
    )
    
    # only produce zmax from the CHM
    return(m)
    
  }
  
}

# #-------------------------------------------------------------------------------
# # canopy metrics, partially relying on lidRmetrics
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

#-------------------------------------------------------------------------------
# function to aggregate topographic values to a coarser resolution, 
# performed on a raster with names elevation, slope, eastness, northness, TPI, SA
aggregate_metrics_terrain = function(x, reso) {

    
    # mean, sd, min, and max values for all variables 
    m_mean = x |> 
        aggregate(fact = reso, fun = "mean", na.rm = TRUE)
    names(m_mean) = paste0(names(m_mean), "_mean.dtm")

    m_sd = x |> 
        aggregate(fact = reso, fun = "sd", na.rm = TRUE)
    names(m_sd) = paste0(names(m_sd), "_sd.dtm")

    m_min = x |> 
        aggregate(fact = reso, fun = "min", na.rm = TRUE)
    names(m_min) = paste0(names(m_min), "_min.dtm")

    m_max = x |> 
        aggregate(fact = reso, fun = "max", na.rm = TRUE)
    names(m_max) = paste0(names(m_max), "_max.dtm")

    # reorder the columns to go elevation, slope, eastness, northness, TPI, SA
    m = c(m_mean, m_sd, m_min, m_max) |>    
        relocate(starts_with("SA")) |>
        relocate(starts_with("TPI")) |>
        relocate(starts_with("northness")) |>
        relocate(starts_with("eastness")) |>
        relocate(starts_with("slope")) |>
        relocate(starts_with("elevation"))
        
    
    return(m)

    }

#-------------------------------------------------------------------------------
# function to produce canopy_metrics from a chm 
# and additional metrics z_max, rumple, and rumple_norm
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
