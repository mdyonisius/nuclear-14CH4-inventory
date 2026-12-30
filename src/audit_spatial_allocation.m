%% Description
% Audit spatial consistency of the historical emission inventory
% using a global 1 x 1 degree latitude-longitude grid.
%
% Check whether reactor coordinates remain in the same grid
% cell across historical electricity records, and whether
% grouped reporting entities occupy a single grid cell.
%
% Input:
%   data/processed/gaseous_emissions_merged.mat
%   data/processed/electricity_production_patched.mat
%
% Output:
%   data/processed/spatial_allocation_audit.mat
%
% Assumptions:
%   Grid edges are integer degrees.
%   Grid centers are half-integer degrees.
%   Coordinates are obtained from the electricity dataset.
%   No emissions or original coordinates are modified.

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_merged.mat'), ...
    'mergedEmissions');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity');

M = mergedEmissions;

E = electricity;

E.ReactorID = E.Country + "::" + E.Site;

%% Correct Akademik Lomonosov coordinates

% Floating nuclear power plant docked at Pevek, Russia.
% Approximate operational location.
% Source:
% https://www.gem.wiki/Akademik_Lomonosov_nuclear_power_plant

floatingReactors = [
    "Russia::Akademik Lomonosov-1"
    "Russia::Akademik Lomonosov-2"
    ];

lat_Pevek = 69.7;
lon_Pevek = 170.3;

%% Correct electricity coordinates

idx = ismember(E.ReactorID,floatingReactors);

E.Latitude(idx) = lat_Pevek;
E.Longitude(idx) = lon_Pevek;

%% Correct merged emission coordinates

idx = ismember(M.ReactorID,floatingReactors);

M.Latitude(idx) = lat_Pevek;
M.Longitude(idx) = lon_Pevek;

fprintf('Akademik Lomonosov emission records corrected: %d\n', ...
    sum(idx));

%% Define global 1 x 1 degree grid

latEdges = -90:1:90;
lonEdges = -180:1:180;

latCenters = -89.5:1:89.5;
lonCenters = -179.5:1:179.5;

%% Assign electricity records to grid cells

E.GridID = assignGrid(E.Latitude,E.Longitude);

%% Identify all physical reactors in merged inventory

members = cellfun(@(x) string(x(:)), ...
    M.ReactorIDs,'UniformOutput',false);

reactorIDs = unique(vertcat(members{:}));

n = numel(reactorIDs);

%% Audit reactor coordinate consistency

reactorCoordinates = table(reactorIDs, ...
    'VariableNames',{'ReactorID'});

reactorCoordinates.N_records = zeros(n,1);

reactorCoordinates.N_invalid_coordinates = zeros(n,1);

reactorCoordinates.N_grid_cells = zeros(n,1);

reactorCoordinates.GridIDs = cell(n,1);

reactorCoordinates.GridID = nan(n,1);

reactorCoordinates.GridLat = nan(n,1);

reactorCoordinates.GridLon = nan(n,1);

reactorCoordinates.SpatialStatus = strings(n,1);

for i = 1:n

    D = E(E.ReactorID == reactorIDs(i),:);

    cells = unique(D.GridID(isfinite(D.GridID)));

    reactorCoordinates.N_records(i) = height(D);

    reactorCoordinates.N_invalid_coordinates(i) = ...
        sum(~isfinite(D.GridID));

    reactorCoordinates.N_grid_cells(i) = numel(cells);

    reactorCoordinates.GridIDs{i} = cells;

    if isempty(cells)

        reactorCoordinates.SpatialStatus(i) = ...
            "missing_coordinates";

    elseif numel(cells) == 1

        reactorCoordinates.GridID(i) = cells;

        [ilat,ilon] = ind2sub([180 360],cells);

        reactorCoordinates.GridLat(i) = ...
            latCenters(ilat);

        reactorCoordinates.GridLon(i) = ...
            lonCenters(ilon);

        reactorCoordinates.SpatialStatus(i) = ...
            "consistent";

    else

        reactorCoordinates.SpatialStatus(i) = ...
            "multiple_grid_cells";

    end

end

%% Identify inconsistent reactor coordinates

reactorReview = reactorCoordinates( ...
    reactorCoordinates.SpatialStatus ~= "consistent",:);

fprintf('\nReactors requiring spatial review:\n\n');

disp(reactorReview);

%% Audit grouped reporting entities

groupIDs = unique(M.ReportingID(M.IsGrouped));

nGroups = numel(groupIDs);

groupAudit = table(groupIDs, ...
    'VariableNames',{'ReportingID'});

groupAudit.Country = strings(nGroups,1);
groupAudit.Reactor = strings(nGroups,1);
groupAudit.ReactorType = strings(nGroups,1);

groupAudit.N_reactors = zeros(nGroups,1);
groupAudit.N_records = zeros(nGroups,1);
groupAudit.N_grid_cells = zeros(nGroups,1);

groupAudit.GridIDs = cell(nGroups,1);

groupAudit.GridID = nan(nGroups,1);
groupAudit.GridLat = nan(nGroups,1);
groupAudit.GridLon = nan(nGroups,1);

groupAudit.Org_GBq = zeros(nGroups,1);

groupAudit.SpatialStatus = strings(nGroups,1);

for i = 1:nGroups

    D = M(M.ReportingID == groupIDs(i) ...
        & M.IsGrouped,:);

    groupAudit.Country(i) = D.Country(1);
    groupAudit.Reactor(i) = D.Reactor(1);
    groupAudit.ReactorType(i) = D.ReactorType(1);

    groupAudit.N_records(i) = height(D);

    groupAudit.Org_GBq(i) = sum(D.C14_org_GBq);

    %% Identify reactor members

    members = cellfun(@(x) string(x(:)), ...
        D.ReactorIDs,'UniformOutput',false);

    ids = unique(vertcat(members{:}));

    groupAudit.N_reactors(i) = numel(ids);

    %% Match reactor grid cells

    [found,loc] = ismember(ids, ...
        reactorCoordinates.ReactorID);

    assert(all(found), ...
        'Grouped reactor missing from coordinate lookup.');

    C = reactorCoordinates(loc,:);

    cells = unique(vertcat(C.GridIDs{:}));

    groupAudit.N_grid_cells(i) = numel(cells);

    groupAudit.GridIDs{i} = cells;

    %% Classify group spatial consistency

    if any(C.SpatialStatus == "missing_coordinates")

        groupAudit.SpatialStatus(i) = ...
            "missing_coordinates";

    elseif any(C.SpatialStatus == "multiple_grid_cells")

        groupAudit.SpatialStatus(i) = ...
            "reactor_coordinate_conflict";

    elseif numel(cells) == 1

        groupAudit.GridID(i) = cells;

        [ilat,ilon] = ind2sub([180 360],cells);

        groupAudit.GridLat(i) = latCenters(ilat);

        groupAudit.GridLon(i) = lonCenters(ilon);

        groupAudit.SpatialStatus(i) = ...
            "same_grid_cell";

    else

        groupAudit.SpatialStatus(i) = ...
            "multiple_grid_cells";

    end

end

%% Summarize grouped emissions

groupAudit.Org_TBq = groupAudit.Org_GBq ./ 1000;

groupReview = groupAudit( ...
    groupAudit.SpatialStatus ~= "same_grid_cell",:);

fprintf('\nGrouped reporting entities:\n\n');

disp(groupAudit(:,{
    'Country'
    'Reactor'
    'ReactorType'
    'N_reactors'
    'N_grid_cells'
    'GridLat'
    'GridLon'
    'Org_TBq'
    'SpatialStatus'
    }));

fprintf('\nGroups requiring spatial review:\n\n');

disp(groupReview);

%% Summarize spatial classifications

[G,groupSummary] = findgroups( ...
    groupAudit(:,{'SpatialStatus'}));

groupSummary.N_groups = splitapply( ...
    @numel,groupAudit.ReportingID,G);

groupSummary.N_records = splitapply( ...
    @sum,groupAudit.N_records,G);

groupSummary.Org_TBq = splitapply( ...
    @sum,groupAudit.Org_TBq,G);

groupSummary.InventoryContribution_pct = ...
    100 .* groupSummary.Org_TBq ...
    ./ (sum(M.C14_org_GBq)/1000);

fprintf('\nGrouped emission spatial summary:\n\n');

disp(groupSummary);

%% Check existing EF patch coordinates

idx = ismember(M.EmissionMethod,[
    "historical_EF"
    "country_EF"
    "global_EF"
    ]);

EF = M(idx,:);

EFCoordinateAudit = EF(:,{
    'Country'
    'Reactor'
    'ReactorID'
    'Year'
    'Latitude'
    'Longitude'
    'EmissionMethod'
    });

EFCoordinateAudit.GridID = assignGrid( ...
    EF.Latitude,EF.Longitude);

[found,loc] = ismember(EF.ReactorID, ...
    reactorCoordinates.ReactorID);

assert(all(found), ...
    'EF reactor missing from coordinate lookup.');

EFCoordinateAudit.ReferenceGridID = ...
    reactorCoordinates.GridID(loc);

EFCoordinateAudit.Consistent = ...
    EFCoordinateAudit.GridID ...
    == EFCoordinateAudit.ReferenceGridID;

EFCoordinateReview = EFCoordinateAudit( ...
    ~EFCoordinateAudit.Consistent,:);

fprintf('\nEF records requiring spatial review:\n\n');

disp(EFCoordinateReview);

%% Verify grouped activity accounting

assert(sum(groupAudit.N_records) == sum(M.IsGrouped), ...
    'Grouped record count inconsistent.');

assert(abs(sum(groupAudit.Org_GBq) ...
    - sum(M.C14_org_GBq(M.IsGrouped))) < 1e-6, ...
    'Grouped emission activity inconsistent.');

%% Display final summary

fprintf('\nSpatial consistency audit (1 x 1 degree):\n\n');

fprintf('Physical reactors represented : %d\n', ...
    height(reactorCoordinates));

fprintf('Reactors requiring review     : %d\n', ...
    height(reactorReview));

fprintf('Grouped reporting entities    : %d\n', ...
    height(groupAudit));

fprintf('Groups within one grid cell   : %d\n', ...
    sum(groupAudit.SpatialStatus == "same_grid_cell"));

fprintf('Groups spanning grid cells    : %d\n', ...
    sum(groupAudit.SpatialStatus == "multiple_grid_cells"));

fprintf('Groups requiring review       : %d\n', ...
    height(groupReview));

fprintf('EF records requiring review   : %d\n', ...
    height(EFCoordinateReview));

fprintf('Activity requiring review     : %.4f TBq\n', ...
    sum(groupReview.Org_TBq));

%% Save results

save(fullfile(processedDir, ...
    'spatial_allocation_audit.mat'), ...
    'reactorCoordinates', ...
    'reactorReview', ...
    'groupAudit', ...
    'groupReview', ...
    'groupSummary', ...
    'EFCoordinateAudit', ...
    'EFCoordinateReview', ...
    'latEdges', ...
    'lonEdges', ...
    'latCenters', ...
    'lonCenters');

fprintf('\nSpatial consistency audit completed and saved.\n');

%% Local function: Assign coordinates to 1 x 1 grid

function GridID = assignGrid(lat,lon)

    GridID = nan(size(lat));

    valid = isfinite(lat) ...
        & isfinite(lon) ...
        & abs(lat) <= 90 ...
        & abs(lon) <= 180 ...
        & ~(lat == 0 & lon == 0);

    % Normalize longitude to [-180,180).

    lon = mod(lon + 180,360) - 180;

    % Identify grid indices.

    ilat = floor(lat(valid) + 90) + 1;
    ilon = floor(lon(valid) + 180) + 1;

    % Include the North Pole in the final latitude cell.

    ilat = min(ilat,180);

    GridID(valid) = sub2ind([180 360],ilat,ilon);

end

