# Nuclear 14CH4 Emission Inventory (2010–2025)
# STILL BETA - NOT QUITE READY YET FOR PUBLIC USE, PLEASE CONTACT ME IF YOU NEED ANYTHING OR USE THE PRODUCT AT YOUR OWN RISK
## Documentation

See [docs/](docs/) for inventory methodology, assumptions, and limitations.

## Instructions

1. Download the original Laemmel and Szidat datasets from Zenodo following the instructions in [data/raw/README.md](data/raw/README.md).
2. Open the MATLAB Project.
3. Run `run_inventory.m` to reconstruct the emission inventory. Diagnostic figures are saved in `figures/`, and execution logs are saved in `output/logs/`.
4. Open `make_netcdf.m` and specify the desired spatial and temporal resolution:

   ```matlab
   dlat = 1.0;                   % Latitude resolution (degrees)
   dlon = 1.0;                   % Longitude resolution (degrees)
   temporalResolution = "daily"; % "daily" or "monthly"
   ```

5. Run `make_netcdf.m` to generate the gridded NetCDF inventory. Output files are saved in `output/netcdf/`.
6. Run `plot_2023.m` or `plot_2025.m` to visualize the gridded annual emissions. Ensure that the spatial and temporal resolution settings in these scripts match those of the generated NetCDF file.
