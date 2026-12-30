%% Description
% Project nuclear organic 14C emissions for 2024-2025
% using effective historical emission factors calculated
% from the completed 2010-2023 inventory.
%
% Projection hierarchy:
%   1. Effective individual historical EF
%   2. Effective grouped historical EF
%   3. Effective sister-reactor EF
%
% Sister-reactor assignments:
%   Shin-Hanul-2 : Shin-Hanul-1
%   Barakah-4    : Barakah 1-3
%   Vogtle-4     : Vogtle-3
%
% Input:
%   data/processed/effective_historical_EF.mat
%   data/processed/electricity_production_patched.mat
%   data/processed/gaseous_emissions_merged_patched.mat
%
% Output:
%   data/processed/gaseous_emissions_forward.mat
%
% Units:
%   Electricity : GWh
%   Emissions   : GBq
%   EF          : GBq/GWh and GBq/GWyr
%
% Assumptions and limitations:
%   Effective historical EFs remain constant in 2024-2025.
%   Emission variability is driven by electricity production.
%   Group members inherit their common effective group EF.
%   Sister-reactor donors must have the same reactor type.
%   Residual emissions from non-generating reactors are
%   not projected.
%   No additional uncertainty is quantified.
%   No spatial grid or daily temporal allocation is imposed.
%
% Dependencies:
%   audit_effective_historical_EF.m
%   patch_pevek_coordinates.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

load(fullfile(processedDir, ...
    'effective_historical_EF.mat'), ...
    'effectiveEF','reactorLookup','forwardAudit');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity');

load(fullfile(processedDir, ...
    'gaseous_emissions_merged_patched.mat'), ...
    'mergedEmissions','coordinatePatchLog');

%% Define parameters

forwardYears = [2024 2025];

reactorTypes = ["PWR";"VVER";"BWR"];

GWh_per_GWyr = 8760;

F = forwardAudit;

%% Define sister-reactor assignments

recipientIDs = [
    "Korea South::Shin-Hanul-2"
    "UAE::Barakah-4"
    "USA::Vogtle-4"
    ];

donorIDs = {
    "Korea South::Shin-Hanul-1"
    ["UAE::Barakah-1"; ...
     "UAE::Barakah-2"; ...
     "UAE::Barakah-3"]
    "USA::Vogtle-3"
    };

sisterMap = table(recipientIDs,donorIDs, ...
    'VariableNames',{'RecipientID','DonorIDs'});

%% Verify expected fallback requirements

assert(isequal( ...
    sort(unique(F.ReactorID(~F.HasEffectiveEF))), ...
    sort(recipientIDs)), ...
    'Unexpected reactors requiring fallback EF.');

%% Initialize donor metadata

F.EF_DonorID = F.UnitID;

nSisters = height(sisterMap);

sisterMap.DonorUnitIDs = cell(nSisters,1);

sisterMap.N_donor_units = zeros(nSisters,1);

sisterMap.Donor_org_GBq = zeros(nSisters,1);

sisterMap.Donor_electricity_GWh = zeros(nSisters,1);

sisterMap.EF_GBq_per_GWh = nan(nSisters,1);

sisterMap.EF_GBq_per_GWyr = nan(nSisters,1);

%% Apply sister-reactor EFs

for i = 1:nSisters

    recipient = sisterMap.RecipientID(i);

    donors = sisterMap.DonorIDs{i};

    idx = F.ReactorID == recipient;

    assert(any(idx), ...
        'Sister-reactor recipient not found.');

    assert(all(~F.HasEffectiveEF(idx)), ...
        'Recipient already has an effective historical EF.');

    %% Identify donor reactors

    [found,loc] = ismember(donors, ...
        reactorLookup.ReactorID);

    assert(all(found), ...
        'Sister-reactor donor not found.');

    D = reactorLookup(loc,:);

    %% Verify country and reactor type

    assert(all(D.Country == F.Country(find(idx,1))), ...
        'Sister-reactor country mismatch.');

    assert(all(D.ReactorType == ...
        F.ReactorType(find(idx,1))), ...
        'Sister-reactor type mismatch.');

    %% Identify independent donor calibration units

    % Count each calibration unit only once.

    units = unique(D.UnitIndex);

    U = effectiveEF( ...
        ismember(effectiveEF.UnitIndex,units),:);

    assert(height(U) == numel(units), ...
        'Missing donor calibration unit.');

    assert(all(isfinite(U.EF_GBq_per_GWh) ...
        & U.EF_GBq_per_GWh >= 0), ...
        'Invalid sister-reactor EF.');

    assert(all(U.Electricity_GWh > 0), ...
        'Sister-reactor donor has no historical generation.');

    %% Calculate pooled effective sister-reactor EF

    totalOrg_GBq = sum(U.Calibration_org_GBq);

    totalElectricity_GWh = sum(U.Electricity_GWh);

    EF = totalOrg_GBq / totalElectricity_GWh;

    %% Apply sister-reactor EF

    F.EF_GBq_per_GWh(idx) = EF;

    F.EF_GBq_per_GWyr(idx) = EF * GWh_per_GWyr;

    F.EF_source(idx) = "effective_sister_EF";

    F.EF_DonorID(idx) = strjoin(U.UnitID," || ");

    %% Preserve donor metadata

    sisterMap.DonorUnitIDs{i} = U.UnitID;

    sisterMap.N_donor_units(i) = height(U);

    sisterMap.Donor_org_GBq(i) = totalOrg_GBq;

    sisterMap.Donor_electricity_GWh(i) = ...
        totalElectricity_GWh;

    sisterMap.EF_GBq_per_GWh(i) = EF;

    sisterMap.EF_GBq_per_GWyr(i) = ...
        EF * GWh_per_GWyr;

end

%% Verify EF completeness

assert(all(isfinite(F.EF_GBq_per_GWh) ...
    & F.EF_GBq_per_GWh >= 0), ...
    'Unresolved or invalid forward EF.');

assert(~any(F.EF_source == "requires_fallback_EF"), ...
    'Unresolved fallback EF.');

%% Calculate forward emissions

F.C14_org_GBq = F.EF_GBq_per_GWh ...
    .* F.Electricity_supplied_GWh;

%% Verify against original electricity dataset

E = electricity;

E.SourceRow = (1:height(E))';

E.ReactorID = E.Country + "::" + E.Site;

E = E(ismember(E.Year,forwardYears) ...
    & ismember(E.ReactorType,reactorTypes),:);

assert(all(isfinite(E.Electricity_supplied_GWh) ...
    & E.Electricity_supplied_GWh >= 0), ...
    'Invalid forward electricity production.');

E = E(E.Electricity_supplied_GWh > 0,:);

electricityKeys = E.ReactorID + "::" ...
    + string(E.Year);

forwardKeys = F.ReactorID + "::" ...
    + string(F.Year);

assert(numel(unique(electricityKeys)) == height(E), ...
    'Duplicate electricity reactor-years.');

assert(numel(unique(forwardKeys)) == height(F), ...
    'Duplicate projected reactor-years.');

assert(isequal(sort(electricityKeys),sort(forwardKeys)), ...
    'Incomplete forward projection coverage.');

[found,loc] = ismember(forwardKeys,electricityKeys);

assert(all(found), ...
    'Missing forward electricity record.');

assert(all(abs(F.Electricity_supplied_GWh ...
    - E.Electricity_supplied_GWh(loc)) < 1e-8), ...
    'Forward electricity mismatch.');

assert(all(F.ReactorType == E.ReactorType(loc)), ...
    'Forward reactor type mismatch.');

%% Construct forward emission table

% Match the column structure of mergedEmissions to
% facilitate subsequent merging.

P = F(:,{
    'Country'
    'Site'
    'ReactorType'
    'ReactorID'
    'Year'
    'Electricity_supplied_GWh'
    });

P.Properties.VariableNames = {
    'Country'
    'Reactor'
    'ReactorType'
    'ReactorID'
    'Year'
    'Electricity_GWh'
    };

n = height(P);

%% Reactor metadata

P.ReportingID = strings(n,1);

P.ReactorIDs = arrayfun( ...
    @(i) P.ReactorID(i),(1:n)', ...
    'UniformOutput',false);

P.N_reactors = ones(n,1);

P.IsGrouped = false(n,1);

%% Geographical coordinates

P.Latitude = E.Latitude(loc);

P.Longitude = E.Longitude(loc);

%% Reapply saved Pevek coordinate correction

correctedIDs = unique(coordinatePatchLog.ReactorID);

for i = 1:numel(correctedIDs)

    D = coordinatePatchLog( ...
        coordinatePatchLog.ReactorID == ...
        correctedIDs(i),:);

    idx = P.ReactorID == correctedIDs(i);

    lat = unique(D.NewLatitude);

    lon = unique(D.NewLongitude);

    assert(isscalar(lat) && isscalar(lon), ...
        'Inconsistent coordinate correction.');

    P.Latitude(idx) = lat;

    P.Longitude(idx) = lon;

end

%% Temporal metadata

P.Month = nan(n,1);

P.Week = nan(n,1);

P.Resolution = repmat("annual",n,1);

%% Emission quantities

P.C14_org_GBq = F.C14_org_GBq;

P.C14_inorg_GBq = nan(n,1);

P.C14_tot_GBq = nan(n,1);

P.C14_org_est_SD_GBq = nan(n,1);

%% Emission provenance

P.EmissionMethod = F.EF_source;

P.EmissionProvenance = ...
    repmat("forward_projection",n,1);

P.OrganicDirectlyReported = false(n,1);

%% ER metadata

P.ER_method = repmat("not_applied",n,1);

P.ER_DonorID = strings(n,1);

P.ER_used = nan(n,1);

P.ER_std_used = nan(n,1);

P.ER_N_valid = nan(n,1);

%% EF metadata

P.EF_method = F.EF_source;

P.EF_statistic = ...
    repmat("electricity_weighted_mean",n,1);

P.EF_scenario = ...
    repmat("effective_2010_2023",n,1);

P.EF_DonorID = F.EF_DonorID;

P.EF_used_GBq_per_GWh = F.EF_GBq_per_GWh;

P.EF_used_GBq_per_GWyr = F.EF_GBq_per_GWyr;

%% Source metadata

P.SourceFile = repmat( ...
    "electricity_production_patched.mat",n,1);

P.SourceTable = repmat("electricity",n,1);

P.SourceRow = E.SourceRow(loc);

P.Comments = repmat( ...
    "Projected using effective historical EF",n,1);

%% Match historical inventory column order

forwardEmissions = P(:, ...
    mergedEmissions.Properties.VariableNames);

forwardEmissions = sortrows(forwardEmissions,{
    'Country'
    'ReactorType'
    'Reactor'
    'Year'
    });

%% Verify projected emissions

assert(all(isfinite(forwardEmissions.C14_org_GBq) ...
    & forwardEmissions.C14_org_GBq >= 0), ...
    'Invalid projected emissions.');

assert(height(forwardEmissions) == height(E), ...
    'Forward record count inconsistent.');

assert(abs(sum(forwardEmissions.C14_org_GBq) ...
    - sum(F.C14_org_GBq)) < 1e-6, ...
    'Projected emission accounting inconsistent.');

%% Check coordinate completeness

invalidCoordinates = ...
    ~isfinite(forwardEmissions.Latitude) ...
    | ~isfinite(forwardEmissions.Longitude) ...
    | abs(forwardEmissions.Latitude) > 90 ...
    | abs(forwardEmissions.Longitude) > 180 ...
    | (forwardEmissions.Latitude == 0 ...
    & forwardEmissions.Longitude == 0);

forwardCoordinateReview = ...
    forwardEmissions(invalidCoordinates,:);

%% Summarize sister-reactor assignments

fprintf('\nSister-reactor EF assignments:\n\n');

disp(sisterMap(:,{
    'RecipientID'
    'N_donor_units'
    'EF_GBq_per_GWyr'
    }));

fprintf('\nSister-reactor projected emissions:\n\n');

disp(F(F.EF_source == "effective_sister_EF",{
    'Country'
    'Site'
    'Year'
    'Electricity_supplied_GWh'
    'EF_GBq_per_GWyr'
    'C14_org_GBq'
    }));

%% Summarize emissions by year and method

[G,forwardMethodSummary] = findgroups( ...
    forwardEmissions(:,{
    'Year'
    'EmissionMethod'
    }));

forwardMethodSummary.N_reactors = splitapply( ...
    @numel,forwardEmissions.ReactorID,G);

forwardMethodSummary.Electricity_TWh = splitapply( ...
    @sum,forwardEmissions.Electricity_GWh,G)/1000;

forwardMethodSummary.Org_TBq = splitapply( ...
    @sum,forwardEmissions.C14_org_GBq,G)/1000;

fprintf('\nForward emissions by method:\n\n');

disp(forwardMethodSummary);

%% Summarize emissions by year and reactor type

[G,forwardTypeSummary] = findgroups( ...
    forwardEmissions(:,{
    'Year'
    'ReactorType'
    }));

forwardTypeSummary.N_reactors = splitapply( ...
    @numel,forwardEmissions.ReactorID,G);

forwardTypeSummary.Electricity_TWh = splitapply( ...
    @sum,forwardEmissions.Electricity_GWh,G)/1000;

forwardTypeSummary.Org_TBq = splitapply( ...
    @sum,forwardEmissions.C14_org_GBq,G)/1000;

fprintf('\nForward emissions by reactor type:\n\n');

disp(forwardTypeSummary);

%% Summarize annual emissions

[G,forwardYearSummary] = findgroups( ...
    forwardEmissions(:,{'Year'}));

forwardYearSummary.N_reactors = splitapply( ...
    @numel,forwardEmissions.ReactorID,G);

forwardYearSummary.Electricity_TWh = splitapply( ...
    @sum,forwardEmissions.Electricity_GWh,G)/1000;

forwardYearSummary.Org_TBq = splitapply( ...
    @sum,forwardEmissions.C14_org_GBq,G)/1000;

fprintf('\nAnnual projected emissions:\n\n');

disp(forwardYearSummary);

%% Compare with 2023 historical emissions

historical2023_TBq = sum( ...
    mergedEmissions.C14_org_GBq( ...
    mergedEmissions.Year == 2023))/1000;

fprintf('\nComparison with 2023:\n\n');

fprintf('2023 historical : %.4f TBq\n', ...
    historical2023_TBq);

for i = 1:height(forwardYearSummary)

    fprintf('%d projected  : %.4f TBq\n', ...
        forwardYearSummary.Year(i), ...
        forwardYearSummary.Org_TBq(i));

end

%% Save forward projection

forwardProjectionAudit = F;

save(fullfile(processedDir, ...
    'gaseous_emissions_forward.mat'), ...
    'forwardEmissions', ...
    'forwardProjectionAudit', ...
    'sisterMap', ...
    'forwardMethodSummary', ...
    'forwardTypeSummary', ...
    'forwardYearSummary', ...
    'forwardCoordinateReview', ...
    'forwardYears');

%% Display final summary

fprintf('\nForward projection completed.\n\n');

fprintf('Projected reactor-years      : %d\n', ...
    height(forwardEmissions));

fprintf('Effective individual EF      : %d\n', ...
    sum(F.EF_source == "effective_individual_EF"));

fprintf('Effective group EF           : %d\n', ...
    sum(F.EF_source == "effective_group_EF"));

fprintf('Effective sister EF          : %d\n', ...
    sum(F.EF_source == "effective_sister_EF"));

fprintf('Unresolved EF                : %d\n', ...
    sum(~isfinite(F.EF_GBq_per_GWh)));

fprintf('Coordinates requiring review : %d\n', ...
    height(forwardCoordinateReview));

fprintf('Total projected emissions    : %.4f TBq\n', ...
    sum(forwardEmissions.C14_org_GBq)/1000);