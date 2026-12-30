%% Description
% Diagnose global organic 14C emission factors (EF) for
% completing the historical emission inventory (2010-2023).
%
% Compare five EF weighting methods:
%   1. Electricity-weighted mean.
%   2. Equal donor mean.
%   3. Median of independent donor EF.
%   4. Reactor-count-weighted mean.
%   5. Equal country mean.
%
% Evaluate four donor populations:
%   1. Full, including USA.
%   2. Full, excluding USA.
%   3. Reported/corrected only, including USA.
%   4. Reported/corrected only, excluding USA.
%
% Evaluate geographical transferability using leave-one-country-out
% cross-validation.
%
% Input:
%   data/processed/reactor_EF.mat
%   data/processed/country_EF.mat
%   data/processed/reactor_matching_final.mat
%   data/processed/gaseous_emissions_country_EF.mat
%
% Output:
%   data/processed/global_EF.mat
%
% Units:
%   Internal EF : GBq/GWh
%   Display EF  : GBq/GWyr
%   Emissions   : GBq or TBq
%   Electricity : GWh or TWh
%
% Assumptions and limitations:
%   Historical EF within each donor is electricity-weighted.
%   Overlapping reporting entities are consolidated using the
%   independent donor units established in audit_country_EF.m.
%   Reactor-count weighting uses nominal mapped physical reactors.
%   Explicit zero EF values are retained.
%   EF-generated emissions are excluded from calibration.
%   Cross-validation does not independently validate ER estimates.
%   No emissions are patched or modified.
%   Forward extrapolation to 2024-2025 is excluded.
%
% Dependencies:
%   audit_reactor_EF.m
%   audit_country_EF.m
%   patch_country_EF.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

load(fullfile(processedDir, ...
    'reactor_EF.mat'),'annualEF');

countryAudit = load(fullfile(processedDir, ...
    'country_EF.mat'),'D','U');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'),'reactorMap');

inventory = load(fullfile(processedDir, ...
    'gaseous_emissions_country_EF.mat'));

%% Define audit parameters

startYear = 2010;
endYear = 2023;

targetTypes = ["PWR","BWR","VVER"];

GWh_per_GWyr = 8760;

estimators = [
    "electricity_weighted"
    "equal_donor_mean"
    "median"
    "reactor_weighted"
    "equal_country_mean"
    ];

scenarios = [
    "full_all"
    "full_noUSA"
    "reported_all"
    "reported_noUSA"
    ];

%% Select original annual EF calibration records

A = annualEF( ...
    annualEF.Year >= startYear ...
    & annualEF.Year <= endYear ...
    & ismember(annualEF.ReactorType,targetTypes),:);

assert(all(isfinite(A.EF) & A.EF >= 0), ...
    'Invalid annual EF.');

assert(all(isfinite(A.Electricity_GWh) ...
    & A.Electricity_GWh > 0), ...
    'Invalid calibration electricity.');

%% Separate reported and ER-estimated donors

A_reported = A(A.IsReportedDonor,:);

fprintf('\nAnnual EF calibration records:\n\n');

fprintf('Full population     : %d\n',height(A));

fprintf('Reported/corrected  : %d\n', ...
    height(A_reported));

fprintf('ER-estimated        : %d\n', ...
    sum(A.IsERestimated));

%% Prepare independent donor mapping

D = countryAudit.D;

donorLookup = D(:,{'ReportingID','DonorUnit'});

assert(numel(unique(donorLookup.ReportingID)) ...
    == height(donorLookup), ...
    'Duplicate historical donor identifiers.');

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

%% Recalculate independent donor units

% Use the same donor-unit definitions for both populations.
% Recalculate historical EF using only eligible annual records.

U_full = buildDonorUnits(A,donorLookup,map);

U_reported = buildDonorUnits( ...
    A_reported,donorLookup,map);

%% Verify consistency with country EF audit

previousU = countryAudit.U;

[found,loc] = ismember( ...
    U_full.DonorUnit,previousU.DonorUnit);

assert(all(found), ...
    'Independent donor unit missing from country audit.');

assert(height(U_full) == height(previousU), ...
    'Independent donor count changed.');

assert(all(abs(U_full.EF ...
    - previousU.EF(loc)) < 1e-12), ...
    'Independent donor EF changed.');

%% Construct four donor populations

U_full_noUSA = U_full(U_full.Country ~= "USA",:);

U_reported_noUSA = U_reported( ...
    U_reported.Country ~= "USA",:);

populations = {
    U_full
    U_full_noUSA
    U_reported
    U_reported_noUSA
    };

%% Display donor population sizes

fprintf('\nIndependent donor populations:\n\n');

for i = 1:numel(scenarios)

    fprintf('%-20s : %d donor units\n', ...
        char(scenarios(i)),height(populations{i}));

end

%% Load remaining global EF requirements

R = inventory.remainingEF;

assert(all(R.EF_method == "global_EF"), ...
    'Non-global EF requirements remain.');

assert(all(R.Year >= startYear ...
    & R.Year <= endYear), ...
    'Unexpected year in global EF requirements.');

assert(all(isfinite(R.Electricity_supplied_GWh) ...
    & R.Electricity_supplied_GWh > 0), ...
    'Invalid recipient electricity production.');

key = R.ReactorID + "::" + string(R.Year);

assert(numel(unique(key)) == height(R), ...
    'Duplicate global EF recipient reactor-years.');

%% Summarize global EF recipients

[G,recipientSummary] = findgroups(R(:, ...
    {'Country','ReactorType'}));

recipientSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)),R.ReactorID,G);

recipientSummary.N_reactor_years = splitapply( ...
    @numel,R.Year,G);

recipientSummary.Electricity_TWh = splitapply( ...
    @sum,R.Electricity_supplied_GWh,G) ./ 1000;

fprintf('\nGlobal EF recipients:\n\n');

disp(recipientSummary);

%% Calculate geographical donor contributions

[G,countryContribution] = findgroups(U_full(:, ...
    {'Country','ReactorType'}));

countryContribution.N_donors = splitapply( ...
    @numel,U_full.EF,G);

countryContribution.N_reactors = splitapply( ...
    @sum,U_full.N_reactors,G);

countryContribution.N_entity_years = splitapply( ...
    @sum,U_full.N_entity_years,G);

countryContribution.Org_GBq = splitapply( ...
    @sum,U_full.Total_org_GBq,G);

countryContribution.Electricity_GWh = splitapply( ...
    @sum,U_full.Total_electricity_GWh,G);

countryContribution.EF_GWyr = ...
    countryContribution.Org_GBq ...
    ./ countryContribution.Electricity_GWh ...
    .* GWh_per_GWyr;

countryContribution.ElectricityShare_pct = ...
    nan(height(countryContribution),1);

countryContribution.DonorShare_pct = ...
    nan(height(countryContribution),1);

countryContribution.EmissionShare_pct = ...
    nan(height(countryContribution),1);

for i = 1:numel(targetTypes)

    idx = countryContribution.ReactorType ...
        == targetTypes(i);

    countryContribution.ElectricityShare_pct(idx) = ...
        100 .* countryContribution.Electricity_GWh(idx) ...
        ./ sum(countryContribution.Electricity_GWh(idx));

    countryContribution.DonorShare_pct(idx) = ...
        100 .* countryContribution.N_donors(idx) ...
        ./ sum(countryContribution.N_donors(idx));

    totalOrg = sum(countryContribution.Org_GBq(idx));

    if totalOrg > 0

        countryContribution.EmissionShare_pct(idx) = ...
            100 .* countryContribution.Org_GBq(idx) ...
            ./ totalOrg;

    end

end

fprintf('\nGeographical donor contributions:\n\n');

disp(countryContribution);

%% Calculate alternative global EF estimates

rows = cell(numel(scenarios) ...
    * numel(targetTypes) ...
    * numel(estimators),1);

k = 0;

for i = 1:numel(scenarios)

    U = populations{i};

    for j = 1:numel(targetTypes)

        reactorType = targetTypes(j);

        T = U(U.ReactorType == reactorType,:);

        assert(~isempty(T), ...
            'Global EF donor population is empty.');

        values = calculateEF(T);

        %% Recipient electricity

        idx = R.ReactorType == reactorType;

        P_missing = sum( ...
            R.Electricity_supplied_GWh(idx));

        %% Between-donor EF variability

        if height(T) > 1
            EF_std = std(T.EF);
        else
            EF_std = NaN;
        end

        %% Evaluate each estimator

        for m = 1:numel(estimators)

            EF = values(m);

            estimatedOrg = EF * P_missing;

            k = k + 1;

            rows{k} = table( ...
                scenarios(i), ...
                reactorType, ...
                estimators(m), ...
                height(T), ...
                sum(T.N_reactors), ...
                numel(unique(T.Country)), ...
                sum(T.N_entity_years), ...
                sum(T.N_reported_years), ...
                sum(T.N_ER_estimated_years), ...
                EF, ...
                EF * GWh_per_GWyr, ...
                EF_std * GWh_per_GWyr, ...
                sum(idx), ...
                P_missing/1000, ...
                estimatedOrg/1000, ...
                'VariableNames',{
                'Scenario'
                'ReactorType'
                'Estimator'
                'N_donors'
                'N_reactors'
                'N_countries'
                'N_entity_years'
                'N_reported_years'
                'N_ER_estimated_years'
                'EF_GBq_per_GWh'
                'EF_GBq_per_GWyr'
                'BetweenDonor_SD_GWyr'
                'N_missing_reactor_years'
                'MissingElectricity_TWh'
                'Patch_TBq'
                });

        end

    end

end

globalEF = vertcat(rows{1:k});

%% Display alternative global EF estimates

fprintf('\nAlternative global EF estimates:\n\n');

disp(globalEF(:,{
    'Scenario'
    'ReactorType'
    'Estimator'
    'N_donors'
    'N_reactors'
    'N_countries'
    'EF_GBq_per_GWyr'
    'BetweenDonor_SD_GWyr'
    'Patch_TBq'
    }));

%% Reshape EF statistics for easier comparison

EFcomparison = unstack( ...
    globalEF(:,{
    'Scenario'
    'ReactorType'
    'Estimator'
    'EF_GBq_per_GWyr'}), ...
    'EF_GBq_per_GWyr','Estimator');

fprintf('\nGlobal EF comparison (GBq/GWyr):\n\n');

disp(EFcomparison);

%% Calculate current cumulative inventory

E = inventory.emissions;

idx = E.Year >= startYear ...
    & E.Year <= endYear ...
    & ismember(E.ReactorType, ...
    ["PWR","BWR","VVER","HWGCR"]);

assert(all(isfinite(E.C14_org_GBq(idx))), ...
    'Missing organic emissions in reconciled inventory.');

baseOrg_GBq = sum(E.C14_org_GBq(idx));

historicalOrg_GBq = sum( ...
    inventory.historicalEFPatches.C14_org_GBq);

countryOrg_GBq = sum( ...
    inventory.countryEFPatches.C14_org_GBq);

currentOrg_GBq = baseOrg_GBq ...
    + historicalOrg_GBq ...
    + countryOrg_GBq;

currentOrg_TBq = currentOrg_GBq / 1000;

nYears = endYear-startYear+1;

fprintf('\nCurrent inventory:\n\n');

fprintf('Cumulative emissions : %.4f TBq\n', ...
    currentOrg_TBq);

fprintf('Annual average       : %.4f TBq/yr\n', ...
    currentOrg_TBq/nYears);

%% Estimate completed inventory under each scenario

[G,inventorySensitivity] = findgroups( ...
    globalEF(:,{'Scenario','Estimator'}));

inventorySensitivity.GlobalPatch_TBq = ...
    splitapply(@sum,globalEF.Patch_TBq,G);

inventorySensitivity.TotalInventory_TBq = ...
    currentOrg_TBq ...
    + inventorySensitivity.GlobalPatch_TBq;

inventorySensitivity.MeanAnnual_TBq = ...
    inventorySensitivity.TotalInventory_TBq ./ nYears;

%% Compare with full electricity-weighted baseline

idx = inventorySensitivity.Scenario == "full_all" ...
    & inventorySensitivity.Estimator ...
    == "electricity_weighted";

assert(sum(idx) == 1, ...
    'Baseline global EF scenario missing.');

baseline_TBq = ...
    inventorySensitivity.TotalInventory_TBq(idx);

inventorySensitivity.DifferenceFromBaseline_TBq = ...
    inventorySensitivity.TotalInventory_TBq ...
    - baseline_TBq;

inventorySensitivity.DifferenceFromBaseline_pct = ...
    100 .* inventorySensitivity.DifferenceFromBaseline_TBq ...
    ./ baseline_TBq;

fprintf('\nCompleted inventory sensitivity:\n\n');

disp(inventorySensitivity);

%% Leave-one-country-out cross-validation

% Withhold all donor units belonging to one country.
%
% Reconstruct cumulative emissions of the withheld country
% using global EF calculated from the remaining countries.
%
% Evaluate two validation populations:
%   1. Full available organic emissions.
%   2. Reported/corrected organic emissions only.
%
% All four training scenarios are tested against both
% validation populations.

testPopulations = {
    U_full
    U_reported
    };

testLabels = [
    "full"
    "reported"
    ];

CVrows = {};

k = 0;

for q = 1:numel(testPopulations)

    testU = testPopulations{q};

    testGroups = unique(testU(:, ...
        {'Country','ReactorType'}));

    for i = 1:height(testGroups)

        country = testGroups.Country(i);

        reactorType = testGroups.ReactorType(i);

        %% Select withheld country

        test = testU( ...
            testU.Country == country ...
            & testU.ReactorType == reactorType,:);

        observed = sum(test.Total_org_GBq);

        P_test = sum(test.Total_electricity_GWh);

        observedEF = observed/P_test;

        %% Evaluate each training scenario

        for j = 1:numel(scenarios)

            U = populations{j};

            % Remove the entire withheld country.

            train = U(U.Country ~= country ...
                & U.ReactorType == reactorType,:);

            if isempty(train)
                continue
            end

            values = calculateEF(train);

            %% Evaluate all five EF estimators

            for m = 1:numel(estimators)

                EF = values(m);

                predicted = EF * P_test;

                predictionError = predicted - observed;

                k = k + 1;

                CVrows{k,1} = table( ...
                    testLabels(q), ...
                    country, ...
                    reactorType, ...
                    scenarios(j), ...
                    estimators(m), ...
                    height(test), ...
                    height(train), ...
                    numel(unique(train.Country)), ...
                    P_test, ...
                    observed, ...
                    predicted, ...
                    predictionError, ...
                    observedEF * GWh_per_GWyr, ...
                    EF * GWh_per_GWyr, ...
                    'VariableNames',{
                    'TestPopulation'
                    'TestCountry'
                    'ReactorType'
                    'Scenario'
                    'Estimator'
                    'N_test_donors'
                    'N_training_donors'
                    'N_training_countries'
                    'Electricity_GWh'
                    'Observed_GBq'
                    'Predicted_GBq'
                    'Error_GBq'
                    'ObservedEF_GWyr'
                    'PredictedEF_GWyr'
                    });

            end

        end

    end

end

CV = vertcat(CVrows{:});

%% Restrict to common cross-validation folds

% Only compare withheld countries for which every candidate
% scenario and estimator produced a valid prediction.

[G,foldSummary] = findgroups(CV(:,{
    'TestPopulation'
    'TestCountry'
    'ReactorType'}));

foldSummary.N_predictions = splitapply( ...
    @numel,CV.Error_GBq,G);

nExpected = numel(scenarios)*numel(estimators);

foldSummary.Complete = ...
    foldSummary.N_predictions == nExpected;

CV_common = CV(foldSummary.Complete(G),:);

fprintf('\nCross-validation folds:\n\n');

fprintf('Total folds    : %d\n',height(foldSummary));

fprintf('Complete folds : %d\n', ...
    sum(foldSummary.Complete));

fprintf('Excluded folds : %d\n', ...
    sum(~foldSummary.Complete));

%% Cross-validation summary by reactor type

CV_typeSummary = summarizeCV(CV_common,{
    'TestPopulation'
    'ReactorType'
    'Scenario'
    'Estimator'});

%% Cross-validation excluding USA as a test country

% Most current global EF recipients are outside the USA.
% Assess whether results change when the USA is omitted
% from the validation population as well.

CV_nonUSA = CV_common( ...
    CV_common.TestCountry ~= "USA",:);

CV_nonUSA_summary = summarizeCV(CV_nonUSA,{
    'TestPopulation'
    'ReactorType'
    'Scenario'
    'Estimator'});

%% Extract country-specific prediction errors

CV_country = CV_common;

CV_country.EF_error_GWyr = ...
    CV_country.PredictedEF_GWyr ...
    - CV_country.ObservedEF_GWyr;

CV_country.RelativeBias_pct = ...
    100 .* CV_country.Error_GBq ...
    ./ CV_country.Observed_GBq;

CV_country.RelativeBias_pct( ...
    CV_country.Observed_GBq == 0) = NaN;

%% Display full-population cross-validation results

fprintf('\nCross-validation against full emissions:\n\n');

disp(CV_typeSummary( ...
    CV_typeSummary.TestPopulation == "full",:));

%% Display reported-only cross-validation results

fprintf('\nCross-validation against reported emissions:\n\n');

disp(CV_typeSummary( ...
    CV_typeSummary.TestPopulation == "reported",:));

%% Display non-USA cross-validation results

fprintf('\nCross-validation excluding USA as test country:\n\n');

disp(CV_nonUSA_summary);

%% Verify accounting

assert(height(globalEF) == ...
    numel(scenarios)*numel(estimators)*numel(targetTypes), ...
    'Incomplete global EF scenario population.');

assert(all(isfinite(globalEF.EF_GBq_per_GWh) ...
    & globalEF.EF_GBq_per_GWh >= 0), ...
    'Invalid global EF estimate.');

%% Save audit results

save(fullfile(processedDir,'global_EF.mat'), ...
    'U_full', ...
    'U_full_noUSA', ...
    'U_reported', ...
    'U_reported_noUSA', ...
    'globalEF', ...
    'EFcomparison', ...
    'countryContribution', ...
    'recipientSummary', ...
    'inventorySensitivity', ...
    'currentOrg_TBq', ...
    'CV', ...
    'CV_common', ...
    'CV_country', ...
    'CV_typeSummary', ...
    'CV_nonUSA_summary', ...
    'foldSummary', ...
    'scenarios', ...
    'estimators', ...
    'startYear', ...
    'endYear');

fprintf('\nGlobal EF audit completed and saved.\n');

%% Local function: Construct independent donor units

function U = buildDonorUnits(A,donorLookup,map)

    [found,loc] = ismember( ...
        A.ReportingID,donorLookup.ReportingID);

    assert(all(found), ...
        'Annual EF donor lacks independent donor mapping.');

    A.DonorUnit = donorLookup.DonorUnit(loc);

    [G,U] = findgroups(A(:,{
        'Country','ReactorType','DonorUnit'}));

    U.N_entities = splitapply( ...
        @(x) numel(unique(x)),A.ReportingID,G);

    U.N_entity_years = splitapply( ...
        @numel,A.Year,G);

    U.N_reported_years = splitapply( ...
        @sum,A.IsReportedDonor,G);

    U.N_ER_estimated_years = splitapply( ...
        @sum,A.IsERestimated,G);

    U.Total_org_GBq = splitapply( ...
        @sum,A.Annual_org_GBq,G);

    U.Total_electricity_GWh = splitapply( ...
        @sum,A.Electricity_GWh,G);

    U.EF = U.Total_org_GBq ...
        ./ U.Total_electricity_GWh;

    U.N_reactors = zeros(height(U),1);

    for i = 1:height(U)

        ids = unique(A.ReportingID(G == i));

        idx = ismember(map.ReportingID,ids);

        U.N_reactors(i) = ...
            numel(unique(map.ReactorID(idx)));

    end

    assert(all(U.N_reactors > 0), ...
        'Donor unit lacks physical reactor mapping.');

    assert(all(isfinite(U.EF) & U.EF >= 0), ...
        'Invalid independent donor EF.');

end

%% Local function: Calculate alternative EF estimators

function values = calculateEF(T)

    %% 1. Electricity-weighted mean

    EF_electricity = sum(T.Total_org_GBq) ...
        / sum(T.Total_electricity_GWh);

    %% 2. Equal donor mean

    EF_mean = mean(T.EF);

    %% 3. Median

    EF_median = median(T.EF);

    %% 4. Reactor-count-weighted mean

    EF_reactor = sum(T.EF .* T.N_reactors) ...
        / sum(T.N_reactors);

    %% 5. Equal country mean

    G = findgroups(T.Country);

    countryOrg = splitapply( ...
        @sum,T.Total_org_GBq,G);

    countryPower = splitapply( ...
        @sum,T.Total_electricity_GWh,G);

    countryEF = countryOrg ./ countryPower;

    EF_country = mean(countryEF);

    %% Return all estimators

    values = [
        EF_electricity
        EF_mean
        EF_median
        EF_reactor
        EF_country
        ];

end

%% Local function: Summarize cross-validation

function S = summarizeCV(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    S.N_test_countries = splitapply( ...
        @(x) numel(unique(x)),T.TestCountry,G);

    S.Mean_training_countries = splitapply( ...
        @mean,T.N_training_countries,G);

    %% Cumulative emission errors

    observed = splitapply( ...
        @sum,T.Observed_GBq,G);

    totalError = splitapply( ...
        @sum,T.Error_GBq,G);

    absoluteError = splitapply( ...
        @sum,abs(T.Error_GBq),G);

    %% Cumulative relative bias

    S.RelativeBias_pct = ...
        100 .* totalError ./ observed;

    %% Weighted absolute percentage error

    S.WAPE_pct = ...
        100 .* absoluteError ./ observed;

    %% EF error with equal test-country weighting

    EFerror = T.PredictedEF_GWyr ...
        - T.ObservedEF_GWyr;

    S.EF_Bias_GWyr = splitapply( ...
        @mean,EFerror,G);

    S.EF_MAE_GWyr = splitapply( ...
        @mean,abs(EFerror),G);

    S.EF_RMSE_GWyr = sqrt(splitapply( ...
        @mean,EFerror.^2,G));

    %% Handle zero observed emissions

    S.RelativeBias_pct(observed == 0) = NaN;

    S.WAPE_pct(observed == 0) = NaN;

end