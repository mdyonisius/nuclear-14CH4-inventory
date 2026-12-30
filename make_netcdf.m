%% Description
% Generate a spatially gridded, temporally resolved nuclear
% 14CH4 emission inventory for 2010-2025.
%
% User-configurable parameters:
%   Latitude grid resolution
%   Longitude grid resolution
%   Daily or monthly temporal resolution
%   Application of reactor operational dates
%   Spatial allocation of grouped reporting entities
%
% Input:
%   data/processed/gaseous_emissions_full.mat
%   data/processed/electricity_production_patched.mat
%
% Output:
%   output/netcdf/nuclear_14CH4_2010_2025_*.nc
%
% Methodology:
%   1. Recover physical reactor coordinates.
%   2. Apply documented coordinate corrections.
%   3. Assign physical reactors to the requested grid.
%   4. Resolve native emission reporting periods.
%   5. Allocate integrated activity to individual days.
%   6. Apply operational dates to EF-based emissions.
%   7. Aggregate daily activities to the requested resolution.
%   8. Convert integrated activity to Bq/s per grid cell.
%   9. Export compressed NetCDF with descriptive metadata.
%  10. Verify activity conservation after reading the file.
%
% Units:
%   Input activity : GBq per reporting period
%   Emission rate  : Bq/s per grid cell
%   Cell area      : m2
%   Coordinates    : decimal degrees
%
% Limitations:
%   Organic 14C is used as a proxy for 14CH4.
%   PHWR emissions remain unconstrained.
%   Residual releases from non-generating reactors are
%   not projected in 2024-2025.
%   Sub-reporting-period variability is not independently
%   constrained.
%   No inventory uncertainty is quantified.
%
% Dependencies:
%   merge_full_inventory.m
%   MATLAB NetCDF functions

clc
clear
close all

%% ========================================================
% USER CONFIGURATION
% =========================================================

dlat = 1.0;                  % Latitude resolution (degrees)
dlon = 1.0;                  % Longitude resolution (degrees)

temporalResolution = "daily";  % "daily" or "monthly"

applyOperatingDates = true;

% Treatment of grouped reporting entities spanning
% more than one grid cell:
%
% "error"                : Stop and identify affected group
% "electricity_weighted" : Allocate by annual generation

groupAllocation = "error";

% NetCDF compression level (0-9)

compressionLevel = 4;

%% ========================================================
% LOAD INVENTORY
% =========================================================

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

outputDir = fullfile(project.RootFolder, ...
    'output','netcdf');

if ~isfolder(outputDir)
    mkdir(outputDir);
end

load(fullfile(processedDir, ...
    'gaseous_emissions_full.mat'), ...
    'mergedEmissions','coordinatePatchLog');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity');

M = mergedEmissions;

E = electricity;

E.ReactorID = E.Country + "::" + E.Site;

E.YearKey = E.ReactorID + "::" + string(E.Year);

startYear = 2010;
endYear = 2025;

GBq_to_Bq = 1e9;
secondsPerDay = 86400;

expected_GBq = sum(M.C14_org_GBq);

assert(all(isfinite(M.C14_org_GBq) ...
    & M.C14_org_GBq >= 0), ...
    'Invalid emission activities.');

assert(numel(unique(E.YearKey)) == height(E), ...
    'Duplicate electricity reactor-years.');

%% Validate user configuration

assert(isscalar(dlat) && isfinite(dlat) && dlat > 0, ...
    'Invalid latitude resolution.');

assert(isscalar(dlon) && isfinite(dlon) && dlon > 0, ...
    'Invalid longitude resolution.');

assert(ismember(temporalResolution,["daily","monthly"]), ...
    'Invalid temporal resolution.');

assert(ismember(groupAllocation, ...
    ["error","electricity_weighted"]), ...
    'Invalid grouped allocation option.');

assert(abs(180/dlat-round(180/dlat)) < 1e-8, ...
    'Latitude resolution must divide 180 degrees.');

assert(abs(360/dlon-round(360/dlon)) < 1e-8, ...
    'Longitude resolution must divide 360 degrees.');

%% ========================================================
% DEFINE SPATIAL GRID
% =========================================================

nlat = round(180/dlat);
nlon = round(360/dlon);

latEdges = linspace(-90,90,nlat+1);
lonEdges = linspace(-180,180,nlon+1);

lat = (latEdges(1:end-1)+latEdges(2:end))/2;
lon = (lonEdges(1:end-1)+lonEdges(2:end))/2;

%% Calculate grid cell surface area

% Spherical Earth approximation.

EarthRadius = 6371008.8; % m

cellArea = EarthRadius^2 ...
    .* diff(deg2rad(lonEdges(:))) ...
    * diff(sind(latEdges(:)))';

% MATLAB dimensions: longitude x latitude

assert(isequal(size(cellArea),[nlon nlat]), ...
    'Unexpected cell area dimensions.');

%% ========================================================
% APPLY COORDINATE CORRECTIONS
% =========================================================

correctedIDs = unique(coordinatePatchLog.ReactorID);

for i = 1:numel(correctedIDs)

    D = coordinatePatchLog( ...
        coordinatePatchLog.ReactorID == correctedIDs(i),:);

    newLat = unique(D.NewLatitude);
    newLon = unique(D.NewLongitude);

    assert(isscalar(newLat) && isscalar(newLon), ...
        'Conflicting coordinate correction.');

    idx = E.ReactorID == correctedIDs(i);

    E.Latitude(idx) = newLat;
    E.Longitude(idx) = newLon;

end

%% ========================================================
% CONSTRUCT REACTOR SPATIAL LOOKUP
% =========================================================

members = cellfun(@(x) string(x(:)), ...
    M.ReactorIDs,'UniformOutput',false);

reactorIDs = unique(vertcat(members{:}));

nReactors = numel(reactorIDs);

reactorGridID = nan(nReactors,1);

for i = 1:nReactors

    D = E(E.ReactorID == reactorIDs(i),:);

    valid = isfinite(D.Latitude) ...
        & isfinite(D.Longitude) ...
        & abs(D.Latitude) <= 90 ...
        & abs(D.Longitude) <= 180 ...
        & ~(D.Latitude == 0 & D.Longitude == 0);

    assert(any(valid), ...
        'Missing coordinates for %s.', ...
        char(reactorIDs(i)));

    %% Assign coordinates to grid

    reactorLat = D.Latitude(valid);

    reactorLon = mod(D.Longitude(valid)+180,360)-180;

    ilat = discretize(reactorLat,latEdges);
    ilon = discretize(reactorLon,lonEdges);

    assert(all(isfinite(ilat) & isfinite(ilon)), ...
        'Invalid grid assignment.');

    cells = unique(sub2ind([nlon nlat],ilon,ilat));

    % Historical coordinates must be consistent at the
    % spatial resolution requested by the user.

    assert(numel(cells) == 1, ...
        'Coordinate conflict at requested resolution: %s', ...
        char(reactorIDs(i)));

    reactorGridID(i) = cells;

end

%% Identify occupied grid cells

occupiedCells = unique(reactorGridID);

[~,reactorCellIndex] = ismember( ...
    reactorGridID,occupiedCells);

nOccupied = numel(occupiedCells);

%% Match physical members to coordinate lookup

memberIndex = cell(height(M),1);

for i = 1:height(M)

    [found,loc] = ismember(members{i},reactorIDs);

    assert(all(found) && ~isempty(loc), ...
        'Unresolved physical reactor.');

    memberIndex{i} = unique(loc);

end

fprintf('\nSpatial grid:\n\n');

fprintf('Latitude resolution  : %.4f degrees\n',dlat);
fprintf('Longitude resolution : %.4f degrees\n',dlon);
fprintf('Latitude cells       : %d\n',nlat);
fprintf('Longitude cells      : %d\n',nlon);
fprintf('Physical reactors    : %d\n',nReactors);
fprintf('Occupied grid cells  : %d\n',nOccupied);

%% ========================================================
% DEFINE DAILY TIME AXIS
% =========================================================

timeStart = datetime(startYear,1,1);

timeEnd = datetime(endYear+1,1,1);

nDays = days(timeEnd-timeStart);

dailyDates = timeStart + days((0:nDays-1)');

%% ========================================================
% IDENTIFY ORIGINAL REPORTING PERIODS
% =========================================================

periodStart = NaT(height(M),1);
periodEnd = NaT(height(M),1);

for i = 1:height(M)

    y = M.Year(i);
    m = M.Month(i);
    w = M.Week(i);

    switch M.Resolution(i)

        case "annual"

            periodStart(i) = datetime(y,1,1);
            periodEnd(i) = datetime(y+1,1,1);

        case "quarterly"

            % Source uses quarter-ending months:
            % March, June, September and December.

            assert(ismember(m,[3 6 9 12]), ...
                'Invalid quarterly month.');

            periodStart(i) = datetime(y,m-2,1);

            periodEnd(i) = periodStart(i) ...
                + calmonths(3);

        case "monthly"

            assert(ismember(m,1:12), ...
                'Invalid reporting month.');

            periodStart(i) = datetime(y,m,1);

            periodEnd(i) = periodStart(i) ...
                + calmonths(1);

        case "weekly"

            assert(ismember(w,1:53), ...
                'Invalid reporting week.');

            % ISO week 1 contains January 4.
            % ISO weeks begin on Monday.

            jan4 = datetime(y,1,4);

            firstMonday = jan4 ...
                - days(mod(weekday(jan4)+5,7));

            periodStart(i) = firstMonday ...
                + days(7*(w-1));

            periodEnd(i) = periodStart(i) + days(7);

            % Thursday determines the ISO week-year.

            assert(year(periodStart(i)+days(3)) == y, ...
                'Invalid ISO week-year.');

            if isfinite(m)

                assert(month(periodStart(i)+days(3)) == m, ...
                    'Weekly month inconsistent with ISO week.');

            end

        otherwise

            error('Unknown reporting resolution.');

    end

end

%% Convert reporting periods to daily indices

firstDay = days(periodStart-timeStart)+1;

lastDay = days(periodEnd-timeStart);

assert(all(firstDay >= 1 & lastDay <= nDays ...
    & firstDay <= lastDay), ...
    'Reporting period extends outside inventory.');

%% ========================================================
% IDENTIFY CROSS-YEAR WEEKLY OVERLAPS
% =========================================================

% Weekly measurements retain their native ISO week dates.
%
% If an ISO week overlaps an adjacent annual reporting
% period for the same reactors, retain the weekly record
% and distribute the annual activity over its remaining days.
%
% This preserves each reported activity while preventing
% duplicate temporal allocation of reporting coverage.

weeklyMask = false(nReactors,nDays);

weeklyRows = find(M.Resolution == "weekly");

for j = 1:numel(weeklyRows)

    i = weeklyRows(j);

    r = memberIndex{i};

    d = firstDay(i):lastDay(i);

    assert(~any(weeklyMask(r,d),'all'), ...
        'Overlapping weekly records.');

    weeklyMask(r,d) = true;

end

%% ========================================================
% PREPARE OPERATIONAL DATE CONSTRAINTS
% =========================================================

isEF = ismember(M.EmissionMethod,[
    "historical_EF"
    "country_EF"
    "global_EF"
    "effective_individual_EF"
    "effective_group_EF"
    "effective_sister_EF"
    ]);

operatingMask = true(nReactors,nDays);

if applyOperatingDates

    efIDs = unique(M.ReactorID(isEF));

    for i = 1:numel(efIDs)

        [found,r] = ismember(efIDs(i),reactorIDs);

        assert(found,'Missing EF reactor.');

        D = E(E.ReactorID == efIDs(i),:);

        % Exclude unresolved date-review rows.

        if any(D.DateReview)

            warning('Unresolved date-review rows for %s.', ...
                char(efIDs(i)));

            D = D(~D.DateReview,:);

        end

        operatingMask(r,:) = ...
            getOperatingMask(D,dailyDates,efIDs(i))';

    end

end

%% ========================================================
% ALLOCATE EMISSIONS TO DAILY GRID
% =========================================================

% Store only occupied grid cells during calculation.
% This avoids allocating a full global daily 3D array.

dailyActivity_GBq = zeros(nOccupied,nDays);

claimed = weeklyMask;

nDateConstrained = 0;
nSplitRecords = 0;
nTrimmedAnnual = 0;

for i = 1:height(M)

    r = memberIndex{i};

    d = firstDay(i):lastDay(i);

    activity = M.C14_org_GBq(i);

    %% Resolve overlap with native weekly periods

    if M.Resolution(i) ~= "weekly"

        overlap = weeklyMask(r,d);

        if any(overlap,'all')

            assert(M.Resolution(i) == "annual", ...
                'Unexpected overlap with weekly emissions.');

            assert(all(all(overlap == overlap(1,:),1)), ...
                'Partial reactor-group temporal overlap.');

            d = d(~overlap(1,:));

            nTrimmedAnnual = nTrimmedAnnual + 1;

        end

        assert(~any(claimed(r,d),'all'), ...
            'Duplicate temporal coverage for record %d.',i);

        claimed(r,d) = true;

    end

    if activity == 0
        continue
    end

    %% Apply operational date constraints

    if isEF(i) && applyOperatingDates

        assert(numel(r) == 1, ...
            'EF allocation requires individual reactor.');

        activeDays = operatingMask(r,d);

        if ~all(activeDays)

            nDateConstrained = nDateConstrained + 1;

        end

        d = d(activeDays);

    end

    assert(~isempty(d), ...
        'Positive activity but no valid allocation days: %d',i);

    %% Determine spatial allocation

    cells = reactorCellIndex(r);

    uniqueCells = unique(cells);

    if numel(uniqueCells) == 1

        % No spatial disaggregation necessary.

        dailyActivity_GBq(uniqueCells,d) = ...
            dailyActivity_GBq(uniqueCells,d) ...
            + activity/numel(d);

    else

        %% Group spans multiple grid cells

        if groupAllocation == "error"

            error(['Reporting group spans multiple grid cells: ' ...
                '%s, %s, %d'], ...
                char(M.Country(i)), ...
                char(M.Reactor(i)),M.Year(i));

        end

        %% Optional electricity-weighted spatial allocation

        keys = reactorIDs(r) + "::" + string(M.Year(i));

        [found,loc] = ismember(keys,E.YearKey);

        assert(all(found), ...
            'Incomplete electricity data for spatial allocation.');

        power = E.Electricity_supplied_GWh(loc);

        assert(all(isfinite(power) & power >= 0) ...
            && sum(power) > 0, ...
            'Invalid electricity weights for spatial allocation.');

        weights = power/sum(power);

        for j = 1:numel(r)

            dailyActivity_GBq(cells(j),d) = ...
                dailyActivity_GBq(cells(j),d) ...
                + activity*weights(j)/numel(d);

        end

        nSplitRecords = nSplitRecords + 1;

    end

end

%% ========================================================
% CHECK WEEKLY-YEAR COVERAGE
% =========================================================

% Diagnose any unrepresented calendar days associated
% with transitions between ISO weeks and annual reporting.

weeklyGroups = unique(M.ReportingID(weeklyRows));

for i = 1:numel(weeklyGroups)

    rows = find(M.ReportingID == weeklyGroups(i) ...
        & M.Resolution == "weekly");

    r = memberIndex{rows(1)};

    weeklyYears = unique(M.Year(rows));

    for j = 1:numel(weeklyYears)

        d = year(dailyDates) == weeklyYears(j);

        missingDays = sum(~claimed(r(1),d));

        if missingDays > 0

            warning('%s, %d: %d uncovered calendar days.', ...
                char(weeklyGroups(i)), ...
                weeklyYears(j),missingDays);

        end

    end

end

%% ========================================================
% VERIFY DAILY ACTIVITY CONSERVATION
% =========================================================

allocated_GBq = sum(dailyActivity_GBq,'all');

assert(abs(allocated_GBq-expected_GBq) < 1e-5, ...
    'Daily activity conservation failed.');

fprintf('\nTemporal allocation:\n\n');

fprintf('Daily timesteps              : %d\n',nDays);
fprintf('EF records date-constrained  : %d\n',nDateConstrained);
fprintf('Annual periods trimmed       : %d\n',nTrimmedAnnual);
fprintf('Spatially split records      : %d\n',nSplitRecords);
fprintf('Original activity            : %.9f TBq\n', ...
    expected_GBq/1000);
fprintf('Allocated activity           : %.9f TBq\n', ...
    allocated_GBq/1000);

%% ========================================================
% AGGREGATE TO REQUESTED TEMPORAL RESOLUTION
% =========================================================

switch temporalResolution

    case "daily"

        timeEdges = (0:nDays)';

        activity_GBq = dailyActivity_GBq;

    case "monthly"

        monthEdges = ...
            (timeStart:calmonths(1):timeEnd)';

        timeEdges = days(monthEdges-timeStart);

        nMonths = numel(timeEdges)-1;

        activity_GBq = zeros(nOccupied,nMonths);

        dayBin = discretize((0:nDays-1)',timeEdges);

        for t = 1:nMonths

            activity_GBq(:,t) = sum( ...
                dailyActivity_GBq(:,dayBin == t),2);

        end

end

ntime = numel(timeEdges)-1;

%% Define time centers and timestep duration

time = (timeEdges(1:end-1)+timeEdges(2:end))/2;

timestepSeconds = diff(timeEdges)*secondsPerDay;

%% Verify activity conservation

assert(abs(sum(activity_GBq,'all') ...
    - expected_GBq) < 1e-5, ...
    'Temporal aggregation failed.');

%% Convert integrated activity to mean emission rate

emissionRate = activity_GBq*GBq_to_Bq ...
    ./ timestepSeconds';

% Units: Bq/s per grid cell.

%% Verify emission rate integration

recovered_GBq = sum( ...
    emissionRate .* timestepSeconds','all') ...
    / GBq_to_Bq;

assert(abs(recovered_GBq-expected_GBq) < 1e-5, ...
    'Emission rate conversion failed.');

%% ========================================================
% CREATE NETCDF FILE
% =========================================================

filename = fullfile(outputDir,sprintf( ...
    'nuclear_14CH4_%d_%d_%gdegLat_%gdegLon_%s.nc', ...
    startYear,endYear,dlat,dlon, ...
    char(temporalResolution)));

% Write to a temporary file first.
% Replace final output only after conservation checks pass.

tempFile = [tempname(outputDir) '.nc'];

%% Spatial coordinate variables

nccreate(tempFile,'lon', ...
    'Dimensions',{'lon',nlon}, ...
    'Datatype','double', ...
    'Format','netcdf4');

nccreate(tempFile,'lat', ...
    'Dimensions',{'lat',nlat}, ...
    'Datatype','double');

ncwrite(tempFile,'lon',lon(:));
ncwrite(tempFile,'lat',lat(:));

%% Time coordinate

nccreate(tempFile,'time', ...
    'Dimensions',{'time',ntime}, ...
    'Datatype','double');

ncwrite(tempFile,'time',time);

%% Coordinate bounds

nccreate(tempFile,'lon_bnds', ...
    'Dimensions',{'nv',2,'lon',nlon}, ...
    'Datatype','double');

nccreate(tempFile,'lat_bnds', ...
    'Dimensions',{'nv',2,'lat',nlat}, ...
    'Datatype','double');

nccreate(tempFile,'time_bnds', ...
    'Dimensions',{'nv',2,'time',ntime}, ...
    'Datatype','double');

ncwrite(tempFile,'lon_bnds', ...
    [lonEdges(1:end-1);lonEdges(2:end)]);

ncwrite(tempFile,'lat_bnds', ...
    [latEdges(1:end-1);latEdges(2:end)]);

ncwrite(tempFile,'time_bnds', ...
    [timeEdges(1:end-1)';timeEdges(2:end)']);

%% Timestep duration

nccreate(tempFile,'timestep_seconds', ...
    'Dimensions',{'time',ntime}, ...
    'Datatype','double');

ncwrite(tempFile,'timestep_seconds',timestepSeconds);

%% Grid cell area

nccreate(tempFile,'cell_area', ...
    'Dimensions',{'lon',nlon,'lat',nlat}, ...
    'Datatype','double', ...
    'DeflateLevel',compressionLevel);

ncwrite(tempFile,'cell_area',cellArea);

%% Main emission variable

% Write in small time blocks to limit memory consumption.

blockSize = max(1,min(8, ...
    floor(64*1024^2/(4*nlon*nlat))));

nccreate(tempFile,'emission_rate', ...
    'Dimensions',{'lon',nlon,'lat',nlat,'time',ntime}, ...
    'Datatype','single', ...
    'DeflateLevel',compressionLevel, ...
    'Shuffle',true, ...
    'ChunkSize',[min(nlon,90),min(nlat,45),blockSize]);

%% ========================================================
% WRITE EMISSION DATA
% =========================================================

fprintf('\nWriting NetCDF emission data...\n\n');

written_GBq = 0;

for first = 1:blockSize:ntime

    last = min(first+blockSize-1,ntime);

    t = first:last;

    nb = numel(t);

    % Populate occupied cells; all other cells are zero.

    slab = zeros(nlon*nlat,nb,'single');

    slab(occupiedCells,:) = single(emissionRate(:,t));

    slab = reshape(slab,[nlon nlat nb]);

    ncwrite(tempFile,'emission_rate', ...
        slab,[1 1 first]);

    %% Read back written data and verify activity

    check = ncread(tempFile,'emission_rate', ...
        [1 1 first],[nlon nlat nb]);

    check = reshape(double(check),nlon*nlat,nb);

    written_GBq = written_GBq ...
        + sum(sum(check,1).*timestepSeconds(t)') ...
        / GBq_to_Bq;

    if mod(first-1,blockSize*50) == 0 || last == ntime

        fprintf('Written %d / %d timesteps\n',last,ntime);

    end

end

%% ========================================================
% NETCDF VARIABLE METADATA
% =========================================================

%% Longitude

ncwriteatt(tempFile,'lon','standard_name','longitude');

ncwriteatt(tempFile,'lon','long_name', ...
    'Longitude of grid cell center');

ncwriteatt(tempFile,'lon','units','degrees_east');

ncwriteatt(tempFile,'lon','axis','X');

ncwriteatt(tempFile,'lon','bounds','lon_bnds');

%% Latitude

ncwriteatt(tempFile,'lat','standard_name','latitude');

ncwriteatt(tempFile,'lat','long_name', ...
    'Latitude of grid cell center');

ncwriteatt(tempFile,'lat','units','degrees_north');

ncwriteatt(tempFile,'lat','axis','Y');

ncwriteatt(tempFile,'lat','bounds','lat_bnds');

%% Time

ncwriteatt(tempFile,'time','standard_name','time');

ncwriteatt(tempFile,'time','long_name', ...
    'Center of emission averaging interval');

ncwriteatt(tempFile,'time','units', ...
    'days since 2010-01-01 00:00:00');

ncwriteatt(tempFile,'time','calendar', ...
    'proleptic_gregorian');

ncwriteatt(tempFile,'time','axis','T');

ncwriteatt(tempFile,'time','bounds','time_bnds');

%% Timestep duration

ncwriteatt(tempFile,'timestep_seconds','long_name', ...
    'Duration of emission averaging interval');

ncwriteatt(tempFile,'timestep_seconds','units','s');

%% Grid cell surface area

ncwriteatt(tempFile,'cell_area','standard_name', ...
    'cell_area');

ncwriteatt(tempFile,'cell_area','long_name', ...
    'Horizontal surface area of grid cell');

ncwriteatt(tempFile,'cell_area','units','m2');

ncwriteatt(tempFile,'cell_area','comment', ...
    'Calculated using a spherical Earth radius of 6371008.8 m.');

%% Emission rate

ncwriteatt(tempFile,'emission_rate','long_name', ...
    'Nuclear power plant radiocarbon methane emission rate');

ncwriteatt(tempFile,'emission_rate','units','Bq s-1');

ncwriteatt(tempFile,'emission_rate','cell_methods', ...
    'area: sum time: mean');

ncwriteatt(tempFile,'emission_rate','cell_measures', ...
    'area: cell_area');

ncwriteatt(tempFile,'emission_rate','comment', ...
    ['Integrated organic radiocarbon activity released ' ...
    'per second within each horizontal grid cell. ' ...
    'Organic radiocarbon is used as a proxy for 14CH4. ' ...
    'Values are not normalized by grid cell surface area. ' ...
    'Multiply by timestep_seconds to recover emitted Bq. ' ...
    'Divide by cell_area to obtain Bq m-2 s-1.']);

%% ========================================================
% GLOBAL NETCDF METADATA
% =========================================================

ncwriteatt(tempFile,'/','Conventions','CF-1.8');

ncwriteatt(tempFile,'/','title', ...
    'Global nuclear power plant 14CH4 emission inventory, 2010-2025');

ncwriteatt(tempFile,'/','institution', ...
    'Institute of Arctic and Alpine Research, University of Colorado Boulder');

ncwriteatt(tempFile,'/','creator_name', ...
    'Michael Dyonisius');

ncwriteatt(tempFile,'/','inventory_version','0.1.0');

ncwriteatt(tempFile,'/','summary', ...
    ['Global gridded nuclear power plant radiocarbon methane ' ...
    'emission inventory for 2010-2025. The inventory uses ' ...
    'reported organic radiocarbon emissions where available ' ...
    'and reconstructs missing emissions using emission ratios ' ...
    'and electricity-normalized emission factors. ' ...
    'Emissions for 2024-2025 are projected using effective ' ...
    'historical emission factors and annual electricity production.']);

%% Data sources

ncwriteatt(tempFile,'/','electricity_data_source', ...
    'https://doi.org/10.5281/zenodo.14535156');

ncwriteatt(tempFile,'/','gaseous_emission_data_source', ...
    'https://doi.org/10.5281/zenodo.15034662');

ncwriteatt(tempFile,'/','source', ...
    ['gaseous_emissions_full.mat; ' ...
    'electricity_production_patched.mat']);

%% Included reactor types

ncwriteatt(tempFile,'/','reactor_types', ...
    'PWR, VVER, BWR, HWGCR');

ncwriteatt(tempFile,'/','historical_period','2010-2023');

ncwriteatt(tempFile,'/','projection_period','2024-2025');

%% Historical reconstruction methodology

ncwriteatt(tempFile,'/','historical_methodology', ...
    ['The highest available reporting resolution is retained ' ...
    'after reconciliation of overlapping records. ' ...
    'Missing organic emissions are reconstructed using ' ...
    'historical, country-specific or global emission ratios. ' ...
    'Remaining reactor-year gaps are estimated using ' ...
    'historical, country-specific or global emission factors.']);

ncwriteatt(tempFile,'/','emission_ratio_methodology', ...
    ['Emission ratio is organic 14C divided by total 14C. ' ...
    'Historical ratios are based on original annual reports. ' ...
    'Global ratios are reactor-count weighted and exclude USA.']);

ncwriteatt(tempFile,'/','emission_factor_methodology', ...
    ['Emission factors are expressed internally as GBq/GWh. ' ...
    'Historical and country emission factors are electricity ' ...
    'weighted. Global factors exclude USA. ' ...
    'At least three independent donor units are required ' ...
    'for country-specific EF assignment.']);

%% Forward projection methodology

ncwriteatt(tempFile,'/','projection_methodology', ...
    ['Effective historical emission factors are calculated ' ...
    'from the completed 2010-2023 inventory as cumulative ' ...
    'generation-associated organic activity divided by ' ...
    'cumulative electricity production. ' ...
    'Effective individual, group and sister-reactor factors ' ...
    'are used for 2024-2025. ' ...
    'Emission factors are assumed temporally constant.']);

ncwriteatt(tempFile,'/','sister_reactor_assignments', ...
    ['Shin-Hanul-2 from Shin-Hanul-1; ' ...
    'Barakah-4 from Barakah 1-3; ' ...
    'Vogtle-4 from Vogtle-3.']);

%% Estimation methods

methodNames = [
    "reported"
    "historical_ER"
    "country_ER"
    "global_ER"
    "historical_EF"
    "country_EF"
    "global_EF"
    "effective_individual_EF"
    "effective_group_EF"
    "effective_sister_EF"
    ];

ncwriteatt(tempFile,'/','estimation_methods', ...
    char(strjoin(methodNames,', ')));

%% Spatial methodology

ncwriteatt(tempFile,'/','spatial_allocation', ...
    ['Reactor coordinates are assigned to a regular global ' ...
    'latitude-longitude grid. Combined emissions from grouped ' ...
    'reporting entities are retained when all physical members ' ...
    'occupy the same grid cell.']);

ncwriteatt(tempFile,'/','multi_cell_group_policy', ...
    char(groupAllocation));

ncwriteatt(tempFile,'/','latitude_resolution_degrees',dlat);

ncwriteatt(tempFile,'/','longitude_resolution_degrees',dlon);

ncwriteatt(tempFile,'/','geospatial_lat_min',-90);

ncwriteatt(tempFile,'/','geospatial_lat_max',90);

ncwriteatt(tempFile,'/','geospatial_lon_min',-180);

ncwriteatt(tempFile,'/','geospatial_lon_max',180);

%% Temporal methodology

ncwriteatt(tempFile,'/','temporal_resolution', ...
    char(temporalResolution));

ncwriteatt(tempFile,'/','time_coverage_start', ...
    '2010-01-01T00:00:00');

ncwriteatt(tempFile,'/','time_coverage_end', ...
    '2026-01-01T00:00:00');

ncwriteatt(tempFile,'/','temporal_allocation', ...
    ['Activity is distributed uniformly over the original ' ...
    'annual, quarterly, monthly or weekly reporting periods. ' ...
    'Quarterly records use quarter-ending month labels. ' ...
    'Weekly records use Monday-Sunday ISO weeks. ' ...
    'Adjacent annual periods exclude days already covered ' ...
    'by weekly records. Annual activity is conserved. ' ...
    'Monthly output is obtained by aggregating daily activities.']);

ncwriteatt(tempFile,'/','operating_date_constraints', ...
    double(applyOperatingDates));

ncwriteatt(tempFile,'/','operating_date_methodology', ...
    ['When enabled, EF-generated emissions are allocated ' ...
    'only between known startup and shutdown dates, ' ...
    'inclusive, excluding documented suspension intervals ' ...
    'with paired restart dates. Unresolved date-review rows ' ...
    'and unpaired suspension events are not used. ' ...
    'Reported and ER-reconstructed emissions are not ' ...
    'restricted by operational dates.']);

%% Document manual corrections

ncwriteatt(tempFile,'/','manual_corrections', ...
    ['Reactor operational dates corrected for Tianwan-1, ' ...
    'Yangjiang-3, Shimane-2 and Dresden-1. ' ...
    'Akademik Lomonosov units assigned to their docked ' ...
    'location at Pevek, Russia (69.7 N, 170.3 E). ' ...
    'A hypothesized organic-inorganic emission swap is ' ...
    'applied to Krsko, Slovenia.']);

ncwriteatt(tempFile,'/','mixed_reactor_reporting', ...
    ['Mixed PWR-PHWR discharge records from the Qinshan-' ...
    'Fangjiashan reporting group are excluded. Seven PWR ' ...
    'units are reconstructed using Chinese country EF. ' ...
    'PHWR emissions remain unconstrained.']);

%% Limitations

ncwriteatt(tempFile,'/','limitations', ...
    ['Organic radiocarbon emissions are assumed to represent ' ...
    '14CH4. PHWR emissions and other excluded reactor types ' ...
    'are unconstrained rather than assumed zero. ' ...
    'Residual emissions from non-generating reactors are ' ...
    'not projected for 2024-2025. ' ...
    'Variability below the original reporting resolution is ' ...
    'not independently constrained. ' ...
    'Unrepresented reporting days are not filled with ' ...
    'additional estimated activity. ' ...
    'Zero grid cell values indicate no assigned inventory ' ...
    'activity, not proof that actual emissions are zero. ' ...
    'No uncertainty fields are supplied. ' ...
    'No vertical emission distribution is imposed.']);

%% Inventory conservation diagnostics

ncwriteatt(tempFile,'/','inventory_records',height(M));

ncwriteatt(tempFile,'/','physical_reactors',nReactors);

ncwriteatt(tempFile,'/','occupied_grid_cells',nOccupied);

ncwriteatt(tempFile,'/','input_total_activity_TBq', ...
    expected_GBq/1000);

ncwriteatt(tempFile,'/','output_total_activity_TBq', ...
    written_GBq/1000);

ncwriteatt(tempFile,'/','mean_annual_emissions_TBq', ...
    expected_GBq/1000/(endYear-startYear+1));

ncwriteatt(tempFile,'/','date_constrained_records', ...
    nDateConstrained);

ncwriteatt(tempFile,'/','spatially_split_records', ...
    nSplitRecords);

ncwriteatt(tempFile,'/','trimmed_annual_periods', ...
    nTrimmedAnnual);

%% Creation metadata

created = datetime('now','TimeZone','UTC', ...
    'Format','yyyy-MM-dd''T''HH:mm:ss''Z''');

ncwriteatt(tempFile,'/','date_created',char(created));

ncwriteatt(tempFile,'/','history', ...
    ['Created by make_netcdf.m on ' char(created)]);

ncwriteatt(tempFile,'/','software', ...
    ['MATLAB ' version]);

%% ========================================================
% FINAL CONSERVATION CHECK
% =========================================================

difference_GBq = written_GBq-expected_GBq;

relativeError = abs(difference_GBq)/expected_GBq;

% Allow single-precision storage rounding.

assert(relativeError < 1e-6, ...
    'NetCDF activity conservation failed.');

ncwriteatt(tempFile,'/','relative_conservation_error', ...
    relativeError);

%% Publish verified NetCDF file

[success,message] = movefile(tempFile,filename,'f');

assert(success,'%s',message);

%% ========================================================
% DISPLAY ANNUAL EMISSION SUMMARY
% =========================================================

annualSummary = table((startYear:endYear)', ...
    'VariableNames',{'Year'});

annualSummary.ReportingYear_TBq = ...
    zeros(height(annualSummary),1);

annualSummary.CalendarYear_TBq = ...
    zeros(height(annualSummary),1);

for i = 1:height(annualSummary)

    y = annualSummary.Year(i);

    annualSummary.ReportingYear_TBq(i) = ...
        sum(M.C14_org_GBq(M.Year == y))/1000;

    annualSummary.CalendarYear_TBq(i) = ...
        sum(dailyActivity_GBq(:,year(dailyDates) == y), ...
        'all')/1000;

end

annualSummary.Difference_TBq = ...
    annualSummary.CalendarYear_TBq ...
    - annualSummary.ReportingYear_TBq;

fprintf('\nAnnual emission conservation:\n\n');

disp(annualSummary);

%% ========================================================
% DISPLAY FINAL SUMMARY
% =========================================================

fprintf('\n========================================\n');
fprintf('NETCDF GENERATION COMPLETED\n');
fprintf('========================================\n');

fprintf('Spatial resolution : %g x %g degrees\n', ...
    dlat,dlon);

fprintf('Temporal resolution: %s\n',temporalResolution);

fprintf('Longitude cells    : %d\n',nlon);
fprintf('Latitude cells     : %d\n',nlat);
fprintf('Time steps         : %d\n',ntime);

fprintf('Input activity     : %.9f TBq\n', ...
    expected_GBq/1000);

fprintf('Output activity    : %.9f TBq\n', ...
    written_GBq/1000);

fprintf('Relative error     : %.4e\n',relativeError);

fprintf('\nNetCDF saved to:\n%s\n',filename);

%% ========================================================
% LOCAL FUNCTION: REACTOR OPERATING DAYS
% =========================================================

function active = getOperatingMask(D,dates,reactorID)

    active = true(size(dates));

    %% Recover documented startup and shutdown dates

    startDates = unique(D.StartDate(~isnat(D.StartDate)));

    stopDates = unique(D.ShutdownDate(~isnat(D.ShutdownDate)));

    assert(numel(startDates) <= 1, ...
        'Conflicting startup dates for %s.',char(reactorID));

    assert(numel(stopDates) <= 1, ...
        'Conflicting shutdown dates for %s.',char(reactorID));

    if ~isempty(startDates)

        active = active & dates >= startDates;

    end

    if ~isempty(stopDates)

        active = active & dates <= stopDates;

    end

    if ~isempty(startDates) && ~isempty(stopDates)

        assert(stopDates >= startDates, ...
            'Invalid operating period for %s.',char(reactorID));

    end

    %% Recover documented suspension and restart dates

    suspensionDates = unique( ...
        D.SuspensionDate(~isnat(D.SuspensionDate)));

    restartDates = unique( ...
        D.RestartDate(~isnat(D.RestartDate)));

    usedRestart = false(size(restartDates));

    for i = 1:numel(suspensionDates)

        j = find(restartDates >= suspensionDates(i) ...
            & ~usedRestart,1,'first');

        if isempty(j)

            warning('Unpaired suspension date for %s.', ...
                char(reactorID));

            continue

        end

        suspended = dates >= suspensionDates(i) ...
            & dates < restartDates(j);

        active(suspended) = false;

        usedRestart(j) = true;

    end

end