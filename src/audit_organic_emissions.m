%% Description
% Audit the availability of quantified organic 14C emissions by
% reactor type for the study period beginning in 2010.
%
% Distinguish between positive, zero, and missing organic 14C
% emissions to identify reactor types relevant to the development
% of the nuclear 14CH4 emission inventory.
%
% Target reactor types: PWR, BWR, VVER, and HWGCR.
%
% This script is diagnostic only and does not modify the processed
% emission data or perform emission estimation.
%
% Input: data/processed/gaseous_emissions.mat

clc
clear
close all

%% Load processed data

project = currentProject;

load(fullfile(project.RootFolder, 'data', 'processed', ...
    'gaseous_emissions.mat'));

%% Select records with reported organic 14C

T = emissions(emissions.Year >= 2010, :);

org = T(~isnan(T.C14_org_GBq), :);

%% Summarize by reactor type

types = unique(org.ReactorType);

for i = 1:numel(types)

    idx = org.ReactorType == types(i);

    fprintf('%-15s: %4d reported, %4d positive, %4d zero\n', ...
        types(i), sum(idx), ...
        sum(org.C14_org_GBq(idx) > 0), ...
        sum(org.C14_org_GBq(idx) == 0));

end

%% Identify nonzero organic emissions outside PWR, BWR, VVER, and HWGCR

targetTypes = ["PWR", "BWR", "VVER", "HWGCR"];

exceptions = org(~ismember(org.ReactorType, targetTypes) ...
    & org.C14_org_GBq > 0, :);

disp(exceptions)