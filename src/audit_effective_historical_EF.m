%% Description
% Recalculate effective historical emission factors from the
% completed 2010-2023 nuclear 14CH4 emission inventory.
%
% All seven emission estimation methods are included.
% Reactors sharing grouped emission records are pooled into
% common EF calibration units to avoid double counting.
%
% Effective EF = cumulative historical organic emissions /
%                cumulative historical electricity production.
%
% Positive emissions without associated electricity production
% are retained in the inventory but excluded from EF calibration.
%
% Compare effective EFs against the original historical EFs
% and audit electricity coverage for 2024-2025.
%
% Input:
%   data/processed/gaseous_emissions_merged_patched.mat
%   data/processed/electricity_production_patched.mat
%   data/processed/reactor_EF.mat
%
% Output:
%   data/processed/effective_historical_EF.mat
%
% Units:
%   Emissions   : GBq
%   Electricity : GWh
%   EF          : GBq/GWh and GBq/GWyr
%
% Assumptions and limitations:
%   Effective EFs are temporally constant.
%   Previously reconstructed emissions are valid components
%   of the best-estimate historical inventory.
%   Effective EFs are not independent empirical estimates.
%   No 2024-2025 emissions are generated in this script.
%
% Dependencies:
%   patch_pevek_coordinates.m
%   audit_reactor_EF.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

load(fullfile(processedDir, ...
    'gaseous_emissions_merged_patched.mat'), ...
    'mergedEmissions');

load(fullfile(processedDir, ...
    'electricity_production_patched.mat'), ...
    'electricity');

load(fullfile(processedDir, ...
    'reactor_EF.mat'), ...
    'annualEF');

%% Define calibration and projection periods

startYear = 2010;
endYear = 2023;

forwardYears = [2024 2025];

reactorTypes = ["PWR";"VVER";"BWR"];

GWh_per_GWyr = 8760;

%% Select historical emissions

idx = mergedEmissions.Year >= startYear ...
    & mergedEmissions.Year <= endYear ...
    & ismember(mergedEmissions.ReactorType,reactorTypes);

M = mergedEmissions(idx,:);

M.MergedRow = find(idx);

assert(all(isfinite(M.C14_org_GBq) ...
    & M.C14_org_GBq >= 0), ...
    'Invalid historical organic emissions.');

%% Prepare electricity dataset

Eall = electricity( ...
    ismember(electricity.ReactorType,reactorTypes),:);

Eall.ReactorID = Eall.Country + "::" + Eall.Site;

E = Eall(Eall.Year >= startYear ...
    & Eall.Year <= endYear,:);

E.YearKey = E.ReactorID + "::" + string(E.Year);

assert(numel(unique(E.YearKey)) == height(E), ...
    'Duplicate historical electricity records.');

assert(all(isfinite(E.Electricity_supplied_GWh) ...
    & E.Electricity_supplied_GWh >= 0), ...
    'Invalid historical electricity production.');

%% Identify physical reactors

members = cellfun(@(x) string(x(:)), ...
    M.ReactorIDs,'UniformOutput',false);

reactorIDs = unique(vertcat(members{:}));

nReactors = numel(reactorIDs);

%% Define independent EF calibration units

% Initially, each reactor represents an independent unit.
%
% Reactors sharing any grouped historical emission record
% are subsequently assigned to a common calibration unit.

unit = (1:nReactors)';

for i = 1:height(M)

    ids = members{i};

    [found,loc] = ismember(ids,reactorIDs);

    assert(all(found) && ~isempty(loc), ...
        'Missing physical reactor identifier.');

    if numel(loc) > 1

        oldUnits = unique(unit(loc));

        unit(ismember(unit,oldUnits)) = min(oldUnits);

    end

end

% Renumber calibration units consecutively.

[~,~,unit] = unique(unit);

nUnits = max(unit);

%% Construct reactor-to-calibration-unit lookup

reactorLookup = table(reactorIDs,unit, ...
    'VariableNames',{'ReactorID','UnitIndex'});

reactorLookup.Country = strings(nReactors,1);

reactorLookup.Site = strings(nReactors,1);

reactorLookup.ReactorType = strings(nReactors,1);

for i = 1:nReactors

    D = Eall(Eall.ReactorID == reactorIDs(i),:);

    assert(~isempty(D), ...
        'Physical reactor absent from electricity dataset.');

    assert(numel(unique(D.ReactorType)) == 1, ...
        'Inconsistent reactor type.');

    reactorLookup.Country(i) = D.Country(1);

    reactorLookup.Site(i) = D.Site(1);

    reactorLookup.ReactorType(i) = D.ReactorType(1);

end

%% Assign historical electricity to calibration units

[found,loc] = ismember(E.ReactorID,reactorIDs);

E.UnitIndex = zeros(height(E),1);

E.UnitIndex(found) = unit(loc(found));

positivePower = E.Electricity_supplied_GWh > 0;

assert(all(found(positivePower)), ...
    'Positive electricity without historical reactor mapping.');

%% Assign emission records to calibration units

M.UnitIndex = zeros(height(M),1);

M.AssociatedElectricity_GWh = zeros(height(M),1);

M.N_missing_power_records = zeros(height(M),1);

M.IncludeInEF = false(height(M),1);

covered = false(height(E),1);

for i = 1:height(M)

    ids = members{i};

    [found,loc] = ismember(ids,reactorIDs);

    units = unique(unit(loc));

    assert(numel(units) == 1, ...
        'Emission record spans multiple calibration units.');

    M.UnitIndex(i) = units;

    %% Identify associated reactor-year electricity

    keys = ids + "::" + string(M.Year(i));

    [found,loc] = ismember(keys,E.YearKey);

    M.N_missing_power_records(i) = sum(~found);

    % Electricity is used here only to establish whether the
    % reporting entity had positive generation in this year.
    % It is not summed across emission records.

    power = sum(E.Electricity_supplied_GWh(loc(found)));

    M.AssociatedElectricity_GWh(i) = power;

    M.IncludeInEF(i) = power > 0;

    covered(loc(found)) = true;

end

%% Verify historical electricity coverage

assert(all(covered(positivePower)), ...
    'Positive reactor-year electricity without emissions.');

%% Identify emissions without positive electricity

excludedRecords = M(~M.IncludeInEF,:);

positiveExcludedRecords = excludedRecords( ...
    excludedRecords.C14_org_GBq > 0,:);

fprintf('\nPositive emissions excluded from EF calibration:\n\n');

disp(positiveExcludedRecords(:,{
    'Country'
    'Reactor'
    'ReactorType'
    'Year'
    'Resolution'
    'C14_org_GBq'
    'EmissionMethod'
    'N_missing_power_records'
    }));

fprintf('Excluded organic emissions: %.6f TBq\n', ...
    sum(excludedRecords.C14_org_GBq)/1000);

%% Initialize effective historical EF table

effectiveEF = table((1:nUnits)', ...
    'VariableNames',{'UnitIndex'});

effectiveEF.UnitID = strings(nUnits,1);

effectiveEF.Country = strings(nUnits,1);

effectiveEF.ReactorType = strings(nUnits,1);

effectiveEF.ReactorNames = strings(nUnits,1);

effectiveEF.ReactorIDs = cell(nUnits,1);

effectiveEF.N_reactors = zeros(nUnits,1);

effectiveEF.N_generating_reactors = zeros(nUnits,1);

effectiveEF.N_reactor_years = zeros(nUnits,1);

effectiveEF.N_emission_records = zeros(nUnits,1);

effectiveEF.Total_org_GBq = zeros(nUnits,1);

effectiveEF.Calibration_org_GBq = zeros(nUnits,1);

effectiveEF.Excluded_org_GBq = zeros(nUnits,1);

effectiveEF.Electricity_GWh = zeros(nUnits,1);

effectiveEF.EF_GBq_per_GWh = nan(nUnits,1);

effectiveEF.EF_GBq_per_GWyr = nan(nUnits,1);

effectiveEF.EF_source = strings(nUnits,1);

%% Calculate effective historical EFs

for i = 1:nUnits

    R = reactorLookup(reactorLookup.UnitIndex == i,:);

    D = M(M.UnitIndex == i,:);

    P = E(E.UnitIndex == i ...
        & E.Electricity_supplied_GWh > 0,:);

    %% Verify calibration unit consistency

    assert(numel(unique(R.Country)) == 1, ...
        'Calibration unit spans multiple countries.');

    assert(numel(unique(R.ReactorType)) == 1, ...
        'Calibration unit spans multiple reactor types.');

    %% Store unit metadata

    effectiveEF.Country(i) = R.Country(1);

    effectiveEF.ReactorType(i) = R.ReactorType(1);

    effectiveEF.ReactorNames(i) = strjoin(R.Site," | ");

    effectiveEF.ReactorIDs{i} = R.ReactorID;

    effectiveEF.N_reactors(i) = height(R);

    effectiveEF.UnitID(i) = strjoin(R.ReactorID," | ");

    effectiveEF.N_generating_reactors(i) = ...
        numel(unique(P.ReactorID));

    effectiveEF.N_reactor_years(i) = height(P);

    effectiveEF.N_emission_records(i) = height(D);

    %% Calculate cumulative emissions

    effectiveEF.Total_org_GBq(i) = ...
        sum(D.C14_org_GBq);

    effectiveEF.Calibration_org_GBq(i) = ...
        sum(D.C14_org_GBq(D.IncludeInEF));

    effectiveEF.Excluded_org_GBq(i) = ...
        sum(D.C14_org_GBq(~D.IncludeInEF));

    %% Calculate cumulative electricity

    effectiveEF.Electricity_GWh(i) = ...
        sum(P.Electricity_supplied_GWh);

    %% Calculate electricity-weighted effective EF

    if effectiveEF.Electricity_GWh(i) > 0

        effectiveEF.EF_GBq_per_GWh(i) = ...
            effectiveEF.Calibration_org_GBq(i) ...
            / effectiveEF.Electricity_GWh(i);

        effectiveEF.EF_GBq_per_GWyr(i) = ...
            effectiveEF.EF_GBq_per_GWh(i) ...
            * GWh_per_GWyr;

        if height(R) == 1

            effectiveEF.EF_source(i) = ...
                "effective_individual_EF";

        else

            effectiveEF.EF_source(i) = ...
                "effective_group_EF";

        end

    else

        effectiveEF.EF_source(i) = ...
            "no_historical_generation";

    end

end

%% Verify cumulative emission accounting

assert(abs(sum(effectiveEF.Total_org_GBq) ...
    - sum(M.C14_org_GBq)) < 1e-6, ...
    'Historical emission accounting inconsistent.');

assert(abs(sum(effectiveEF.Calibration_org_GBq) ...
    + sum(effectiveEF.Excluded_org_GBq) ...
    - sum(M.C14_org_GBq)) < 1e-6, ...
    'EF calibration activity accounting inconsistent.');

%% Verify cumulative electricity accounting

assert(abs(sum(effectiveEF.Electricity_GWh) ...
    - sum(E.Electricity_supplied_GWh)) < 1e-5, ...
    'Historical electricity accounting inconsistent.');

%% Verify reconstructed cumulative emissions

valid = isfinite(effectiveEF.EF_GBq_per_GWh);

reconstructed_GBq = ...
    effectiveEF.EF_GBq_per_GWh(valid) ...
    .* effectiveEF.Electricity_GWh(valid);

assert(all(abs(reconstructed_GBq ...
    - effectiveEF.Calibration_org_GBq(valid)) < 1e-6), ...
    'Effective EF reconstruction inconsistent.');

%% Compare against original historical EF estimates

% Original annualEF contains only reported and
% ER-reconstructed emission-electricity pairs.
%
% Pool these original donors into the same calibration
% units for a consistent comparison.

D = annualEF( ...
    annualEF.Year >= startYear ...
    & annualEF.Year <= endYear ...
    & ismember(annualEF.ReactorType,reactorTypes),:);

D.UnitIndex = zeros(height(D),1);

for i = 1:height(D)

    ids = string(D.ReactorIDs{i});

    [found,loc] = ismember(ids,reactorIDs);

    assert(all(found) && ~isempty(loc), ...
        'Original EF donor missing from merged inventory.');

    units = unique(unit(loc));

    assert(numel(units) == 1, ...
        'Original EF donor spans calibration units.');

    D.UnitIndex(i) = units;

end

effectiveEF.N_original_donor_years = zeros(nUnits,1);

effectiveEF.Original_org_GBq = zeros(nUnits,1);

effectiveEF.Original_electricity_GWh = zeros(nUnits,1);

effectiveEF.Original_EF_GBq_per_GWyr = nan(nUnits,1);

for i = 1:nUnits

    A = D(D.UnitIndex == i,:);

    effectiveEF.N_original_donor_years(i) = height(A);

    effectiveEF.Original_org_GBq(i) = ...
        sum(A.Annual_org_GBq);

    effectiveEF.Original_electricity_GWh(i) = ...
        sum(A.Electricity_GWh);

    if effectiveEF.Original_electricity_GWh(i) > 0

        effectiveEF.Original_EF_GBq_per_GWyr(i) = ...
            effectiveEF.Original_org_GBq(i) ...
            / effectiveEF.Original_electricity_GWh(i) ...
            * GWh_per_GWyr;

    end

end

%% Calculate changes in effective EF

effectiveEF.EF_difference_GBq_per_GWyr = ...
    effectiveEF.EF_GBq_per_GWyr ...
    - effectiveEF.Original_EF_GBq_per_GWyr;

effectiveEF.EF_difference_pct = nan(nUnits,1);

valid = effectiveEF.Original_EF_GBq_per_GWyr > 0 ...
    & isfinite(effectiveEF.EF_GBq_per_GWyr);

effectiveEF.EF_difference_pct(valid) = ...
    100 .* effectiveEF.EF_difference_GBq_per_GWyr(valid) ...
    ./ effectiveEF.Original_EF_GBq_per_GWyr(valid);

%% Identify substantial EF changes

% Diagnostic threshold only; no EF values are modified.

EFchangeReview = effectiveEF( ...
    abs(effectiveEF.EF_difference_pct) > 20,:);

EFchangeReview = sortrows(EFchangeReview, ...
    'EF_difference_pct','descend');

fprintf('\nEffective EF changes exceeding 20 percent:\n\n');

disp(EFchangeReview(:,{
    'Country'
    'ReactorNames'
    'ReactorType'
    'N_reactors'
    'Original_EF_GBq_per_GWyr'
    'EF_GBq_per_GWyr'
    'EF_difference_pct'
    }));

%% Attach effective EF to individual reactor lookup

reactorLookup.UnitID = ...
    effectiveEF.UnitID(unit);

reactorLookup.N_unit_reactors = ...
    effectiveEF.N_reactors(unit);

reactorLookup.EF_GBq_per_GWh = ...
    effectiveEF.EF_GBq_per_GWh(unit);

reactorLookup.EF_GBq_per_GWyr = ...
    effectiveEF.EF_GBq_per_GWyr(unit);

reactorLookup.EF_source = ...
    effectiveEF.EF_source(unit);

%% Audit positive electricity production in 2024-2025

F = Eall(ismember(Eall.Year,forwardYears) ...
    & Eall.Electricity_supplied_GWh > 0,:);

forwardAudit = F(:,{
    'Country'
    'Site'
    'ReactorType'
    'ReactorID'
    'Year'
    'Electricity_supplied_GWh'
    });

forwardAudit.UnitID = strings(height(F),1);

forwardAudit.EF_GBq_per_GWh = nan(height(F),1);

forwardAudit.EF_GBq_per_GWyr = nan(height(F),1);

forwardAudit.EF_source = ...
    repmat("requires_fallback_EF",height(F),1);

%% Match historical effective EFs

[found,loc] = ismember(F.ReactorID, ...
    reactorLookup.ReactorID);

forwardAudit.UnitID(found) = ...
    reactorLookup.UnitID(loc(found));

forwardAudit.EF_GBq_per_GWh(found) = ...
    reactorLookup.EF_GBq_per_GWh(loc(found));

forwardAudit.EF_GBq_per_GWyr(found) = ...
    reactorLookup.EF_GBq_per_GWyr(loc(found));

valid = found ...
    & isfinite(forwardAudit.EF_GBq_per_GWh);

forwardAudit.EF_source(valid) = ...
    reactorLookup.EF_source(loc(valid));

forwardAudit.HasEffectiveEF = valid;

%% Identify reactors requiring fallback EF

remainingForward = forwardAudit(~valid,:);

fprintf('\n2024-2025 reactors requiring fallback EF:\n\n');

disp(remainingForward);

%% Summarize forward EF coverage

[G,forwardSummary] = findgroups( ...
    forwardAudit(:,{'Year','EF_source'}));

forwardSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)), ...
    forwardAudit.ReactorID,G);

forwardSummary.N_reactor_years = splitapply( ...
    @numel,forwardAudit.ReactorID,G);

forwardSummary.Electricity_TWh = splitapply( ...
    @sum,forwardAudit.Electricity_supplied_GWh,G) ...
    ./ 1000;

forwardSummary.Electricity_pct = ...
    zeros(height(forwardSummary),1);

for i = 1:height(forwardSummary)

    idx = forwardAudit.Year == forwardSummary.Year(i);

    totalPower_TWh = ...
        sum(forwardAudit.Electricity_supplied_GWh(idx)) ...
        / 1000;

    forwardSummary.Electricity_pct(i) = ...
        100 .* forwardSummary.Electricity_TWh(i) ...
        ./ totalPower_TWh;

end

fprintf('\nForward EF coverage by year:\n\n');

disp(forwardSummary);

%% Summarize coverage by reactor type

[G,forwardTypeSummary] = findgroups( ...
    forwardAudit(:,{'ReactorType','EF_source'}));

forwardTypeSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)), ...
    forwardAudit.ReactorID,G);

forwardTypeSummary.N_reactor_years = splitapply( ...
    @numel,forwardAudit.ReactorID,G);

forwardTypeSummary.Electricity_TWh = splitapply( ...
    @sum,forwardAudit.Electricity_supplied_GWh,G) ...
    ./ 1000;

fprintf('\nForward EF coverage by reactor type:\n\n');

disp(forwardTypeSummary);

%% Summarize effective historical EFs

fprintf('\nEffective historical EF summary:\n\n');

fprintf('Physical reactors represented   : %d\n', ...
    height(reactorLookup));

fprintf('Independent EF calibration units: %d\n', ...
    height(effectiveEF));

fprintf('Individual EF units             : %d\n', ...
    sum(effectiveEF.EF_source ...
    == "effective_individual_EF"));

fprintf('Grouped EF units                : %d\n', ...
    sum(effectiveEF.EF_source ...
    == "effective_group_EF"));

fprintf('Units without historical power  : %d\n', ...
    sum(effectiveEF.EF_source ...
    == "no_historical_generation"));

fprintf('Historical emissions            : %.6f TBq\n', ...
    sum(effectiveEF.Total_org_GBq)/1000);

fprintf('Emissions used in EF calibration: %.6f TBq\n', ...
    sum(effectiveEF.Calibration_org_GBq)/1000);

fprintf('Excluded emissions              : %.6f TBq\n', ...
    sum(effectiveEF.Excluded_org_GBq)/1000);

fprintf('Historical electricity          : %.4f TWh\n', ...
    sum(effectiveEF.Electricity_GWh)/1000);

fprintf('\nForward projection requirements:\n\n');

fprintf('Positive-power reactor-years    : %d\n', ...
    height(forwardAudit));

fprintf('Covered by effective EF         : %d\n', ...
    sum(forwardAudit.HasEffectiveEF));

fprintf('Requiring fallback EF           : %d\n', ...
    height(remainingForward));

fprintf('Electricity covered             : %.4f %%\n', ...
    100 .* sum(forwardAudit.Electricity_supplied_GWh( ...
    forwardAudit.HasEffectiveEF)) ...
    ./ sum(forwardAudit.Electricity_supplied_GWh));

%% Save results

save(fullfile(processedDir, ...
    'effective_historical_EF.mat'), ...
    'effectiveEF', ...
    'reactorLookup', ...
    'excludedRecords', ...
    'positiveExcludedRecords', ...
    'EFchangeReview', ...
    'forwardAudit', ...
    'remainingForward', ...
    'forwardSummary', ...
    'forwardTypeSummary', ...
    'startYear', ...
    'endYear', ...
    'forwardYears');

fprintf('\nEffective historical EF audit completed.\n');