%% Description
% Compare electricity-weighted mean and median historical organic
% 14C emission factors for historical EF gap filling.
%
% Evaluate:
%   1. Differences in EF for historical donor reporting entities.
%   2. Differences in estimated missing emissions.
%   3. Leave-one-year-out reconstruction of known annual emissions.
%
% Only historical EF recipients and their corresponding donors
% are considered. The analysis is restricted to 2010-2023.
%
% Input:
%   data/processed/reactor_EF.mat
%   data/processed/EF_patch_requirements.mat
%
% Output:
%   data/processed/historical_EF_method_audit.mat
%
% Units:
%   EF calculation : GBq/GWh
%   EF comparison  : GBq/GWyr
%   Emissions      : GBq
%
% Assumptions and limitations:
%   Both reported and ER-estimated organic emissions are retained.
%   Grouped historical EF is applied to individual member reactors.
%   Zero EF values and low electricity years are retained.
%   Cross-validation tests EF reconstruction but does not independently
%   validate the preceding ER reconstruction.
%
% No emissions are patched or modified.
%
% Dependencies:
%   audit_reactor_EF.m
%   audit_EF_patch_requirements.m

clc
clear
close all

%% Load processed data

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, 'reactor_EF.mat'), ...
    'annualEF', 'reactorEF');

load(fullfile(processedDir, ...
    'EF_patch_requirements.mat'), 'missingEF');

GWh_per_GWyr = 8760;

%% Select historical EF recipients

H = missingEF(ismember(missingEF.EF_method, [
    "historical_individual_EF"
    "historical_group_EF"
    ]),:);

%% Identify historical donor entities

donorIDs = unique(H.HistoricalDonorID);

D = reactorEF(ismember( ...
    reactorEF.ReportingID, donorIDs),:);

assert(numel(unique(D.ReportingID)) == height(D), ...
    'Duplicate historical donor identifiers.');

%% Match historical donors to missing reactor-years

[found, loc] = ismember( ...
    H.HistoricalDonorID, D.ReportingID);

assert(all(found), ...
    'Historical EF donor missing.');

%% Compare historical EF for each donor

donorComparison = D(:, {
    'Country','Reactor','ReactorType', ...
    'ReportingID','N_years','N_reported', ...
    'N_ER_estimated'});

donorComparison.EF_weighted_GWyr = ...
    D.EF_weighted .* GWh_per_GWyr;

donorComparison.EF_median_GWyr = ...
    D.EF_median .* GWh_per_GWyr;

donorComparison.Difference_GWyr = ...
    donorComparison.EF_median_GWyr ...
    - donorComparison.EF_weighted_GWyr;

donorComparison.Difference_pct = ...
    100 .* donorComparison.Difference_GWyr ...
    ./ donorComparison.EF_weighted_GWyr;

% Relative difference is undefined for zero weighted EF.

donorComparison.Difference_pct( ...
    donorComparison.EF_weighted_GWyr == 0) = NaN;

%% Estimate missing emissions using both methods

% Diagnostic estimates only; not inserted into the inventory.

H.EF_weighted = D.EF_weighted(loc);

H.EF_median = D.EF_median(loc);

H.Org_weighted_GBq = ...
    H.EF_weighted .* H.Electricity_supplied_GWh;

H.Org_median_GBq = ...
    H.EF_median .* H.Electricity_supplied_GWh;

H.Difference_GBq = ...
    H.Org_median_GBq - H.Org_weighted_GBq;

%% Summarize estimated emissions by donor

[G, donorImpact] = findgroups(H(:, ...
    {'HistoricalDonorID'}));

donorImpact.N_missing_years = ...
    splitapply(@numel, H.Year, G);

donorImpact.Weighted_GBq = ...
    splitapply(@sum, H.Org_weighted_GBq, G);

donorImpact.Median_GBq = ...
    splitapply(@sum, H.Org_median_GBq, G);

donorImpact.Difference_GBq = ...
    donorImpact.Median_GBq - donorImpact.Weighted_GBq;

donorImpact = sortrows(donorImpact, ...
    'Difference_GBq', 'descend');

%% Summarize sensitivity by reactor type

typeSummary = summarizePatch(H, {'ReactorType'});

%% Summarize sensitivity by country

countrySummary = summarizePatch(H, ...
    {'Country','ReactorType'});

%% Summarize sensitivity by patching method

methodSummary = summarizePatch(H, {'EF_method'});

%% Calculate total estimated historical emissions

totalWeighted = sum(H.Org_weighted_GBq);

totalMedian = sum(H.Org_median_GBq);

totalDifference = totalMedian - totalWeighted;

fprintf('\nHistorical EF method comparison:\n\n');

fprintf('Historical donor entities : %d\n', height(D));

fprintf('Recipient reactors        : %d\n', ...
    numel(unique(H.ReactorID)));

fprintf('Missing reactor-years     : %d\n', height(H));

fprintf('\nEstimated historical emissions:\n\n');

fprintf('Weighted mean EF : %.4f TBq\n', ...
    totalWeighted / 1000);

fprintf('Median EF        : %.4f TBq\n', ...
    totalMedian / 1000);

fprintf('Difference       : %.4f TBq\n', ...
    totalDifference / 1000);

fprintf('Relative change  : %.2f %%\n', ...
    100 * totalDifference / totalWeighted);

%% Display diagnostic tables

fprintf('\nHistorical donor EF comparison (GBq/GWyr):\n\n');

disp(donorComparison);

fprintf('\nEstimated emissions by reactor type:\n\n');

disp(typeSummary);

fprintf('\nEstimated emissions by country:\n\n');

disp(countrySummary);

fprintf('\nEstimated emissions by patching method:\n\n');

disp(methodSummary);

fprintf('\nLargest differences by historical donor:\n\n');

[~, order] = sort(abs(donorImpact.Difference_GBq), ...
    'descend');

disp(donorImpact(order(1:min(15,height(donorImpact))),:));

%% Leave-one-year-out cross-validation

% For each historical donor, remove one annual observation,
% calculate EF from the remaining years, and reconstruct
% the withheld organic emissions using its electricity production.

CV = annualEF(ismember( ...
    annualEF.ReportingID, donorIDs),:);

n = height(CV);

CV.EF_weighted_CV = nan(n,1);
CV.EF_median_CV = nan(n,1);
CV.N_training_years = zeros(n,1);

for i = 1:n

    idx = CV.ReportingID == CV.ReportingID(i) ...
        & CV.Year ~= CV.Year(i);

    training = CV(idx,:);

    CV.N_training_years(i) = height(training);

    if isempty(training)
        continue
    end

    %% Electricity-weighted mean

    CV.EF_weighted_CV(i) = ...
        sum(training.Annual_org_GBq) ...
        / sum(training.Electricity_GWh);

    %% Median

    CV.EF_median_CV(i) = median(training.EF);

end

%% Calculate reconstructed annual emissions

CV.Pred_weighted_GBq = ...
    CV.EF_weighted_CV .* CV.Electricity_GWh;

CV.Pred_median_GBq = ...
    CV.EF_median_CV .* CV.Electricity_GWh;

%% Calculate prediction residuals

CV.Error_weighted_GBq = ...
    CV.Pred_weighted_GBq - CV.Annual_org_GBq;

CV.Error_median_GBq = ...
    CV.Pred_median_GBq - CV.Annual_org_GBq;

%% Retain valid cross-validation predictions

CV = CV(isfinite(CV.Error_weighted_GBq) ...
    & isfinite(CV.Error_median_GBq),:);

%% Summarize predictive performance

CV_typeSummary = summarizeCV(CV, {'ReactorType'});

CV_countrySummary = summarizeCV(CV, ...
    {'Country','ReactorType'});

CV_donorSummary = summarizeCV(CV, ...
    {'Country','Reactor','ReactorType','ReportingID'});

%% Identify better-performing method for each donor

CV_donorSummary.BetterMethod = ...
    repmat("equal", height(CV_donorSummary),1);

idx = CV_donorSummary.MAE_weighted_GBq ...
    < CV_donorSummary.MAE_median_GBq - 1e-10;

CV_donorSummary.BetterMethod(idx) = "weighted";

idx = CV_donorSummary.MAE_median_GBq ...
    < CV_donorSummary.MAE_weighted_GBq - 1e-10;

CV_donorSummary.BetterMethod(idx) = "median";

%% Overall cross-validation statistics

CV.Overall = repmat("All donors", height(CV),1);

CV_overall = summarizeCV(CV, {'Overall'});

fprintf('\nLeave-one-year-out cross-validation:\n\n');

disp(CV_overall);

fprintf('\nCross-validation by reactor type:\n\n');

disp(CV_typeSummary);

fprintf('\nCross-validation by country:\n\n');

disp(CV_countrySummary);

fprintf('\nCross-validation by donor entity:\n\n');

disp(CV_donorSummary);

fprintf('\nBetter-performing method by donor count:\n\n');

disp(groupsummary(CV_donorSummary, ...
    {'ReactorType','BetterMethod'}));

%% Save diagnostic results

save(fullfile(processedDir, ...
    'historical_EF_method_audit.mat'), ...
    'H', ...
    'donorComparison', ...
    'donorImpact', ...
    'typeSummary', ...
    'countrySummary', ...
    'methodSummary', ...
    'CV', ...
    'CV_overall', ...
    'CV_typeSummary', ...
    'CV_countrySummary', ...
    'CV_donorSummary');

fprintf('\nHistorical EF method audit saved.\n');

%% Local function: Summarize patch estimates

function S = summarizePatch(T, groupVars)

    [G, S] = findgroups(T(:,groupVars));

    S.N_reactor_years = ...
        splitapply(@numel, T.Year, G);

    S.Electricity_TWh = ...
        splitapply(@sum, ...
        T.Electricity_supplied_GWh, G) ./ 1000;

    S.Weighted_GBq = ...
        splitapply(@sum, T.Org_weighted_GBq, G);

    S.Median_GBq = ...
        splitapply(@sum, T.Org_median_GBq, G);

    S.Difference_GBq = ...
        S.Median_GBq - S.Weighted_GBq;

    S.Difference_pct = ...
        100 .* S.Difference_GBq ./ S.Weighted_GBq;

    S.Difference_pct(S.Weighted_GBq == 0) = NaN;

end

%% Local function: Summarize cross-validation

function S = summarizeCV(T, groupVars)

    [G, S] = findgroups(T(:,groupVars));

    S.N_years = splitapply(@numel, T.Year, G);

    %% Mean bias

    S.Bias_weighted_GBq = ...
        splitapply(@mean, T.Error_weighted_GBq, G);

    S.Bias_median_GBq = ...
        splitapply(@mean, T.Error_median_GBq, G);

    %% Mean absolute error

    S.MAE_weighted_GBq = ...
        splitapply(@mean, abs(T.Error_weighted_GBq), G);

    S.MAE_median_GBq = ...
        splitapply(@mean, abs(T.Error_median_GBq), G);

    %% Root mean squared error

    S.RMSE_weighted_GBq = sqrt( ...
        splitapply(@mean, T.Error_weighted_GBq.^2, G));

    S.RMSE_median_GBq = sqrt( ...
        splitapply(@mean, T.Error_median_GBq.^2, G));

    %% Cumulative observed emissions

    observed = splitapply(@sum, T.Annual_org_GBq, G);

    %% Cumulative relative bias

    S.RelativeBias_weighted_pct = ...
        100 .* splitapply(@sum, ...
        T.Error_weighted_GBq, G) ./ observed;

    S.RelativeBias_median_pct = ...
        100 .* splitapply(@sum, ...
        T.Error_median_GBq, G) ./ observed;

    %% Weighted absolute percentage error

    S.WAPE_weighted_pct = ...
        100 .* splitapply(@sum, ...
        abs(T.Error_weighted_GBq), G) ./ observed;

    S.WAPE_median_pct = ...
        100 .* splitapply(@sum, ...
        abs(T.Error_median_GBq), G) ./ observed;

    %% Percentage errors undefined for zero cumulative emissions

    idx = observed == 0;

    S.RelativeBias_weighted_pct(idx) = NaN;
    S.RelativeBias_median_pct(idx) = NaN;

    S.WAPE_weighted_pct(idx) = NaN;
    S.WAPE_median_pct(idx) = NaN;

end