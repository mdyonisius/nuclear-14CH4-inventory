%% Description
% Diagnose country-specific organic 14C emission factors (EF)
% and determine eligibility for country-level EF patching.
%
% Compare electricity-weighted mean, arithmetic mean, and median
% EF across historical donor entities.
%
% Evaluate country versus global EF using leave-one-independent-
% donor-out cross-validation.
%
% Input:
%   data/processed/reactor_EF.mat
%   data/processed/reactor_matching_final.mat
%   data/processed/gaseous_emissions_historical_EF.mat
%
% Output:
%   data/processed/country_EF.mat
%
% Units:
%   Internal EF calculations : GBq/GWh
%   Displayed EF statistics  : GBq/GWyr
%   Emissions               : GBq
%   Electricity             : GWh
%
% Assumptions and limitations:
%   Historical entity EF is electricity-weighted.
%   Both reported and ER-estimated emissions are retained.
%   Overlapping reporting entities are consolidated into
%   independent donor units to avoid duplicate representation.
%   A minimum of three independent donors is provisionally
%   required for country EF patching.
%   Countries with insufficient donors fall back to global EF.
%   USA inclusion in global EF is evaluated as a sensitivity test.
%   EF-generated emissions are excluded from calibration.
%   Cross-validation evaluates cumulative donor emissions,
%   rather than annual emission variability.
%
% No emissions are patched or modified.
% Analysis is restricted to 2010-2023.
%
% Dependencies:
%   audit_reactor_EF.m
%   patch_historical_EF.m
%   match_reactors_manual.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data','processed');

load(fullfile(processedDir, ...
    'reactor_EF.mat'), 'reactorEF');

load(fullfile(processedDir, ...
    'reactor_matching_final.mat'), 'reactorMap');

load(fullfile(processedDir, ...
    'gaseous_emissions_historical_EF.mat'), ...
    'remainingEF');

%% Define audit parameters

targetTypes = ["PWR","BWR","VVER"];

minCountryDonors = 3;

strongCountryDonors = 5;

GWh_per_GWyr = 8760;

%% Select historical EF donors

D = reactorEF( ...
    ismember(reactorEF.ReactorType,targetTypes) ...
    & isfinite(reactorEF.EF_weighted) ...
    & reactorEF.EF_weighted >= 0 ...
    & reactorEF.Total_electricity_GWh > 0,:);

assert(numel(unique(D.ReportingID)) == height(D), ...
    'Duplicate reporting entity identifiers.');

fprintf('\nOriginal historical donor entities: %d\n', ...
    height(D));

%% Identify overlapping reporting entities

% Reporting entities can share individual reactors.
% For example, Swedish grouped historical records and
% subsequent individual reactor records.
%
% Consolidate connected reporting entities into independent
% donor units before calculating country/global EF statistics.

map = unique(reactorMap(:, ...
    {'ReportingID','ReactorID'}));

map = map(ismember(map.ReportingID,D.ReportingID),:);

assert(all(ismember(D.ReportingID,map.ReportingID)), ...
    'Historical donor lacks reactor mapping.');

reactorIDs = unique(map.ReactorID);

[~,rowIndex] = ismember(map.ReportingID,D.ReportingID);

[~,colIndex] = ismember(map.ReactorID,reactorIDs);

%% Construct reporting entity-reactor membership matrix

M = sparse(rowIndex,colIndex, ...
    ones(height(map),1), ...
    height(D),numel(reactorIDs));

% Two reporting entities are connected if they share
% at least one physical reactor.

adjacency = M * M';

adjacency = triu(adjacency > 0,1);

donorGraph = graph(double(adjacency),'upper');

D.DonorUnit = conncomp(donorGraph).';

%% Verify country and reactor-type consistency

units = unique(D.DonorUnit);

for i = 1:numel(units)

    idx = D.DonorUnit == units(i);

    assert(numel(unique(D.Country(idx))) == 1, ...
        'Overlapping donors span multiple countries.');

    assert(numel(unique(D.ReactorType(idx))) == 1, ...
        'Overlapping donors span multiple reactor types.');

end

%% Summarize independent donor units

[G,U] = findgroups(D(:, ...
    {'Country','ReactorType','DonorUnit'}));

U.ReportingIDs = splitapply( ...
    @(x) strjoin(x," | "), D.ReportingID,G);

U.N_entities = splitapply( ...
    @numel,D.ReportingID,G);

U.N_entity_years = splitapply( ...
    @sum,D.N_years,G);

U.N_reported_years = splitapply( ...
    @sum,D.N_reported,G);

U.N_ER_estimated_years = splitapply( ...
    @sum,D.N_ER_estimated,G);

U.Total_org_GBq = splitapply( ...
    @sum,D.Total_org_GBq,G);

U.Total_electricity_GWh = splitapply( ...
    @sum,D.Total_electricity_GWh,G);

%% Calculate weighted historical EF for each donor unit

U.EF = U.Total_org_GBq ...
    ./ U.Total_electricity_GWh;

%% Count physical reactors represented by each donor unit

U.N_reactors = zeros(height(U),1);

for i = 1:height(U)

    ids = D.ReportingID( ...
        D.DonorUnit == U.DonorUnit(i));

    idx = ismember(map.ReportingID,ids);

    U.N_reactors(i) = ...
        numel(unique(map.ReactorID(idx)));

end

%% Verify conservation after donor consolidation

assert(abs(sum(U.Total_org_GBq) ...
    - sum(D.Total_org_GBq)) < 1e-6, ...
    'Organic activity accounting inconsistent.');

assert(abs(sum(U.Total_electricity_GWh) ...
    - sum(D.Total_electricity_GWh)) < 1e-5, ...
    'Electricity accounting inconsistent.');

fprintf('Independent donor units: %d\n',height(U));

fprintf('\nConsolidated reporting entities:\n\n');

disp(U(U.N_entities > 1,:));

%% Calculate country EF statistics

countryEF = summarizeDonors(U, ...
    {'Country','ReactorType'});

%% Determine country EF eligibility

countryEF.Eligible = ...
    countryEF.N_donors >= minCountryDonors;

countryEF.Confidence = ...
    repmat("insufficient",height(countryEF),1);

countryEF.Confidence( ...
    countryEF.N_donors >= minCountryDonors) = ...
    "limited";

countryEF.Confidence( ...
    countryEF.N_donors >= strongCountryDonors) = ...
    "adequate_donor_count";

%% Calculate global reference EF: all countries

globalEF_all = summarizeDonors(U, ...
    {'ReactorType'});

globalEF_all.Scenario = ...
    repmat("all_countries",height(globalEF_all),1);

%% Calculate global reference EF: excluding USA

U_noUSA = U(U.Country ~= "USA",:);

globalEF_noUSA = summarizeDonors(U_noUSA, ...
    {'ReactorType'});

globalEF_noUSA.Scenario = ...
    repmat("exclude_USA",height(globalEF_noUSA),1);

globalEF = [globalEF_all; globalEF_noUSA];

%% Compare country EF against global EF

[found,loc] = ismember( ...
    countryEF.ReactorType,globalEF_all.ReactorType);

assert(all(found),'Global EF reference missing.');

countryEF.Global_weighted = ...
    globalEF_all.EF_weighted(loc);

countryEF.Global_mean = ...
    globalEF_all.EF_mean(loc);

countryEF.Global_median = ...
    globalEF_all.EF_median(loc);

countryEF.Difference_weighted_pct = ...
    100 .* (countryEF.EF_weighted ...
    - countryEF.Global_weighted) ...
    ./ countryEF.Global_weighted;

countryEF.Difference_mean_pct = ...
    100 .* (countryEF.EF_mean ...
    - countryEF.Global_mean) ...
    ./ countryEF.Global_mean;

countryEF.Difference_median_pct = ...
    100 .* (countryEF.EF_median ...
    - countryEF.Global_median) ...
    ./ countryEF.Global_median;

%% Reassess country EF patching requirements

% Preserve the original EF classification.
% Store the proposed classification separately.

R = remainingEF;

R.ProposedEF_method = R.EF_method;

R.N_independent_country_donors = zeros(height(R),1);

R.CountryEF_confidence = strings(height(R),1);

R.CountryEF_reclassified = false(height(R),1);

for i = 1:height(R)

    idx = countryEF.Country == R.Country(i) ...
        & countryEF.ReactorType == R.ReactorType(i);

    C = countryEF(idx,:);

    %% No country-specific EF available

    if isempty(C)

        R.CountryEF_confidence(i) = "no_donors";

        R.ProposedEF_method(i) = "global_EF";

        continue

    end

    %% Country-specific EF available

    R.N_independent_country_donors(i) = C.N_donors;

    R.CountryEF_confidence(i) = C.Confidence;

    if C.Eligible

        R.ProposedEF_method(i) = "country_EF";

    else

        R.ProposedEF_method(i) = "global_EF";

    end

end

R.CountryEF_reclassified = ...
    R.ProposedEF_method ~= R.EF_method;

%% Verify global EF availability

idx = R.ProposedEF_method == "global_EF";

assert(all(ismember(R.ReactorType(idx), ...
    globalEF_all.ReactorType)), ...
    'No global EF available for one or more recipients.');

%% Summarize revised patching requirements

[G,patchSummary] = findgroups(R(:, ...
    {'ProposedEF_method','ReactorType'}));

patchSummary.N_reactors = splitapply( ...
    @(x) numel(unique(x)),R.ReactorID,G);

patchSummary.N_reactor_years = splitapply( ...
    @numel,R.Year,G);

patchSummary.Electricity_TWh = splitapply( ...
    @sum,R.Electricity_supplied_GWh,G) ./ 1000;

%% Identify reclassified country EF recipients

reclassifiedRecords = R(R.CountryEF_reclassified,:);

if ~isempty(reclassifiedRecords)

    [G,reclassifiedSummary] = findgroups( ...
        reclassifiedRecords(:, ...
        {'Country','ReactorType','EF_method', ...
        'ProposedEF_method'}));

    reclassifiedSummary.N_reactors = splitapply( ...
        @(x) numel(unique(x)), ...
        reclassifiedRecords.ReactorID,G);

    reclassifiedSummary.N_reactor_years = splitapply( ...
        @numel,reclassifiedRecords.Year,G);

    reclassifiedSummary.N_donors = splitapply( ...
        @max, ...
        reclassifiedRecords.N_independent_country_donors,G);

    reclassifiedSummary.Electricity_TWh = splitapply( ...
        @sum, ...
        reclassifiedRecords.Electricity_supplied_GWh,G) ...
        ./ 1000;

else

    reclassifiedSummary = table();

end

%% Identify countries originally requiring country EF

recipientCountries = unique( ...
    remainingEF(remainingEF.EF_method == "country_EF", ...
    {'Country','ReactorType'}));

recipientCountryEF = innerjoin( ...
    countryEF,recipientCountries, ...
    'Keys',{'Country','ReactorType'});

%% Diagnostic estimates of country versus global EF

% Estimate emissions for all original country EF recipients
% under alternative EF methods.
% These estimates are diagnostic only.

S = remainingEF( ...
    remainingEF.EF_method == "country_EF",:);

[found,loc] = ismember( ...
    S.Country + "::" + S.ReactorType, ...
    countryEF.Country + "::" + countryEF.ReactorType);

assert(all(found),'Country EF donor statistics missing.');

C = countryEF(loc,:);

[found,loc] = ismember( ...
    S.ReactorType,globalEF_noUSA.ReactorType);

assert(all(found),'Global EF excluding USA unavailable.');

W = globalEF_noUSA(loc,:);

P = S.Electricity_supplied_GWh;

S.Country_weighted_GBq = C.EF_weighted .* P;

S.Country_mean_GBq = C.EF_mean .* P;

S.Country_median_GBq = C.EF_median .* P;

S.Global_weighted_GBq = C.Global_weighted .* P;

S.Global_mean_GBq = C.Global_mean .* P;

S.Global_median_GBq = C.Global_median .* P;

S.Global_noUSA_weighted_GBq = W.EF_weighted .* P;

S.Global_noUSA_mean_GBq = W.EF_mean .* P;

S.Global_noUSA_median_GBq = W.EF_median .* P;

%% Summarize diagnostic emissions by recipient country

[G,patchSensitivity] = findgroups(S(:, ...
    {'Country','ReactorType'}));

patchSensitivity.N_reactor_years = ...
    splitapply(@numel,S.Year,G);

patchSensitivity.Electricity_TWh = ...
    splitapply(@sum,S.Electricity_supplied_GWh,G) ...
    ./ 1000;

emissionVariables = [
    "Country_weighted_GBq"
    "Country_mean_GBq"
    "Country_median_GBq"
    "Global_weighted_GBq"
    "Global_mean_GBq"
    "Global_median_GBq"
    "Global_noUSA_weighted_GBq"
    "Global_noUSA_mean_GBq"
    "Global_noUSA_median_GBq"
    ];

for i = 1:numel(emissionVariables)

    name = emissionVariables(i);

    outputName = replace(name,"_GBq","_TBq");

    patchSensitivity.(outputName) = splitapply( ...
        @sum,S.(name),G) ./ 1000;

end

%% Leave-one-independent-donor-out cross-validation

% Withhold the entire historical record of one independent
% donor unit.
%
% Reconstruct its cumulative emissions using:
%   Country EF from remaining domestic donors.
%   Global EF from remaining worldwide donors.
%   Global EF from remaining non-USA donors.
%
% This tests transferability between reactors/sites,
% rather than between years of the same reactor/site.

n = height(U);

CVrows = cell(n*9,1);

k = 0;

estimators = [
    "weighted"
    "mean"
    "median"
    ];

populations = [
    "country"
    "global_all"
    "global_noUSA"
    ];

for i = 1:n

    %% Withheld donor

    test = U(i,:);

    %% Training population

    train = U(U.DonorUnit ~= test.DonorUnit,:);

    train = train( ...
        train.ReactorType == test.ReactorType,:);

    countryTrain = train( ...
        train.Country == test.Country,:);

    globalTrain = train;

    noUSATrain = train(train.Country ~= "USA",:);

    trainingSets = {
        countryTrain
        globalTrain
        noUSATrain
        };

    %% Evaluate each donor population

    for j = 1:numel(trainingSets)

        T = trainingSets{j};

        if isempty(T)
            continue
        end

        values = calculateEF(T);

        %% Evaluate each EF estimator

        for m = 1:numel(estimators)

            EF = values(m);

            observed = test.Total_org_GBq;

            predicted = EF ...
                * test.Total_electricity_GWh;

            error = predicted - observed;

            k = k + 1;

            CVrows{k} = table( ...
                test.Country, ...
                test.ReactorType, ...
                test.DonorUnit, ...
                populations(j), ...
                estimators(m), ...
                height(T), ...
                height(countryTrain), ...
                test.Total_electricity_GWh, ...
                observed, ...
                predicted, ...
                error, ...
                test.EF, ...
                EF, ...
                'VariableNames',{
                'Country'
                'ReactorType'
                'DonorUnit'
                'Population'
                'Estimator'
                'N_training_donors'
                'N_country_training_donors'
                'Electricity_GWh'
                'Observed_GBq'
                'Predicted_GBq'
                'Error_GBq'
                'Observed_EF'
                'Predicted_EF'
                });

        end

    end

end

CV = vertcat(CVrows{1:k});

%% Cross-validation summary by country and reactor type

CV_countrySummary = summarizeCV(CV, ...
    {'Country','ReactorType','Population','Estimator'});

%% Compare country/global methods on common donor population

% Exclude tests where no domestic training donor exists.
% This ensures that country and global performance is
% compared using the same withheld donor population.

CV_common = CV(CV.N_country_training_donors > 0,:);

CV_typeSummary = summarizeCV(CV_common, ...
    {'ReactorType','Population','Estimator'});

CV_overall = summarizeCV(CV_common, ...
    {'Population','Estimator'});

%% Cross-validation for countries requiring country EF

CV_recipientSummary = innerjoin( ...
    CV_countrySummary,recipientCountries, ...
    'Keys',{'Country','ReactorType'});

%% Sensitivity to minimum country donor threshold

thresholds = 1:6;

thresholdSummary = table(thresholds.', ...
    'VariableNames',{'MinimumDonors'});

for i = 1:numel(thresholds)

    idx = R.N_independent_country_donors ...
        >= thresholds(i);

    thresholdSummary.Country_reactor_years(i) = ...
        sum(idx);

    thresholdSummary.Global_reactor_years(i) = ...
        sum(~idx);

    thresholdSummary.Country_electricity_TWh(i) = ...
        sum(R.Electricity_supplied_GWh(idx))/1000;

    thresholdSummary.Global_electricity_TWh(i) = ...
        sum(R.Electricity_supplied_GWh(~idx))/1000;

end

%% Display country EF statistics

fprintf('\nCountry EF statistics (GBq/GWyr):\n\n');

disp(displayEF(countryEF,GWh_per_GWyr));

%% Display global EF statistics

fprintf('\nGlobal EF reference statistics (GBq/GWyr):\n\n');

disp(displayEF(globalEF,GWh_per_GWyr));

%% Display country EF recipients

fprintf('\nCountry EF required for these countries:\n\n');

disp(displayEF(recipientCountryEF,GWh_per_GWyr));

%% Display revised patching requirements

fprintf('\nMinimum independent country donors: %d\n', ...
    minCountryDonors);

fprintf('\nReclassified country EF recipients:\n\n');

disp(reclassifiedSummary);

fprintf('\nRevised patching requirements:\n\n');

disp(patchSummary);

%% Display donor threshold sensitivity

fprintf('\nSensitivity to minimum donor threshold:\n\n');

disp(thresholdSummary);

%% Display emission sensitivity

fprintf('\nDiagnostic patch emissions (TBq):\n\n');

disp(patchSensitivity);

%% Display cross-validation results

fprintf('\nCross-validation for recipient countries:\n\n');

disp(CV_recipientSummary);

fprintf('\nCross-validation by reactor type:\n\n');

disp(CV_typeSummary);

fprintf('\nOverall cross-validation:\n\n');

disp(CV_overall);

%% Verify patch accounting

assert(height(R) == height(remainingEF), ...
    'Remaining reactor-year count changed.');

assert(sum(patchSummary.N_reactor_years) ...
    == height(remainingEF), ...
    'Revised patch accounting inconsistent.');

%% Save country EF audit

save(fullfile(processedDir,'country_EF.mat'), ...
    'D', ...
    'U', ...
    'countryEF', ...
    'globalEF', ...
    'globalEF_all', ...
    'globalEF_noUSA', ...
    'recipientCountryEF', ...
    'R', ...
    'patchSummary', ...
    'reclassifiedRecords', ...
    'reclassifiedSummary', ...
    'patchSensitivity', ...
    'thresholdSummary', ...
    'CV', ...
    'CV_common', ...
    'CV_countrySummary', ...
    'CV_recipientSummary', ...
    'CV_typeSummary', ...
    'CV_overall', ...
    'minCountryDonors', ...
    'strongCountryDonors');

fprintf('\nCountry EF audit completed and saved.\n');

%% Local function: Calculate alternative EF estimators

function values = calculateEF(T)

    EF_weighted = sum(T.Total_org_GBq) ...
        / sum(T.Total_electricity_GWh);

    EF_mean = mean(T.EF);

    EF_median = median(T.EF);

    values = [EF_weighted,EF_mean,EF_median];

end

%% Local function: Summarize donor population

function S = summarizeDonors(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    S.N_donors = splitapply(@numel,T.EF,G);

    S.N_entities = splitapply(@sum,T.N_entities,G);

    S.N_reactors = splitapply(@sum,T.N_reactors,G);

    S.N_entity_years = splitapply( ...
        @sum,T.N_entity_years,G);

    S.N_reported_years = splitapply( ...
        @sum,T.N_reported_years,G);

    S.N_ER_estimated_years = splitapply( ...
        @sum,T.N_ER_estimated_years,G);

    S.Total_org_GBq = splitapply( ...
        @sum,T.Total_org_GBq,G);

    S.Total_electricity_GWh = splitapply( ...
        @sum,T.Total_electricity_GWh,G);

    %% Electricity-weighted mean

    S.EF_weighted = S.Total_org_GBq ...
        ./ S.Total_electricity_GWh;

    %% Equal donor weighting

    S.EF_mean = splitapply(@mean,T.EF,G);

    S.EF_median = splitapply(@median,T.EF,G);

    %% Between-donor variability

    S.EF_std = splitapply(@std,T.EF,G);

    S.EF_std(S.N_donors < 2) = NaN;

    S.EF_min = splitapply(@min,T.EF,G);

    S.EF_max = splitapply(@max,T.EF,G);

    S.EF_CV_pct = 100 .* S.EF_std ./ S.EF_mean;

    S.EF_CV_pct(S.EF_mean == 0) = NaN;

end

%% Local function: Cross-validation performance

function S = summarizeCV(T,groupVars)

    [G,S] = findgroups(T(:,groupVars));

    S.N_test_donors = splitapply( ...
        @numel,T.DonorUnit,G);

    S.Mean_training_donors = splitapply( ...
        @mean,T.N_training_donors,G);

    observed = splitapply(@sum,T.Observed_GBq,G);

    errors = splitapply(@sum,T.Error_GBq,G);

    absErrors = splitapply( ...
        @sum,abs(T.Error_GBq),G);

    %% Cumulative relative bias

    S.RelativeBias_pct = 100 .* errors ./ observed;

    %% Weighted absolute percentage error

    S.WAPE_pct = 100 .* absErrors ./ observed;

    %% EF prediction error with equal test donor weighting

    EFerror = (T.Predicted_EF ...
        - T.Observed_EF) .* 8760;

    S.EF_Bias_GBq_per_GWyr = ...
        splitapply(@mean,EFerror,G);

    S.EF_MAE_GBq_per_GWyr = ...
        splitapply(@mean,abs(EFerror),G);

    S.EF_RMSE_GBq_per_GWyr = sqrt( ...
        splitapply(@mean,EFerror.^2,G));

    %% Handle zero cumulative observed emissions

    S.RelativeBias_pct(observed == 0) = NaN;

    S.WAPE_pct(observed == 0) = NaN;

end

%% Local function: Convert EF units for display

function S = displayEF(T,conversion)

    S = T;

    variables = [
        "EF_weighted"
        "EF_mean"
        "EF_median"
        "EF_std"
        "EF_min"
        "EF_max"
        "Global_weighted"
        "Global_mean"
        "Global_median"
        ];

    for i = 1:numel(variables)

        name = variables(i);

        if ismember(name,string(S.Properties.VariableNames))

            S.(name) = S.(name) .* conversion;

        end

    end

    % Remove cumulative quantities to simplify displayed tables.

    removeVars = intersect( ...
        ["Total_org_GBq","Total_electricity_GWh"], ...
        string(S.Properties.VariableNames));

    S = removevars(S,removeVars);

end