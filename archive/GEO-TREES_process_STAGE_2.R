
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# STAGE 2

# # list of directories created in STAGE 1
# dir_output_list = c(
#   paste0(dir_output, "/", subsite, "/_L1"),
#   paste0(dir_output, "/", subsite, "/_L2"),
#   paste0(dir_output, "/", subsite, "/_L3"),
#   paste0(dir_output, "/", subsite, "/custom"),
#   #
#   paste0(dir_output, "/", subsite, "/_L1/tiles"),
#   paste0(dir_output, "/", subsite, "/_L1/plots"),
#   paste0(dir_output, "/", subsite, "/_L1/quadrats"),
#   paste0(dir_output, "/", subsite, "/custom/GCA"),
#   paste0(dir_output, "/", subsite, "/custom/canopy"),
#   paste0(dir_output, "/", subsite, "/custom/terrain")
# ) 

###

# dir_input_plots = paste0("my-team-buckets/nasa-maap-geotrees/", site, "/PDA")
# date_plots = "2024-08-03"
# 
# resos = c(25, 50, 100)
# 
# for (i in seq_along(resos)) {
#   
#   # the qudrats and canopy metrics from the ALS workflow
#   dir_path = paste0(dir_input_plots, "/", subsites[i], "/", date_plots, "/", resos[i], "/_L3_quad.gpkg")
#   
#   metrics_canopy_quadrats = sf::read_sf(dir_path)
#   
#   # bind each subsite's quadrats together to form the dataset for modeling
#   if (i == 1) {
#     quadrats = metrics_canopy_quadrats 
#   } else {
#     quadrats = dplyr::bind_rows(quadrats, metrics_canopy_quadrats)
#   }
#   
# }
###

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# clip the point cloud for the plot and each quadrat and generate quadrat-level canopy metrics

f.quadrats = function(
  path_quadrats = "my-team-buckets/nasa-maap-geotrees/Wanang/PDA/wanang_quad_poly_rotated.gpkg",
  CRS_site = CRS_site,
  path_chm_lspikefree = paste0(dir_output_list[2], "/chm_lspikefree.tif"),
  path_outline = paste0(dir_output, "/", subsite, "/outline_localCRS.gpkg"),
  path_L1_plots = paste0(dir_output, "/", subsite, "/_L1/plots"),
  path_L1_tiles = paste0(dir_output, "/", subsite, "/_L1/tiles"),
  path_L1_quadrats = paste0(dir_output, "/", subsite, "/_L1/quadrats"),
  path_metrics_quadrats = paste0(dir_output_list[3], "/metrics_canopy_quadrats.gpkg")
  ) {

  # read in the quadrat polygons, output from plot data processing workflow
  quadrats = lapply(path_quadrats, 
                    FUN = function(x) {
                      sf::read_sf(x) %>%
                        st_transform(crs = CRS_site)
                    })
  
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
  
  # the outline of the subsite
  outline = read_sf(path_outline)
  
  # find which plots are within the subsite
  plots_i = plots %>% 
    sf::st_intersection(outline) %>% 
    dplyr::arrange(Plot_name)
  
  # ~~~ PLOTS
  # if the quadrat points clouds do not exist yet
  if (length(list.files(path_L1_plots)) == 0){
    
    # if there are quadrats to clip at this subsite
    if (nrow(plots) > 0) {
      
      future::plan(multisession, workers = opt_cores)
    
    # read in the tiles that intersect with the plots
    CTG = lidR::readLAScatalog(path_L1_tiles) %>% 
      catalog_intersect(plots)
    
    opt_laz_compression(CTG) = TRUE
    opt_output_files(CTG) = paste0(path_L1_plots, "/{Plot_name}")
    
    # clip the point cloud by quadrat
    clip_roi(CTG, plots_i) 
    }
  }
  
  # ~~~ QUADRATS
  # if the quadrat points clouds do not exist yet
  if (length(list.files(path_L1_quadrats)) == 0){
    
    for (j in seq_along(resos)) {
      
      reso = resos[j]
      
      quadrats_j = quadrats %>%  
        # only quadrats of the current resolution
        filter(Quadrat_dim_x == resos[j]) %>% 
        # only quadrats within the subsite
        st_intersection(outline) %>% 
        dplyr::arrange(Quadrat_name)
      
      # if there are quadrats to clip at this subsite
      if (nrow(quadrats_j) > 0) {
        
        future::plan(multisession, workers = opt_cores)
        
        # read in the tiles that intersect with the quadrats
        CTG = lidR::readLAScatalog(path_L1_tiles) %>% 
          catalog_intersect(quadrats)
        
        # keep non-noise 1st returns
        lidR::opt_filter(CTG) = "-drop_withheld -drop_class 7 18 -keep_first -thin_with_voxel 1"
        
        # must be .las for plot_metrics
        opt_laz_compression(CTG) = FALSE
        opt_output_files(CTG) = paste0(path_L1_quadrats, "/{Quadrat_name}")
        
        # clip the point cloud by quadrat
        lidR::clip_roi(CTG, quadrats_j) 
        
        # ~~~ METRICS
        # read in the tiles that intersect with the quadrats
        CTG = lidR::readLAScatalog(path_L1_quadrats) %>% 
          catalog_intersect(quadrats)
        
        # produce the metrics
        # point cloud metrics
        metrics_vox = lidR::plot_metrics(CTG,
                                   geometry = quadrats_j,
                                   ~metrics_canopy(z = HAG, z0 = 0, type = "las")) %>%
          # rename the metric column names to specify voxelized points
          rename_with(.cols = c(pzabove2, pzabove5, pzabove10, vci), ~ paste0(.x, "_vox"))

        # get the names of the chm metrics
        chm_names = metrics_canopy(z = NULL, z0 = NULL, type = "chm_names")
        
        # CHM metrics
        metrics_chm = terra::extract(chm, terra::vect(quadrats_j), fun = metrics_canopy, type = "chm", bind = TRUE) |> 
          as.data.frame() %>% 
          rename_with(.cols = dplyr::contains("dsm_lspikefree"), ~paste(chm_names)) 
        
        metrics_canopy_quadrats = metrics_vox %>% 
          dplyr::left_join(metrics_chm) %>% 
          # move the columns to be in the standard order
          dplyr::relocate(dplyr::all_of(chm_names), .before = pzabove2_vox)
        
        # save the GPKG of the metrics
        sf::st_write(obj = metrics_canopy_quadrats,
                     dsn = path_metrics_quadrats,
                     delete_dsn = TRUE)
        
      }
    }
  }
  }

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# metrics_canopy_quadrats %>% 
#   ggplot(aes(x = zmean_chm, y = AGBD_stand_estimate)) + 
#   geom_point(color = "steelblue2", size = 3, alpha = .9) +
#   geom_smooth(method = "nls", 
#               formula = y ~ a * x^b, 
#               method.args = list(start = list(a = 1, b = 1)), 
#               se = FALSE, 
#               color = "red") +
#   theme_bw()

  
