
# STAGE 3

# # temporary fix for Rstudio
# Sys.setenv(
#   R_LIBS_USER = "/srv/rlibs",
#   R_LIBS_SITE = "/opt/R/4.5.1/lib/R/site-library"
# )
# .libPaths(c(Sys.getenv("R_LIBS_USER"), Sys.getenv("R_LIBS_SITE"), "/opt/R/4.5.1/lib/R/library"))

#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# install.packages("RStoolbox")
# install.packages("minpack.lm")

# load the required packages
library(tidyverse)
library(sf)
library(terra)
library(tidyterra)
library(tidyr)
library(modelr)
library(purrr)
library(viridisLite)
library(RStoolbox)
library(minpack.lm)


#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# DIRECTORY STRUCTURE: user-defined dataset name, input and output directories

# dataset: The pathname structure to identify each dataset; ./{site}/ALS/{platform}_{yyyy-mm-dd}/

# site: The location of a dataset, at the scale for which ALS can be acquired, and a single model for contiguous forest could reasonably be fitted.
site = "Amacayacu"
# type: the dataset type; ALS, TLS, or plot data.
type = "ALS"
# platform: the aircraft; Airplane, Helicopter, DroneMultiRotor, or DroneFixedWing.
platform = "Airplane"
# date: The date of the acquisition in yyyymmdd format; if acquired over multiple days, the last day.
date = "2025-03-28"
# subsite: For sites covering spatially disjunct data acquisitions, the name of the area of spatially continuous data.
subsites = c("Amacayacu")

# dir_input: The location of the input LAS or LAZ files to be processed. For AWS buckets, this is an s3 path. 
dir_input = paste0("my-team-buckets/nasa-maap-geotrees/", site, "/", type, "/", platform, "_", date, "/_03_output")

# base pathname for the output directory
dir_output = paste0("./AGBD_output/", site, "_TEST/AGBD") 

# dir_output_sync: A directory for long-term storage of outputs, the geo-trees bucket on MAAP. For AWS buckets, this is an s3 path. 
dir_output_sync = paste0("my-team-buckets/nasa-maap-geotrees/", site, "_TEST/AGBD")

# set the coordinate reference system for the site
CRS_site = 9377

################################################################################
# define some variables for mapping in ggplot

theme_map = theme(panel.border = element_rect(color = "black", fill = NA, linewidth = 1),
                  axis.title = element_blank(),
                  axis.text.x = element_text(angle = 90),
                  axis.ticks = element_blank(),
                  legend.position = "inside",
                  legend.position.inside = c(.98, .02),
                  legend.justification = c(1, 0),
                  panel.background = element_rect(fill = "white"),
                  legend.key = element_rect(fill = "white", color = "white"),
                  legend.title = element_text(hjust = 0.5),
                  legend.direction = "horizontal",
                  legend.key.width = unit(.5, "in"),
                  legend.key.height = unit(.1, "in"),
                  legend.background = element_rect(color = "black", fill = "white", linewidth = .5),
                  legend.margin = ggplot2::margin(4, 10, 4, 10))

cols_gradient <- c(low = "#002070", mid = "#DD6677", high = "#F1F1A1")
cols_gradient_biomass <- c(low = "#002070", mid = "#309040", high = "#D0E358")
cols_gradient_metrics <- c(low = "#00333A", mid = "#637F8A", high = "beige")

################################################################################
# list of directories to create

dir_output_list = c(
  paste0(dir_output, "/_L3"),
  paste0(dir_output, "/models")
) 

# make the subdirectories if they don't exist
for (i in seq_along(dir_output_list)) {
  
  dir_path = dir_output_list[i]
  
  ifelse(!dir.exists(file.path(dir_path)),
         dir.create(file.path(dir_path), recursive = TRUE), 
         FALSE)
  
}

################################################################################

# read in the L3 products, output from ALS stage 2

reso = 50

# make the subdirectories if they don't exist
for (i in seq_along(subsites)) {
  
  # the quadrats and quadrat canopy metrics from the ALS workflow
  dir_path = paste0(dir_input, "/", subsites[i], "/_L3/metrics_canopy_quadrats_", reso, "m.gpkg")
  
  metrics_quadrats_i = sf::read_sf(dir_path) %>% 
    # 50 x 50 only
    # dplyr::filter(quadrat_dim_x_m == reso) %>% 
    dplyr::mutate(subsite = subsites[i])
  
  # bind each subsite's quadrats together to form the dataset for modeling
  if (i == 1) {
    metrics_quadrats = metrics_quadrats_i
    } else {
      metrics_quadrats = dplyr::bind_rows(metrics_quadrats, metrics_quadrats_i)
  }
  
  # the gridded canopy metrics from the ALS workflow
  dir_path = paste0(dir_input, "/", subsites[i], "/_L3/metrics_canopy_", reso, "m.tif")
  
  metrics_raster_i = rast(dir_path) %>% 
    terra::as.data.frame(xy = TRUE) %>% 
    # dplyr::filter(mask_combined < .1) %>% 
    dplyr::mutate(subsite = subsites[i])
  
  # bind each subsite's gridded metrics together to form the dataset for modeling
  if (i == 1) {
    metrics_raster = metrics_raster_i
  } else {
    metrics_raster = bind_rows(metrics_raster, metrics_raster_i)
  }
}

# # check with John about this
# # get a list of quadrat resolutions; must be exact; 50 and 100 for most sites
# resos = quadrats$Quadrat_dim_x %>% factor() %>% levels()


# temporary read Andres' metrics
metrics_quadrats = read_sf("crown_biomass/_03_output/Amacayacu/_L3/metrics_canopy_quadrats_Andres_50m.gpkg") 


# m = metrics_quadrats %>% 
#   tidyr::pivot_longer(c(zmean_chm, zq99_chm, pzabove2_vox), names_to = "metric", values_to = "value") %>% 
#   group_by(metric) %>%
#   nest() %>%
#   # multiple models to compare
#   mutate(linear = purrr::map(data, 
#                              ~lm(AGBD_stand_estimate ~ value,
#                                  data = .)),
#          # quadratic = purrr::map(data, 
#          #                      ~lm(var_group ~ pred_group + I(pred_group^2),
#          #                     data = .)),
#          # logarithmic = purrr::map(data, 
#          #                      ~lm(var_group ~ pred_group + log(pred_group),
#          #                     data = .))#,
#          power = purrr::map(data, 
#                             ~nlsLM(AGBD_stand_estimate ~ a1 * (value)^b1, 
#                                  start = list(a1 = 10, b1 = 1), 
#                                  control = nls.control(maxiter = 10000),
#                                  data = .))) %>% 
#   pivot_longer(linear:power, names_to = "group_model_name", values_to = "group_model") %>%
#   mutate(train = map2(data, group_model, ~modelr::add_predictions(.x, .y))) %>% 
#   unnest(train) %>% 
#   select(-data)
#   # # extract the AIC for each model
#   # mutate(glanced = map(group_model, glance)) %>%
#   # mutate(AIC = map(glanced, select, AIC)) %>%
#   # unnest(AIC) %>%
#   # # for each AGB model, choose the variance model with the lowest AIC
#   # mutate(best_model = if_else(AIC == min(AIC), 1, 0)) 

################################################################################

# 
# m %>% 
#   # tidyr::pivot_longer(c(zmean_chm, zq99_chm, pzabove2_vox), names_to = "metric", values_to = "value") %>% 
#   ggplot(aes(y = AGBD_stand_uncertainty, x = AGBD_stand_estimate)) + 
#   geom_point(color = "steelblue2", size = 3, alpha = .9) +
#   # geom_line(aes(x = value, y = pred),
#   #             color = "red") +
#   theme_bw() 

metrics_quadrats %>% 
  ggplot(aes(x = AGBD_stand_estimate, y = AGB_chave2)) + 
  geom_point(color = "steelblue2", size = 3, alpha = .9) +
  geom_abline(slope = 1, color = "red3") +
  theme_bw() 

metrics_quadrats %>% 
  tidyr::pivot_longer(c("AGBD_stand_estimate", "AGB_chave2", "AGB_crown"), names_to = "metric", values_to = "value") %>%
  ggplot(aes(x = zmean_chm, y = value)) + 
  geom_point(color = "steelblue2", size = 3, alpha = .9) +
  scale_x_log10() +
  scale_y_log10() +
  # geom_line(aes(x = value, y = pred),
  #             color = "red") +
  theme_bw() +
  theme(aspect.ratio = 1) +
  facet_grid(. ~ metric,
             scales = "free_x")

################################################################################
# fit two models:
# (1) a base model, a power model predicting AGBD from mean canopy height:
# (2) a power model predicting AGBD from mean canopy height and canopy cover, equivalent to Coomes et al. 2017:


# prepare the raster dataset for modeling
metrics_raster_cv = metrics_raster %>% 
  # dplyr::select(x, y, site, subsite,
  #               zmean_chm, zq99.canopy.vox, zvar.canopy.vox, pzabove2_vox, lad_cv.aboveground.vox) %>%
  tidyr::drop_na(zmean_chm) %>% 
  tidyr::nest() %>% 
  # label these nested dataframes as pixels
  dplyr::rename("pixels" = "data")

# generate a nested dataset of Monte Carlo splits
metrics_quadrats_cv = metrics_quadrats %>% 
  # generate splits
  modelr::crossv_mc(n = 1000, test = 0.3) %>% 
  # relable for joining later
  dplyr::mutate(type = "MC")

# generate a nested dataset where train and test are identical, for evaluating the full model
metrics_quadrats_all = metrics_quadrats %>% 
  nest() %>% 
  # relable for joining later
  mutate(.id = "000",
         type = "all")

# bind these datasets together to faciliate model training and testing
df = metrics_quadrats_all %>% 
  # join the full dataset to itself
  dplyr::left_join(metrics_quadrats_all, by = c(".id", "type")) %>% 
  rename("test" = "data.x",
         "train" = "data.y") %>% 
  # bind the Monte Carlo folds to the full dataset, to be able to apply the same actions to all
  dplyr::bind_rows(metrics_quadrats_cv) %>% 
  dplyr::cross_join(metrics_raster_cv) %>% 
  dplyr::select(test, train, .id, type, pixels)

################################################################################

df_models = df %>%
  # multiple models to compare
  mutate(model_1_zmean = purrr::map(train, 
                                  ~lm(log(AGBD_stand_estimate) ~ 
                                        log(zmean_chm),
                                      data = .)),
         model_2_crown = purrr::map(train, 
                                    ~lm(log(AGB_crown) ~ 
                                          log(zmean_chm),
                                        data = .))
         # model_2_coomes = purrr::map(train, 
         #                           ~lm(log(AGBD_stand_estimate) ~ 
         #                                 log(zmean_chm) + 
         #                                 log(pzabove2_vox),
         #                               data = .))
         ) %>%
  pivot_longer(model_1_zmean:model_2_crown, 
               names_to = "model_name", 
               values_to = "model") %>%
  # extract the parameters, for the full models
  mutate(tidy = map(model, broom::tidy),
         B0 = tidy %>% map_dbl(function(x) x$estimate[1]),
         B1 = tidy %>% map_dbl(function(x) x$estimate[2]),
         B2 = tidy %>% map_dbl(function(x) x$estimate[3]),
         p = tidy %>% map_dbl(function(x) nrow(x))                     
  ) %>%  
  # convert from a resample object to a data frame
  mutate(train = if_else(model_name == "model_1_zmean", 
                        map(train, ~as.data.frame(.x) %>% 
                              mutate(AGBD = AGBD_stand_estimate)),
                        map(train, ~as.data.frame(.x) %>% 
                              mutate(AGBD = AGB_crown)))) %>%
  mutate(test = if_else(model_name == "model_1_zmean", 
                        map(test, ~as.data.frame(.x) %>% 
                              mutate(AGBD = AGBD_stand_estimate)),
                         map(test, ~as.data.frame(.x) %>% 
                               mutate(AGBD = AGB_crown)))) %>%
  # add predictions for each model
  mutate(train = map2(train, model, ~modelr::add_predictions(.x, .y))) %>%
  # add residuals for each model
  mutate(train = map2(train, model, ~modelr::add_residuals(.x, .y))) %>%
  # bias correction for the log-log relationship of this model
  # extract p, the number of parameters
  mutate(train = map2(train, p, ~mutate(.x, 
                                        resid2 = resid^2,
                                        p = .y,
                                        SEE = sqrt((sum(resid2)) / (length(resid2) - p)),
                                        pred2 = pred * (exp(SEE^2 / 2)),
                                        residual = AGBD - pred2))) %>%
  # extract the SEE for each model, to be applied to the test data
  mutate(SEE = map(train, ~first(.$SEE))) %>%
  # apply each model to the testing data and produce predictions and residuals
  mutate(test = map2(test, model, ~modelr::add_predictions(as.data.frame(.x), .y))) %>%
  mutate(test = map2(test, SEE, ~mutate(.x, 
                                        SEE = .y,
                                        pred2 = exp(pred) * (exp(SEE^2 / 2)),
                                        residual = AGBD - pred2))) %>%
  # apply each model to the all pixels to generate a prediction and an uncertainty                        
  mutate(pixels = map2(pixels, model, ~modelr::add_predictions(as.data.frame(.x), .y))) %>%
  mutate(pixels = map2(pixels, SEE, ~mutate(.x, 
                                            SEE = .y,
                                            pred2 = exp(pred) * (exp(SEE^2 / 2)))))

# dplyr::select(Quadrat_name, model, model_name, pixels, B0, B1, B2, B3, B4, SEE, p, pred, pred2, resid2, residual, AGBD_stand_estimate, subsite, Plot_name, type)

################################################################################

# dataframe of subplots

# unnest the predictions and parameters for the test datasets at the plot level
models_quadrats = df_models %>%
  dplyr::select(test, type, .id, model_name, B0:B2) %>%
  unnest(test)

#-------------------------------------------------------
# unnest the predictions at the pixel level for each Monte Carlo fold
models_pixels = df_models %>%
  dplyr::select(pixels, type, .id, model_name, B0:B2) %>%
  unnest(pixels)


################################################################################
# options(repr.plot.width = 12, repr.plot.height = 7)

AGB_mods_eval = models_quadrats %>%
  group_by(type) %>%
  mutate(x_min = min(pred2, na.rm = TRUE),
         y_max = max(AGBD, na.rm = TRUE)) %>%
  group_by(model_name, type) %>%
  summarize(type = first(type),
            model_name = first(model_name),
            B0 = round(mean(B0), 5),
            B1 = round(mean(B1), 5),
            B2 = round(mean(B2), 5),
            # B3 = round(mean(B3), 5),
            # B4 = round(mean(B4), 5),
            # pred2 = mean(pred2),
            x_min = mean(x_min),
            y_max = mean(y_max),
            Bias = round(mean(residual), 2),
            MAE = round(mean(abs(residual)), 2),
            RMSE = round(sqrt(mean(residual^2)), 2)) %>%
  filter(type == "MC")

(fig = models_quadrats %>%
  filter(type == "MC") %>%
  group_by(Quadrat_name, model_name, type) %>%
  summarize(pred = mean(pred2),
            AGBD = mean(AGBD),
            pred_min = min(pred2),
            pred_max = max(pred2),
            pred_sd = sd(pred2),
            # subsite = first(subsite),
            Plot_name = first(Plot_name)) %>%
  ggplot(aes(x = pred, y = AGBD)) +
  geom_abline(slope = 1, linetype = "dashed", color="red3") +
  geom_point(size = 1.5, 
             aes(color = pred_sd),
             alpha = .5) +
  geom_linerange(alpha = .8,
                 aes(y = AGBD, xmin = pred_min, xmax = pred_max, color = pred_sd)) +
  geom_smooth(method = "lm", formula = 'y ~ x', se = FALSE, color = "red3") + 
  geom_text(data = AGB_mods_eval,
            aes(x = x_min,
                y = y_max,
                label = paste0('Bias = ', Bias)),  
            size = 3,  
            parse = FALSE,  
            vjust = 4.5,  
            hjust = 0) +
  geom_text(data = AGB_mods_eval,
            aes(x = x_min,
                y = y_max,
                label = paste0('MAE = ', MAE)),  
            size = 3,  
            parse = FALSE,  
            vjust = 3,  
            hjust = 0) +
  geom_text(data = AGB_mods_eval,
            aes(x = x_min,
                y = y_max,
                label = paste0('RMSE = ', RMSE)),  
            size = 3,  
            parse = FALSE,  
            vjust = 1.5,  
            hjust = 0) +
  theme_bw(base_size = 15) +
  scale_color_viridis_c(option = "C") +
  theme(aspect.ratio = 1,
        strip.background = element_blank()) +
  coord_fixed(ratio = 1) +
  labs(x = "Predicted AGB density (Mg/ha)",
       y = "Plot AGB density (Mg/ha)") +
  facet_grid(. ~ model_name))



################################################################################

# fit a model predicting the residual values from predicted AGBD values
# split the dataset into 6 groups of approximately equal size


# prepare a dataset of residuals, split into 6 groups
subplots_grouped = models_quadrats %>%
  # full dataset only
  filter(type == "all") %>%
  # for each AGB model, split the observations into 6 groups
  group_by(model_name) %>%
  mutate(group = cut_number(pred2, n = 5)) %>%
  # summarize these groups into mean AGBD and residual values
  group_by(group, model_name) 

groups = subplots_grouped %>%
  group_by(group, model_name) %>%
  summarize(var_group = var(abs(residual)),
            pred_group = mean(pred2)) %>%
  group_by(model_name) %>%
  nest() %>%
  # multiple models to compare
  mutate(linear = purrr::map(data, 
                             ~lm(var_group ~ pred_group,
                                 data = .)),
         # quadratic = purrr::map(data, 
         #                      ~lm(var_group ~ pred_group + I(pred_group^2),
         #                     data = .)),
         # logarithmic = purrr::map(data, 
         #                      ~lm(var_group ~ pred_group + log(pred_group),
         #                     data = .))#,
         power = purrr::map(data, 
                            ~nls(var_group ~ a1 * (pred_group)^b1, 
                                 start = list(a1 = 10, b1 = 1), 
                                 control = nls.control(maxiter = 10000),
                                 data = .))
         #  exponential = purrr::map(data, 
         #                    ~nls(var_group ~ a1 * exp(b1 * pred_group), 
         #                         start = list(a1 = 10, b1 = .2), 
         #                         control = nls.control(maxiter = 10000),
         #                         data = .))
  ) %>%
  pivot_longer(linear:power, names_to = "group_model_name", values_to = "group_model") %>%
  # extract the AIC for each model
  mutate(glanced = map(group_model, glance)) %>%
  mutate(AIC = map(glanced, select, AIC)) %>%
  unnest(AIC) %>%
  # for each AGB model, choose the variance model with the lowest AIC
  mutate(best_model = if_else(AIC == min(AIC), 1, 0)) 


################################################################################

options(repr.plot.width = 15, repr.plot.height = 4.5)
# plot the residuals and the model fits of the variance models

subplots_grouped  %>%
  ggplot(aes(y = residual, x = pred2)) +
  # geom_point(data = subplots_grouped, alpha = .3, color = "grey50") +
  geom_point(size = 2, alpha = .5, aes(color = factor(group))) +
  theme_bw(base_size = 15) +
  theme(aspect.ratio = 1,
        legend.position = "none") +
  labs(x = "predicted AGBD",
       y = "residual") +
  facet_grid(. ~ model_name)

groups %>%
  unnest(data) %>%
  distinct(pred_group, var_group, model_name) %>%
  ggplot(aes(x = pred_group, y = var_group)) +
  # geom_point(data = subplots_grouped, alpha = .3, color = "grey50") +
  geom_point(size = 3, color = "steelblue") +
  geom_smooth(method = "lm", fullrange = TRUE, color = "red3", alpha = .2, se = FALSE) +
  #geom_smooth(method = "lm", formula = "y ~ x + I(x^2)", fullrange = TRUE, color = "red3", se = FALSE) +
  geom_smooth(method = "nls", formula = "y ~ a1 * (x)^b1", alpha = .2, fullrange = TRUE, color = "red3", se = FALSE) +
  geom_smooth(method = "lm", formula = "y ~ x + log(x)", alpha = .2, fullrange = TRUE, color = "grey50", se = FALSE) +
  theme_bw(base_size = 15) +
  theme(aspect.ratio = 1) +
  labs(x = "group mean predicted AGBD",
       y = "group residual variance") +
  facet_grid(. ~ model_name)

# test$group %>% levels()

################################################################################

pixels_resid_uncertainty = df_models %>%
  filter(type == "all") %>%
  dplyr::select(pixels, model_name) %>%
  left_join(groups, by = "model_name") %>%
  mutate(pixels = map(pixels, ~mutate(.x, pred_group = pred2))) %>%
  mutate(pixels = map2(pixels, group_model, ~modelr::add_predictions(as.data.frame(.x), .y))) %>%
  dplyr::distinct(model_name, group_model_name, best_model, pixels) %>%
  filter(best_model == 1) %>%
  unnest(pixels) %>%
  distinct(x, y, subsite, model_name, pred) %>%
  rename("residual_uncertainty_var" = "pred")

pixels_pred_uncertainty = models_pixels %>%
  filter(type == "MC") %>%
  group_by(x, y, model_name) %>%
  mutate(prediction_uncertainty_var = var(pred2)) %>%
  distinct(x, y, subsite, model_name, prediction_uncertainty_var)

pixels_AGBD = models_pixels %>%
  # get the AGBD prediction from the model
  filter(type == "all") %>%
  rename("AGBD" = "pred2") %>%
  left_join(pixels_resid_uncertainty) %>%
  left_join(pixels_pred_uncertainty) %>%
  # compute the total variance from both components
  dplyr::group_by(model_name) %>%
  # compute the total variance from both components
  dplyr::mutate(
    total_uncertainty_var = residual_uncertainty_var + prediction_uncertainty_var, # total variance
    sigma = sqrt(total_uncertainty_var), # standard deviation
    CI_95_lower = AGBD - (1.96 * sigma), # 95% confidence intervals
    CI_95_upper = AGBD + (1.96 * sigma),
    CI_95 = CI_95_upper - CI_95_lower,
    CI_95_percent = (CI_95 / AGBD) * 100) # as a percentage of predicted AGBD


pixels_AGBD_raster = pixels_AGBD %>%
  filter(model_name == "model_2_crown") %>%
  ungroup() %>% 
  dplyr::select(x, y, zmean_chm, AGBD, residual_uncertainty_var:CI_95, mask_combined) %>% 
  tidyterra::as_spatraster(crs = CRS_site) %>%
  trim()

writeRaster(pixels_AGBD_raster,
            filename = "crown_biomass/AGBD_Amacayacu.tif", 
            overwrite = TRUE)

################################################################################


################################################################################


pixels_AGBD %>%
  ggplot(aes(x = AGBD, y = CI_95)) +
  geom_point(size = 2, alpha = .5, color = "steelblue3") + 
  geom_linerange(y = 0, xmin = min())
  theme_bw(base_size = 12) +
  facet_grid(model_name ~ subsite)

################################################################################

r = pixels_AGBD %>%
  filter(mask_combined < .1) %>% 
  ungroup() %>% 
  dplyr::select(x, y, AGBD, model_name) %>%
  pivot_wider(names_from = "model_name", values_from = "AGBD") %>% 
  tidyterra::as_spatraster(crs = CRS_site) %>%
  trim()

ggplot() + 
  geom_spatraster(data = r) +
  scale_fill_gradientn(colors = viridisLite::viridis(n = 20),
                       na.value = "white",
                       # limits = c(range_AGB),
                       name = "AGB density (Mg/ha)") +
  scale_x_continuous(expand = expansion(mult = c(.02, .02))) + 
  scale_y_continuous(expand = expansion(mult = c(.2, .01))) +
  # ggtitle("Linear regression") +
  theme_bw(base_size = 12) +
  theme_map +
  theme(panel.background = element_rect(fill = "white"),
        panel.grid.major = element_blank(),
        plot.title = element_text(hjust = 0.5)) +
  guides(fill = guide_colourbar(title.position="top")) +
  facet_wrap(. ~ lyr)

################################################################################

r = pixels_AGBD %>%
  filter(mask_combined < .1) %>% 
  ungroup() %>% 
  dplyr::select(x, y, CI_95, model_name) %>%
  pivot_wider(names_from = "model_name", values_from = "CI_95") %>% 
  tidyterra::as_spatraster(crs = CRS_site) %>%
  trim()

ggplot() + 
  geom_spatraster(data = r) +
  scale_fill_gradientn(colors = viridisLite::magma(n = 20),
                       na.value = "white",
                       # trans = "log10",
                       # limits = c(range_AGB),
                       name = "95CI percent uncertainty (% AGBD)") +
  scale_x_continuous(expand = expansion(mult = c(.02, .02))) + 
  scale_y_continuous(expand = expansion(mult = c(.2, .01))) +
  # ggtitle("Linear regression") +
  theme_bw(base_size = 12) +
  theme_map +
  theme(panel.background = element_rect(fill = "white"),
        panel.grid.major = element_blank(),
        plot.title = element_text(hjust = 0.5)) +
  guides(fill = guide_colourbar(title.position="top")) +
  facet_wrap(. ~ lyr)

################################################################################

ggR(pixels_AGBD_raster$total_uncertainty_var,
    geom_raster = TRUE) +
  scale_fill_gradientn(colors = viridisLite::magma(n = 20),
                       na.value = "white",
                       trans = "log10",
                       # limits = c(range_AGB),
                       name = "95CI percent uncertainty (% AGBD)") +
  scale_x_continuous(expand = expansion(mult = c(.02, .02))) + 
  scale_y_continuous(expand = expansion(mult = c(.2, .01))) +
  # ggtitle("Linear regression") +
  theme_bw(base_size = 12) +
  theme_map +
  theme(panel.background = element_rect(fill = "white"),
        panel.grid.major = element_blank(),
        plot.title = element_text(hjust = 0.5)) +
  guides(fill = guide_colourbar(title.position="top"))

################################################################################

options(repr.plot.width = 8, repr.plot.height = 12)

ggR(pixels_AGBD_raster$AGBD,
    geom_raster = TRUE) +
  scale_fill_gradientn(colors = viridisLite::viridis(n = 20),
                       na.value = "white",
                       # limits = c(range_AGB),
                       name = "AGB density (Mg/ha)") +
  scale_x_continuous(expand = expansion(mult = c(.02, .02))) + 
  scale_y_continuous(expand = expansion(mult = c(.01, .01))) +
  # ggtitle("Linear regression") +
  theme_bw(base_size = 15) +
  theme_map +
  theme(panel.background = element_rect(fill = "white"),
        panel.grid.major = element_blank(),
        plot.title = element_text(hjust = 0.5)) +
  guides(fill = guide_colourbar(title.position="top"))


################################################################################



  
