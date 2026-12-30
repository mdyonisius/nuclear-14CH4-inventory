%% Description
% Calculate country-specific organic radiocarbon emission ratios (ER)
% and characterize their temporal and between-reactor variability.
%
% This script uses the annual reactor-specific emission ratios
% previously calculated in audit_reactor_ER.m. The four target
% reactor types are PWR, BWR, VVER, and HWGCR.
%
% Methodology:
%   1. Group valid annual ER observations by country and reactor type.
%   2. Calculate country-specific mean ER, giving each reporting
%      entity equal statistical weight.
%   3. Partition the observed variance into within-reactor
%      (interannual) and between-reactor components.
%   4. Screen individual annual ER observations for anomalous values
%      relative to historical reactor-specific emission ratios.
%   5. Where sufficient reactor-specific observations are unavailable,
%      compare against other entities of the same reactor type
%      within the same country.
%   6. Flag potentially reversed organic and inorganic emissions
%      by examining whether 1 - ER agrees better with the reference.
%
% Input:
%   data/processed/reactor_ER.mat
%
% Output:
%   data/processed/local_ER.mat
%
%   countryER : Country-specific ER and variance statistics.
%   flaggedER : Annual observations requiring manual review.
%
% Units:
%   ER and standard deviation : Dimensionless.
%   Variance                  : Dimensionless squared.
%
% Assumptions:
%   Each reporting entity receives equal statistical weight.
%   Population-normalized empirical variances are used to obtain
%   an exact within- and between-entity variance decomposition.
%   Grouped reactor reporting entities remain grouped.
%   Only original annual emission records are considered.
%   USA data are retained for country-specific ER estimation.
%
% Limitations:
%   Between-reactor variance cannot be independently constrained
%   for countries with only one reporting entity.
%   Empirical variance is not equivalent to measurement uncertainty.
%   Prescribed emission ratios, particularly in the USA, may
%   underestimate actual physical variability.
%   Anomalous ratios may reflect genuine changes in reactor
%   operation, shutdown, or decommissioning activities.
%   Flagged values are not automatically corrected or excluded.
%   No global ER or emission factors are calculated.
%
% Dependencies:
%   audit_reactor_ER.m

clc
clear
close all

%% Load reactor-specific emission ratios

project = currentProject;

processedDir = fullfile(project.RootFolder, ...
    'data', 'processed');

load(fullfile(processedDir, 'reactor_ER.mat'));

%% Select valid annual emission ratios

T = annualER(isfinite(annualER.ER), :);

%% Group by country and reactor type

[G, countryER] = findgroups(T(:, ...
    {'Country','ReactorType'}));

n = height(countryER);

%% Initialize country-specific statistics

countryER.N_entities = zeros(n,1);
countryER.N_validER = zeros(n,1);
countryER.N_withVariance = zeros(n,1);

countryER.ER_mean = nan(n,1);

countryER.ER_within_var = nan(n,1);
countryER.ER_between_var = nan(n,1);
countryER.ER_total_var = nan(n,1);

countryER.ER_within_std = nan(n,1);
countryER.ER_between_std = nan(n,1);
countryER.ER_total_std = nan(n,1);

countryER.ER_min = nan(n,1);
countryER.ER_max = nan(n,1);

%% Calculate country-specific emission ratio statistics

for i = 1:n

    S = T(G == i, :);

    % Identify independent reporting entities.

    g = findgroups(S.ReportingID);

    % Calculate statistics for each reporting entity.
    % Population-normalized variance is used here.

    entityMean = splitapply(@mean, S.ER, g);

    entityVar = splitapply(@(x) var(x,1), S.ER, g);

    entityN = splitapply(@numel, S.ER, g);

    %% Bookkeeping

    countryER.N_entities(i) = numel(entityMean);

    countryER.N_validER(i) = height(S);

    countryER.N_withVariance(i) = sum(entityN >= 2);

    %% Country-specific mean ER

    countryER.ER_mean(i) = mean(entityMean);

    %% Within-reactor variance

    withinVar = mean(entityVar);

    %% Between-reactor variance

    betweenVar = var(entityMean,1);

    %% Total empirical variance

    totalVar = withinVar + betweenVar;

    %% Store variance components

    countryER.ER_within_var(i) = withinVar;
    countryER.ER_total_var(i) = totalVar;

    countryER.ER_within_std(i) = sqrt(withinVar);
    countryER.ER_total_std(i) = sqrt(totalVar);

    % Between-reactor variability cannot be assessed
    % when only one reporting entity is available.

    if numel(entityMean) >= 2

        countryER.ER_between_var(i) = betweenVar;

        countryER.ER_between_std(i) = sqrt(betweenVar);

    end

    %% Store range of observed annual emission ratios

    countryER.ER_min(i) = min(S.ER);
    countryER.ER_max(i) = max(S.ER);

end

%% Display country-specific emission ratio statistics

disp(countryER(:, {'Country','ReactorType', ...
    'N_entities','N_validER','ER_mean', ...
    'ER_within_std','ER_between_std','ER_total_std'}));

%% Define preliminary anomaly screening thresholds

% These thresholds are diagnostic and can be adjusted.
%
% minDeviation:
%   Minimum absolute difference between observed and reference ER.
%
% minFlipImprovement:
%   Minimum reduction in absolute deviation if organic and
%   inorganic emission values were hypothetically reversed.

minDeviation = 0.25;

minFlipImprovement = 0.20;

%% Initialize annual ER quality control table

review = T;

n = height(review);

review.ReferenceER = nan(n,1);
review.ReferenceType = strings(n,1);

review.Deviation = nan(n,1);
review.FlippedER = 1 - review.ER;
review.FlipImprovement = nan(n,1);

review.NeedsReview = false(n,1);
review.PossibleSwap = false(n,1);

%% Screen individual annual emission ratios

for i = 1:n

    %% Obtain historical reactor-specific reference

    % Exclude the observation being evaluated to avoid
    % incorporating a potential outlier into its own reference.

    idx = T.ReportingID == review.ReportingID(i) ...
        & T.Year ~= review.Year(i);

    historicalER = T.ER(idx);

    if numel(historicalER) >= 2

        referenceER = median(historicalER);

        referenceType = "reactor";

    else

        %% Obtain country-specific peer reference

        % Exclude the reporting entity being evaluated.

        idx = reactorER.Country == review.Country(i) ...
            & reactorER.ReactorType == review.ReactorType(i) ...
            & reactorER.ReportingID ~= review.ReportingID(i) ...
            & isfinite(reactorER.ER_mean);

        peerER = reactorER.ER_mean(idx);

        if numel(peerER) >= 2

            referenceER = median(peerER);

            referenceType = "country";

        else

            % Insufficient independent reference information.

            continue

        end

    end

    %% Calculate deviation from reference ER

    deviation = abs(review.ER(i) - referenceER);

    flippedDeviation = abs(review.FlippedER(i) ...
        - referenceER);

    flipImprovement = deviation - flippedDeviation;

    %% Store diagnostic results

    review.ReferenceER(i) = referenceER;

    review.ReferenceType(i) = referenceType;

    review.Deviation(i) = deviation;

    review.FlipImprovement(i) = flipImprovement;

    %% Flag anomalous emission ratios

    review.NeedsReview(i) = deviation >= minDeviation;

    %% Flag potential organic/inorganic reversal

    review.PossibleSwap(i) = ...
        review.NeedsReview(i) ...
        & flipImprovement >= minFlipImprovement;

end

%% Extract flagged annual records

flaggedER = review(review.NeedsReview, :);

flaggedER = sortrows(flaggedER, ...
    {'Country','Reactor','Year'});

%% Summarize quality control results

fprintf('\nCountry-specific ER summary:\n\n');

fprintf('Country-reactor type combinations : %d\n', ...
    height(countryER));

fprintf('Valid annual ER observations      : %d\n', ...
    height(T));

fprintf('Annual records flagged            : %d\n', ...
    height(flaggedER));

fprintf('Potential org/inorg reversals     : %d\n', ...
    sum(flaggedER.PossibleSwap));

%% Display potentially reversed organic/inorganic emissions

disp(flaggedER(flaggedER.PossibleSwap, ...
    {'Country','Reactor','Year','ER', ...
    'ReferenceER','FlippedER','FlipImprovement'}));

%% Save country-specific ER statistics

save(fullfile(processedDir, 'local_ER.mat'), ...
    'countryER', 'flaggedER');