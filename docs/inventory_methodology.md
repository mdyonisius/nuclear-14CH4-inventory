# Nuclear ¹⁴CH₄ emission inventory (2010–2025)

## 1. Data acquisition and preparation

- Obtained gaseous ¹⁴C emission and annual reactor-level electricity production data from Laemmel and Szidat:
  - [Gaseous ¹⁴C emissions through 2023](https://doi.org/10.5281/zenodo.15034662).
  - [Annual electricity production, 1954–2025](https://doi.org/10.5281/zenodo.14535156).
- Verified that only PWR, BWR, VVER and HWGCR among the reactor types considered have positive reported gaseous organic ¹⁴C emissions. PHWR emissions are excluded because they are unconstrained, not because they are assumed to be zero.
- Extracted reactor startup, shutdown, suspension and restart dates from the comments in the electricity production dataset.
- Identified and corrected four erroneous operational date entries using IAEA PRIS records:
  - **Tianwan-1:** startup date from `2006-05-122` to `2006-05-12`.
  - **Yangjiang-3:** startup date from `2025-10-18` to `2015-10-18`.
  - **Shimane-2:** startup date from `1998-07-11` to `1988-07-11`.
  - **Dresden-1:** corrected interchanged startup and shutdown dates to `1960-04-15` and `1978-10-31`, respectively.

## 2. Reactor matching

- Matched gaseous emission reporting entities to physical reactors in the electricity production dataset.
- Excluded combined Qinshan–Fangjiashan PWR–PHWR emission measurements because the contributions from the two reactor types cannot be separated.

## 3. Reconstruction using emission ratios (ER)

- Retained reported organic ¹⁴C emissions whenever available, using gaseous organic ¹⁴C as a proxy for ¹⁴CH₄.
- Defined the emission ratio (ER) as the fraction of total gaseous ¹⁴C activity emitted in organic form:

  $$ER = \frac{A_{\mathrm{org}}}{A_{\mathrm{org}}+A_{\mathrm{inorg}}}$$

- For records with reported total ¹⁴C but missing speciation, estimated organic emissions as:

  $$A_{\mathrm{org}} = ER\,A_{\mathrm{tot}}$$

- Selected ER using the following hierarchy:
  1. **Historical ER:** arithmetic mean of valid annual ER values from other years for the same reporting entity.
  2. **Country ER:** arithmetic mean of historical ER values of reporting entities of the same reactor type in the same country, giving each reporting entity equal weight.
  3. **Global ER:** mean ER for the same reactor type across countries, weighted by the number of physical reactors represented by each contributing reporting entity, when neither historical nor country ER is available.
- Excluded the US from global ER calculations because its reported speciation appears to follow prescribed fractions rather than independent measurements.

| Reactor type | Global ER |
| ------------ | --------- |
| PWR          | 61.466%   |
| BWR          | 3.6025%   |
| VVER         | 94.56%    |

- Some Swiss reactor records report inorganic ¹⁴C activity rather than total ¹⁴C activity, with organic activity missing. For these records, applied the same ER hierarchy and calculated organic emissions as:

  $$A_{\mathrm{org}} = A_{\mathrm{inorg}}\frac{ER}{1-ER}$$

## 4. Temporal reconciliation

- Retained the highest available complete temporal resolution (weekly, monthly, quarterly or annual) and removed redundant annual records. Retained subannual emissions without rescaling.

## 5. Emission factor (EF) reconstruction

- Defined EF as organic ¹⁴C activity emitted per unit of electricity supplied:

  $$EF=\frac{A_{\mathrm{org}}}{P}$$

  where $P$ is annual electricity production in GWh.

- Matched annual organic emissions to annual electricity production at the individual or grouped-reactor level.
- Treated missing electricity production outside documented operational years as zero when constructing grouped-reactor electricity denominators.
- Excluded records without positive, complete electricity denominators from EF calibration, while retaining their emissions in the inventory.
- Adopted electricity-weighted historical EF rather than arithmetic mean or median EF:

  $$EF_{\mathrm{weighted}}=\frac{\sum_y A_{\mathrm{org},y}}{\sum_y P_y}$$

- Assumed EF is constant over time for a given donor entity.
- Applied historical individual- or grouped-reactor EF wherever available.
- Required at least three independent donor units to establish country- and reactor-type-specific EF.
- Accounted for overlapping reactor reporting groups to avoid counting the same physical reactors as independent country EF donors.
- Used electricity-weighted global reactor-type-specific EF when historical and country EF were unavailable.
- Excluded US reactors from global EF calibration because of concerns about their prescribed emission estimation methodology.
- Included both directly reported and ER-reconstructed organic emissions in baseline EF calibration.

| Reactor type | Global EF (GBq/GWyr) |
|---|---:|
| PWR | 126.96 |
| BWR | 8.4145 |
| VVER | 362.68 |

- Reconstructed the seven PWR units belonging to the Qinshan–Fangjiashan group using the Chinese PWR EF of 124.13 GBq/GWyr.
- Completed EF-based reconstruction for all 1,483 previously uncovered reactor-years with positive electricity production.

## 6. Historical inventory (2010–2023)

- Merged reported, ER-reconstructed and EF-reconstructed organic emissions into a single grid-independent inventory.
- Preserved original reporting resolution, reactor associations, estimation methods, donor identities and source-record provenance.
- Corrected the missing coordinates of Akademik Lomonosov-1 and -2 to their docked location at Pevek (69.7°N, 170.3°E).
- Obtained a cumulative historical inventory of approximately 613.107 TBq.

| Estimation method | Cumulative emissions (TBq) |
|---|---:|
| Reported category | 224.51 |
| Historical ER | 50.251 |
| Country ER | 37.806 |
| Global ER | 109.25 |
| Historical EF | 36.625 |
| Country EF | 7.581 |
| Global EF | 147.09 |
| **Total** | **613.107** |

The reported category includes the Slovenia correction and explicit zero-total records.

## 7. Forward projection (2024–2025)

- Recalculated effective historical EF from the completed 2010–2023 inventory, including emissions reconstructed using ER and EF.
- Excluded approximately 1.609 TBq of historical emissions without associated positive electricity production from effective EF calibration. These emissions remain in the historical inventory.
- Pooled historically interconnected reporting groups to establish consistent effective grouped-reactor EF without double-counting electricity production.
- Assumed effective historical EF remained constant in 2024–2025.
- Projected individual reactor emissions using their annual electricity production multiplied by the corresponding effective EF.
- Assigned sister-reactor EF to three newly operating reactors without effective historical EF:
  - Shin-Hanul-2: Shin-Hanul-1.
  - Barakah-4: electricity-weighted EF of Barakah-1, -2 and -3.
  - Vogtle-4: Vogtle-3.
- Did not project residual emissions from reactors without electricity production in 2024–2025.

| Year | Projected emissions (TBq) |
|---|---:|
| 2024 | 47.532 |
| 2025 | 48.011 |

## 8. Spatial allocation

- Retained the reconstructed source inventory independently of any spatial grid.
- Allowed users to prescribe latitude and longitude grid spacing independently during NetCDF generation.
- Used physical reactor coordinates to assign emissions to grid cells without spatial interpolation or smoothing.
- Verified that all 48 historical grouped reporting entities occupy single grid cells at 1° × 1° resolution.
- Preserved combined emissions from grouped reactors when all members occupy the same grid cell.
- For finer grids, stopped by default if a reporting group spans multiple grid cells. Optional electricity-weighted spatial disaggregation was implemented but not used in the baseline product.

## 9. Temporal allocation

- Constructed an underlying daily emission inventory for both daily and monthly NetCDF products.
- Assumed constant emission rates within original annual, quarterly, monthly or weekly reporting periods.
- Interpreted quarterly month labels as quarter-ending months (March, June, September and December).
- Interpreted Hungarian Paks weekly measurements using Monday–Sunday ISO weeks.
- Preserved complete weekly emission activities across calendar-year boundaries and redistributed adjacent annual emissions over non-overlapping days. Three annual reporting periods were affected.
- Constrained EF-based emissions using documented startup, shutdown and paired suspension–restart dates. This affected 69 reactor-year records.
- Included startup and shutdown dates as operating days; excluded suspension days through the day preceding restart.
- Did not apply operational date constraints to reported or ER-reconstructed emissions.
- Assumed uniform electricity production and associated EF-based emission rates across applicable operating days because subannual electricity production data were not incorporated.
- Accounted explicitly for leap years and differing month lengths.
- Generated monthly activities by summing daily activities.

## 10. NetCDF generation and visualization

- Generated configurable compressed NetCDF-4 products containing emission rates in Bq s⁻¹ per grid cell:

  $$Q_{i,j,t}=\frac{A_{i,j,t}\times10^9}{\Delta t_t}$$

- Provided grid-cell areas, spatial bounds, temporal bounds and timestep durations.
- Included metadata documenting data sources, reconstruction methodology, assumptions, manual corrections and limitations.
- Generated 1° × 1° daily and monthly products containing 5,844 and 192 timesteps, respectively.
- Produced 2023 and 2025 emission maps using the Mollweide equal-area projection and annual integrated activity in GBq per grid cell.

## 11. Baseline inventory results

- Final inventory contains 7,502 emission records covering 2010–2025.
- Cumulative emissions are 708.649737 TBq, equivalent to a mean annual emission of 44.290609 TBq/yr.
- Both daily and monthly NetCDF products conserve cumulative activity with relative numerical errors below $10^{-9}$.
- Numerical conservation has been verified, but independent scientific validation, sensitivity experiments and uncertainty characterization remain outstanding.
