%% Description
% Correct the geographical coordinates of the two Akademik
% Lomonosov floating nuclear reactors to their operational
% docked location at Pevek, Russia.
%
% Input:
%   data/processed/gaseous_emissions_merged.mat
%
% Output:
%   data/processed/gaseous_emissions_merged_patched.mat
%
% Assumptions and limitations:
%   Approximate docked location: 69.7 N, 170.3 E.
%   Coordinates are in decimal degrees.
%   No spatial grid is imposed.
%   Emissions and temporal resolutions remain unchanged.
%
% Dependencies:
%   merge_historical_inventory.m

clc
clear
close all

%% Load merged inventory

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

S = load(fullfile(processedDir, ...
    'gaseous_emissions_merged.mat'));

M = S.mergedEmissions;

%% Define Pevek coordinate correction

floatingReactors = [
    "Russia::Akademik Lomonosov-1"
    "Russia::Akademik Lomonosov-2"
    ];

lat_Pevek = 69.7;
lon_Pevek = 170.3;

%% Identify affected emission records

idx = ismember(M.ReactorID,floatingReactors);

assert(all(ismember(floatingReactors,M.ReactorID)), ...
    'Akademik Lomonosov reactors not found.');

%% Preserve original coordinates

coordinatePatchLog = M(idx,{
    'Country'
    'Reactor'
    'ReactorID'
    'Year'
    'Latitude'
    'Longitude'
    });

coordinatePatchLog.NewLatitude = ...
    repmat(lat_Pevek,sum(idx),1);

coordinatePatchLog.NewLongitude = ...
    repmat(lon_Pevek,sum(idx),1);

coordinatePatchLog.Reason = ...
    repmat("Docked location at Pevek, Russia",sum(idx),1);

%% Apply coordinate correction

M.Latitude(idx) = lat_Pevek;

M.Longitude(idx) = lon_Pevek;

%% Verify no other records or variables were modified

expected = S.mergedEmissions;

expected.Latitude(idx) = lat_Pevek;
expected.Longitude(idx) = lon_Pevek;

assert(isequaln(M,expected), ...
    'Unexpected inventory modification.');

%% Save patched inventory

S.mergedEmissions = M;

S.coordinatePatchLog = coordinatePatchLog;

save(fullfile(processedDir, ...
    'gaseous_emissions_merged_patched.mat'), ...
    '-struct','S');

%% Display results

fprintf('\nAkademik Lomonosov coordinate correction:\n\n');

disp(coordinatePatchLog);

fprintf('Records patched      : %d\n',sum(idx));

fprintf('Inventory records    : %d\n',height(M));

fprintf('Cumulative emissions : %.4f TBq\n', ...
    sum(M.C14_org_GBq)/1000);

fprintf('\nPatched inventory saved successfully.\n');