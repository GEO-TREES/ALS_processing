


#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate quality layers describing the scan

# generate quality layers describing the scan
f.quality_scan = function(path_quality_scan,
                          path_02_input,
                          CRS_site,
                          opt_chunk,
                          opt_res) {
  
  # if this raster layer does not yet exist
  if (!(file.exists(paste0(dir_output_list[2], "/quality_scan.tif")))) {
    
    # write LAX files if they don't exist
    exec(write_lax(), on = paste0(dir_input, "/", subsite))
  
    # read in the input files as a LAScatalog
    CTG = suppressMessages(lidR::readLAScatalog(path_02_input))
    # drop empty chunks
    CTG = CTG[CTG$Number.of.point.records > 0]
    # set the coordinate reference system
    lidR::st_crs(CTG) = CRS_site
  
    # set the chunk size to something memory safe
    opt_chunk_size(CTG) = opt_chunk
    opt_chunk_buffer(CTG) = opt_res
    opt_select(CTG) = "xyzanr"
  
    # run in parallel
    plan(multisession, workers = opt_cores)
  
    # generate the metrics for each subset of points
    m = suppressWarnings(
      lidR::grid_metrics(CTG,
                         ~metrics_scan_quality(z = Z,
                                               a = get(opt_scan),
                                               rn = ReturnNumber,
                                               nr = NumberOfReturns,
                                               #Classification = Classification,
                                               res = opt_res),
                         res = opt_res)
    ) |>
      # convert to a spatraster; grid_metrics returns a rasterstack from the raster package; names won't be written correctly to TIF format
      terra::rast()
  
    # define a circular window with a 15 m radius
    window = terra::focalMat(m,
                             d = 15,
                             type = "circle",
                             fillNA = TRUE)
  
    d = m %>%
      tidyterra::select(n_1st, n_points) %>%
      terra::ifel(is.na(.), 0, .) %>%
      terra::focal(w = window,
                   fun = "sum",
                   na.policy = "omit",
                   na.rm = TRUE,
                   fillvalue = 0) %>%
      tidyterra::rename("d_1st" = "n_1st",
                        "d_points" = "n_points")
  
    quality_scan = c(m, d)
  
    # save the metrics
    terra::writeRaster(quality_scan, filename = path_quality_scan,
                overwrite = TRUE)
  }
}


f.quality_scan(
  path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif"),
  path_02_input = paste0(dir_input, "/", subsite),
  CRS_site = CRS_site,
  opt_chunk = opt_chunk,
  opt_res = opt_res
)

# #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# produce the outline of the acquisition, as a gpkg

# produce the outline of the acquisition, as a gpkg
f.outline = function(
    path_outline_localCRS,
    path_quality_scan
    ) {

  # if this raster layer does not yet exist
  if (!(file.exists(path_outline_localCRS))) {
  
    quality_scan = terra::rast(path_quality_scan)
  
    # the number of points layer
    outline = quality_scan$n_points %>%
      # add a buffer to make sure that edge cells are not eliminated in the next step
      terra::extend(c(1, 1, 1, 1)) %>%
      # to reduce size, only boundary pixels, where NA and non-NA meet
      terra::boundaries(inner = FALSE) %>%
      # drop non-boundary pixels
      tidyterra::filter(n_points == 1) %>%
      # convert the pixels to points
      terra::as.points(na.rm=TRUE, values=FALSE) %>%
      # produce a concave hull of the points, without holes
      terra::hull(type = "concave_length", param = 50, allowHoles = FALSE) %>%
      # convert to an sf object
      sf::st_as_sf()
  
  
    # save the GPKG of the study area
    sf::st_write(obj = outline,
                 dsn = path_outline_localCRS,
                 delete_dsn = TRUE)
  
  }
}

f.outline(
  path_outline_localCRS = paste0(dir_output, "/", subsite, "/outline_localCRS.gpkg"),
  path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif")
)

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate rasters from the provider's classification
f.rasters_provider = function(
    path_dtm_provider,
    CRS_site,
    path_classification_provider,
    opt_chunk,
    opt_select,
    opt_cores
    ) {

  # if this raster layer does not yet exist
  if (!(file.exists(path_dtm_provider))) {
    PIPELINE = lasR::reader_las() +
  
      lasR::set_crs(CRS_site) +
  
      # dtm_provider
      lasR::dtm(res = 1, ofile = path_dtm_provider) +
  
      # retain the highest point for classification raster
      lasR::filter_with_grid(1, operator = "max") +
  
      # classification_provider
      lasR::rasterize(1, operators = "c_max", filter = "", ofile = path_classification_provider)
  
      CTG = suppressMessages(lidR::readLAScatalog(paste0(dir_input, "/", subsite)))
      # drop empty chunks
      CTG = CTG[CTG$Number.of.point.records > 0]
  
      # chunk size
      opt_chunk_size(CTG) = opt_chunk
      # read in only classification
      opt_select(CTG) = "xyzc"
  
      # run the pipeline
      RUN = lasR::exec(PIPELINE,
                 on = CTG,
                 ncores = lasR::concurrent_files(opt_cores),
                 progress = TRUE)
  }
}

# generate rasters from the provider's classification
f.rasters_provider(
  path_dtm_provider = paste0(dir_output_list[4], "/GCA/dtm_provider.tif"),
  CRS_site = CRS_site,
  path_classification_provider = paste0(dir_output_list[4], "/GCA/classification_provider.tif"),
  opt_chunk = opt_chunk,
  opt_select = opt_select,
  opt_cores = opt_cores
)

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# classify the point cloud and produce L1 and L2 outputs
f.classify = function(
    path_L1_tiles,
    CRS_site,
    path_dtm,
    path_dsm_highest,
    path_dsm_tin,
    path_dsm_lspikefree,
    path_classification,
    path_02_input,
    opt_chunk,
    opt_attributes,
    opt_cores,
    path_chm_highest,
    path_chm_tin,
    path_chm_lspikefree
    ) {
  
  # if the _L1 folder is empty
  if (length(list.files(path_L1_tiles) == 0)) {
    
    PIPELINE = lasR::reader_las() + 
      
      lasR::set_crs(CRS_site) +
      
      # reset points not classified as water or built environment
      lasR::edit_attribute(filter = lasR::drop_class(c(6, 9, 10, 11, 12, 13, 14, 15, 16, 17)),
                           attribute = "Classification", 
                           value = 1) +
    
      
      # # classify points as noise if there are fewer than 5 points within their 27 adjacent 
      # # 8x8x4 m voxels
      # lasR::classify_with_ivf(res = c(8, 8, 4), n = 5, class = 18L) +
  
      # dense high noise filter for datasets with thick noise
      lasR::classify_with_sor(k = 50, m = 6, class = 18L) +
      
      # classify ground returns with the progressive TIN densification
      lasR::classify_with_ptd(
        res = 10,
        angle = opt_slope,
        distance = 2,
        filter = drop_noise(),
        spacing = 0.25,
        class = 2L
      ) +
  
      # add HAG, the height above ground for all points
      lasR::hag() +
  
      # classify impossibly tall points as high noise
      # sometimes very dense clumps of noise can appear high above the ground
      # 115 m, world's tallest trees
      edit_attribute(filter = "HAG > 115", attribute = "Classification", value = 18) +
      
      # write the point clouds with ground and noise points classified
      lasR::write_copc(paste0(path_L1_tiles, "/*.copc.laz")
                      ) +
  
      # dtm_provider; terrain Z values from triangulation of data provider’s classification
      lasR::dtm(res = 1,
                ofile = path_dtm
                ) +
  
      lasR::delete_noise() +
  
      # dsm_highest.tif; the maximum Z value in each cell
      lasR::rasterize(res = 1,
                      operators = "max",
                      filter = c(lasR::keep_first(), lasR::drop_noise()),
                      ofile = path_dsm_highest
                      ) +
  
      # generate a triangulation of ground points within the limits
      (tri = lasR::triangulate(filter = c(lasR::keep_first(), lasR::drop_noise()))) +
  
      # dsm_tin.tif; the maximum Z value in each cell
      lasR::rasterize(1,
                      operators = tri,
                      ofile = path_dsm_tin) +
  
  
      # dsm_lspikefree.tif: triangulation of Z values from spike-free algorithm
      lasR::spikefree(
                        res = 1,
                        freeze_distance = 0,
                        height_buffer = 0.5,
                        filter = c(lasR::keep_first(), lasR::drop_noise()),
                        ofile = path_dsm_lspikefree
        ) +
  
      # retain the highest point for the classification raster
      lasR::filter_with_grid(1, operator = "max") +
  
      # classification.tif; workflow classification of each cell
      lasR::rasterize(1, operators = "c_mode",
                      filter = "",
                      ofile = path_classification)
      
    
    CTG = suppressMessages(lidR::readLAScatalog(path_02_input))
    # drop empty chunks
    CTG = CTG[CTG$Number.of.point.records > 0]
    
    # chunk size
    opt_chunk_size(CTG) = opt_chunk
    # read in only classification and scan angle 
    opt_select(CTG) = opt_attributes
    
    # run the pipeline         
    RUN = lasR::exec(PIPELINE,
               on = CTG,
               ncores = opt_cores,
               progress = TRUE)
  
    # chm_highest.tif; the maximum normalized Z value (HAG) in each cell
    chm_highest = RUN$rasterize.1 - RUN$rasterize
    # write the raster to the _L2 folder
    writeRaster(chm_highest, 
                filename =  path_chm_highest,
                overwrite = TRUE)
    
    # chm_tin; triangulation of 1st-return HAG values in each cell
    chm_tin = RUN$rasterize.2 - RUN$rasterize
    # write the raster to the _L2 folder
    writeRaster(chm_tin, 
                filename = path_chm_tin,
                overwrite = TRUE)
    
    # chm_lspikefree.tif; triangulation of HAG from spike-free algorithm
    chm_lspikefree = RUN$spikefree - RUN$rasterize
    # write the raster to the _L2 folder
    writeRaster(chm_lspikefree, 
                filename =  path_chm_lspikefree,
                overwrite = TRUE)
  }
}

# classify the point cloud and produce L1 and L2 outputs
f.classify(
  path_L1_tiles = paste0(dir_output_list[1], "/tiles"),
  CRS_site = CRS_site,
  path_dtm = paste0(dir_output_list[2], "/dtm.tif"),
  path_dsm_highest = paste0(dir_output_list[2], "/dsm_highest.tif"),
  path_dsm_tin = paste0(dir_output_list[2], "/dsm_tin.tif"),
  path_dsm_lspikefree = paste0(dir_output_list[2], "/dsm_lspikefree.tif"),
  path_classification = paste0(dir_output_list[4], "/GCA/classification.tif"),
  path_02_input = paste0(dir_input, "/", subsite),
  opt_chunk = opt_chunk,
  opt_attributes = opt_attributes,
  opt_cores = opt_cores,
  path_chm_highest = paste0(dir_output_list[2], "/chm_highest.tif"),
  path_chm_tin = paste0(dir_output_list[2], "/chm_tin.tif"),
  path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif")
)

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# produce ground quality raster for assessing the quality of the ground classification
# and generating mask layers

f.quality_ground = function (
    path_quality_ground,
    path_L1_tiles,
    path_classification,
    opt_buffer,
    opt_select,
    opt_cores
) {

  # if this raster layer does not yet exist 
  if (!(file.exists(path_quality_ground))) {
  
    PIPELINE = lasR::reader_las() +
      
      # count the number of ground points in each cell
      # from the PTD classification
      lasR::rasterize(1, "z_count",
                               filter = keep_class(2)) +
      # count the number of low noise points in each cell
      # from the PTD classification
      lasR::rasterize(1, "z_count",
                               filter = keep_class(7))
    
    # read in the L1 processed point clouds
    CTG = suppressMessages(lidR::readLAScatalog(path_L1_tiles))
    # drop empty chunks
    CTG = CTG[CTG$Number.of.point.records > 0]
    
    # chunk size
    lidR::opt_chunk_buffer(CTG) = 1
    
    # read in only classification
    opt_select(CTG) = "xyzc"
    
    # run the pipeline
    RUN = lasR::exec(PIPELINE,
                     on = CTG,
                     ncores = opt_cores,
                     progress = TRUE)
    
    # define a circular window with a 25 m radius
    window = terra::focalMat(RUN[[1]], 
                             d = 15, 
                             type = "circle", 
                             fillNA = TRUE)
    
    window[!is.na(window)] = 1
    # get the area of the focal window
    window_area = sum(window, na.rm = TRUE)
    
    quality_ground = RUN[[1]] %>%
      tidyterra::rename("n_ground" = "z_count") %>%
      c(RUN[[2]]) %>%
      tidyterra::rename("n_lownoise" = "z_count") %>%
      # reaplce NA values with zeros
      terra::ifel(is.na(.), 0, .) %>% 
      terra::focal(w = window, 
                   fun = "sum", 
                   na.policy = "omit", 
                   na.rm = TRUE,
                   fillvalue = 0) %>% 
      # compute the proportion of low noise points
      tidyterra::mutate(d_ground = n_ground / window_area,
                        d_lownoise = n_lownoise / window_area,
                        p_lownoise = n_lownoise / (n_ground + n_lownoise)) 
    
    # write a raster with the ground quality metrics
    writeRaster(quality_ground, 
                filename = paste0(dir_output_list[2], "/quality_ground.tif"),
                overwrite = TRUE)
  
  } 
}

# produce ground quality raster for assessing the quality of the ground classification
# and generating mask layers
f.quality_ground(
  path_quality_ground = paste0(dir_output_list[2], "/quality_ground.tif"),
  path_L1_tiles = paste0(dir_output_list[1], "/tiles"),
  path_classification = paste0(dir_output_list[4], "/GCA/classification.tif"),
  opt_buffer = opt_buffer,
  opt_select = opt_select,
  opt_cores = opt_cores
)

#-------------------------------------------------------------------------------
# generate masks layer

f.masks = function (
    path_masks,
    path_chm_lspikefree,
    path_quality_ground,
    path_classification,
    path_quality_scan
) {
  
  # if this raster layer does not yet exist 
  if (!(file.exists(path_masks))) {
  
    # load in the clean CHM to match extents to
    chm = rast(path_chm_lspikefree)
    
    mask_ground = rast(path_quality_ground) %>% 
      tidyterra::mutate(mask_noground = if_else(d_ground == 0, 1, 0),
                        mask_unstabledtm = if_else(p_lownoise > .5, 1, 0)) %>% 
      tidyterra::select(mask_noground, mask_unstabledtm) %>% 
      terra::crop(chm, extend = TRUE)
    
    mask_built = rast(path_classification) %>%
      tidyterra::mutate(mask_built = if_else(c_mode %in% c(6, 13, 14, 15, 16, 17), 1, 0))%>% 
      tidyterra::select(mask_built) %>% 
      terra::crop(chm, extend = TRUE)
    
    mask_pd = rast(path_quality_scan) %>%
      tidyterra::mutate(mask_pd02 = if_else(d_1st < 2, 1, 0),
                        mask_pd04 = if_else(d_1st < 4, 1, 0)) %>%
      tidyterra::select(mask_pd02, mask_pd04) %>% 
      terra::crop(chm, extend = TRUE)
    
    # combined all masks
    mask_combined = terra::app(c(mask_ground, mask_built, mask_pd), max)
    names(mask_combined) = "mask_combined"
    
    # combine into one spatraster
    masks = c(mask_ground, mask_built, mask_pd, mask_combined)
    
    # write a raster with the terrain metrics
    writeRaster(masks, 
                filename = path_masks,
                overwrite = TRUE)
  }
}

# generate masks layer
f.masks(
  path_masks = paste0(dir_output_list[2], "/masks.tif"),
  path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif"),
  path_quality_ground = paste0(dir_output_list[2], "/quality_ground.tif"),
  path_classification = paste0(dir_output_list[4], "/GCA/classification.tif"),
  path_quality_scan = paste0(dir_output_list[2], "/quality_scan.tif")
)

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate L3 products (canopy metrics)
f.canopy = function(
  path_L3,
  path_chm_lspikefree,
  path_masks,
  path_L1_tiles
  ) {

# # prevent GDAL from writing a separate metadata file
# terra::setGDALconfig("GDAL_PAM_ENABLED", "FALSE")

# if the files don't exist yet
if (length(list.files(path_L3)) == 0) {
  
  # suppressWarnings({
  
  # load in the clean CHM
  chm = rast(path_chm_lspikefree)
  
  # load in the mask_combined layer
  mask_combined = rast(path_masks,
                       lyrs = "mask_combined")
  
  # read in the L1 processed point clouds
  CTG = suppressMessages(lidR::readLAScatalog(path_L1_tiles))
  # drop empty chunks
  CTG = CTG[CTG$Number.of.point.records > 0]
  
  # keep non-noise 1st returns
  lidR::opt_filter(CTG) = "-drop_withheld -drop_class 7 18 -keep_first -thin_with_voxel 1"
  # set the buffer to the resolution of the raster
  lidR::opt_chunk_buffer(CTG) = 0
  
  plan(multisession, workers = opt_cores)
  
  for (i in seq_along(opt_resos)) {
    
    reso = opt_resos[i]
    
    #-----------------------------------------------------------------
    
    
    # generate some metrics from the point cloud
    metrics_vox = lidR::grid_metrics(CTG, ~metrics_canopy(z = HAG, z0 = 0, type = "las"), res = reso) %>% 
      terra::rast()
    names(metrics_vox) = paste0(names(metrics_vox), "_vox")
    
    # match the extent of the chm to the metrics layer
    chm_use = chm %>% 
      terra::crop(metrics_vox, extend = TRUE)
    
    # set any empty CHM pixels within the canopy metrics cells to 1 (mask)
    mask_use = mask_combined %>% 
      terra::crop(metrics_vox, extend = TRUE) %>%
      terra::ifel(is.na(.), 1, .) 
    
    
    metrics_chm = terra::aggregate(chm_use, fact = reso, fun = metrics_canopy, z0 = 0, type = "chm")
    # because the names don't transfer with the aggregate function, produce the names separately
    names(metrics_chm) = metrics_canopy(z = NULL, z0 = NULL, type = "chm_names")

    metrics_mask = terra::aggregate(mask_use, fact = reso, fun = max)
    names(metrics_mask) = "mask_combined"
    
    m = c(metrics_chm, metrics_vox, metrics_mask)
    
    # save the metrics
    write = terra::writeRaster(m, filename = paste0(path_L3, "/metrics_canopy_", reso, "m.tif"),
                        overwrite = TRUE)
    
    # outline of the usable (unmasked) pixels of the canopy metrics raster
    outline_metrics = m$mask_combined %>%
      tidyterra::filter(mask_combined == 0) %>% 
      # convert to polygons
      terra::as.polygons(aggregate = TRUE) |>
      # convert to sf
      sf::st_as_sf(crs = CRS_site) |>
      # # make sure you have a multipolygon and not a geometrycollection
      sf::st_collection_extract("POLYGON") |>
      sf::st_cast("MULTIPOLYGON")

    # save the GPKG of the study area
    sf::st_write(obj = outline_metrics,
             dsn = paste0(path_L3, "/outline_", reso, "m.gpkg"),
             delete_dsn = TRUE)
    
  }
}
}

# generate L3 products (canopy metrics)
f.canopy(
  path_L3 = dir_output_list[3],
  path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif"),
  path_masks = paste0(dir_output_list[2], "/masks.tif"),
  path_L1_tiles = paste0(dir_output_list[1], "/tiles")
)

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# generate terrain rasters

# generate terrain rasters
f.terrain(
  res_grid = 5,
  path_terrain = paste0(dir_output_list[4], "/terrain"),
  path_dtm = paste0(dir_output_list[2], "/dtm.tif"),
  path_raster_terrain = paste0(dir_output_list[4], "/terrain/terrain.tif"),
  path_L3 = dir_output_list[3],
  
)


# if the terrain raster has not been written yet
if (length(list.files(path_terrain)) == 0) { 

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
  terra::writeRaster(terrain, filename = path_raster_terrain,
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
    write = terra::writeRaster(metrics_terrain, filename = paste0(path_terrain, "/metrics_terrain_", reso, "m.tif"), 
                               overwrite = TRUE)

  }
}
