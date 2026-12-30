%% Description
% Master workflow for the nuclear 14CH4 emission inventory.
%
% Reproduce the complete 2010-2025 emission inventory from
% the original gaseous discharge and electricity datasets.
%
% Individual processing steps can be disabled by commenting
% out the corresponding runStep command.
%
% Disabled processing steps require their previously generated
% intermediate files to exist and remain consistent.
%
% This script automatically saves:
%   1. Command Window output, warnings and errors.
%   2. A snapshot of this master workflow script.
%   3. Individual processing times and total runtime.
%
% Log files are saved in:
%   output/logs/
%
% This script resides in the project root directory.
% All individual processing scripts reside in src/.

clc
clear
close all

project = currentProject;

runWorkflow(project.RootFolder);

%% Local function: Master workflow

function runWorkflow(rootDir)

    srcDir = fullfile(rootDir,'src');

    logDir = fullfile(rootDir,'output','logs');

    if ~isfolder(logDir)
        mkdir(logDir);
    end

    %% Initialize timestamped log

    timestamp = char(datetime('now', ...
        'Format','yyyyMMdd_HHmmss_SSS'));

    logFile = fullfile(logDir, ...
        ['inventory_run_' timestamp '.txt']);

    scriptSnapshot = fullfile(logDir, ...
        ['inventory_run_' timestamp '.m']);

    %% Save master script snapshot

    copyfile( ...
        fullfile(rootDir,'run_inventory.m'), ...
        scriptSnapshot);

    %% Start Command Window recording

    diary off
    diary(logFile);
    diary on

    % Automatically close diary when workflow exits,
    % including when an error occurs.

    diaryCleanup = onCleanup(@() diary('off'));

    %% Start workflow timer

    workflowTimer = tic;

    fprintf('\n========================================\n');
    fprintf('NUCLEAR 14CH4 INVENTORY WORKFLOW\n');
    fprintf('========================================\n');

    fprintf('Started        : %s\n',char(datetime('now')));
    fprintf('MATLAB version : %s\n',version);
    fprintf('Project root   : %s\n',rootDir);
    fprintf('Inventory      : 2010-2025\n');
    fprintf('Log file       : %s\n',logFile);

    try

        %% 0. Correct accidental double file extension

        oldFile = fullfile(srcDir, ...
            'audit_temporal_overlaps.m.m');

        newFile = fullfile(srcDir, ...
            'audit_temporal_overlaps.m');

        if isfile(oldFile) && ~isfile(newFile)

            movefile(oldFile,newFile);

            fprintf('\nCorrected filename:\n');
            fprintf('audit_temporal_overlaps.m.m\n');
            fprintf(' -> audit_temporal_overlaps.m\n');

        end

        %% 1. Import and inspect original datasets

        runStep(srcDir,'import_emissions.m');
        runStep(srcDir,'audit_organic_emissions.m');

        runStep(srcDir,'import_electricity.m');
        runStep(srcDir,'patch_electricity.m');

        % Optional reactor population diagnostic
        % runStep(srcDir,'count_reactors_in2020.m');

        %% 2. Match emission reporting entities to reactors

        runStep(srcDir,'match_reactors.m');
        runStep(srcDir,'match_reactors_group.m');
        runStep(srcDir,'match_reactors_manual.m');

        %% 3. Calculate historical and country ER

        runStep(srcDir,'audit_reactor_ER.m');
        runStep(srcDir,'audit_local_ER.m');

        % Optional diagnostic figure
        runStep(srcDir,'plot_local_ER.m');

        %% 4. Apply Slovenia ER correction

        runStep(srcDir,'patch_slovenia_ER.m');

        runStep(srcDir,'audit_reactor_ER_patched.m');
        runStep(srcDir,'audit_local_ER_patched.m');

        %% 5. Calculate global ER

        runStep(srcDir,'audit_global_ER.m');

        %% 6. Reconstruct missing organic emissions using ER

        runStep(srcDir,'patch_historical_ER.m');
        runStep(srcDir,'patch_country_ER.m');
        runStep(srcDir,'patch_global_er_with_calc_er.m');

        %% 7. Resolve remaining incomplete emission records

        runStep(srcDir,'audit_emissions_completeness.m');

        runStep(srcDir,'patch_zero_total.m');
        runStep(srcDir,'patch_inorganic_only.m');

        %% 8. Reconcile overlapping temporal resolutions

        runStep(srcDir,'audit_temporal_overlaps.m');
        runStep(srcDir,'reconcile_temporal_emissions.m');

        % Optional diagnostic figures
        runStep(srcDir,'plot_temporal_reconciliation.m');

        %% 9. Match annual emissions with electricity production

        runStep(srcDir,'audit_emission_electricity_pairs.m');
        runStep(srcDir,'patch_emission_electricity_pairs.m');

        %% 10. Calculate historical EF

        runStep(srcDir,'audit_reactor_EF.m');

        % Optional diagnostic figures
        runStep(srcDir,'plot_reactor_EF.m');

        %% 11. Identify missing reactor-year emissions

        runStep(srcDir,'audit_EF_patch_requirements.m');

        %% 12. Reconstruct emissions using historical EF

        runStep(srcDir,'audit_historical_EF_methods.m');
        runStep(srcDir,'patch_historical_EF.m');

        %% 13. Reconstruct emissions using country EF

        runStep(srcDir,'audit_country_EF.m');

        % Optional diagnostic figures
        runStep(srcDir,'plot_gaseous_EF_diagnostics.m');

        runStep(srcDir,'patch_country_EF.m');

        %% 14. Reconstruct remaining emissions using global EF

        runStep(srcDir,'audit_global_EF.m');
        runStep(srcDir,'patch_global_EF.m');

        %% 15. Merge historical inventory (2010-2023)

        runStep(srcDir,'merge_historical_inventory.m');

        %% 16. Audit spatial consistency and patch Pevek

        % Optional 1 x 1 degree spatial consistency audit
        runStep(srcDir,'audit_spatial_allocation.m');

        % Grid-independent coordinate correction
        runStep(srcDir,'patch_pevek_coordinates.m');

        %% 17. Historical inventory visualization and export

        runStep(srcDir,'plot_annual_emissions.m');

        % Optional historical Excel export
        % runStep(srcDir,'export_historical_inventory.m');

        %% 18. Recalculate effective historical EF

        runStep(srcDir,'audit_effective_historical_EF.m');

        %% 19. Forward projection for 2024-2025

        runStep(srcDir,'project_emissions_2024_2025.m');

        %% 20. Merge full inventory (2010-2025)

        runStep(srcDir,'merge_full_inventory.m');

        %% 21. Visualize full inventory

        runStep(srcDir,'plot_annual_emissions_2025.m');

        %% Workflow completed successfully

        fprintf('\n========================================\n');
        fprintf('WORKFLOW COMPLETED SUCCESSFULLY\n');
        fprintf('========================================\n');

        fprintf('Inventory period : 2010-2025\n');

        fprintf('Completed        : %s\n', ...
            char(datetime('now')));

        fprintf('Total runtime    : %.2f minutes\n', ...
            toc(workflowTimer)/60);

    catch ME

        %% Record workflow failure

        fprintf('\n========================================\n');
        fprintf('WORKFLOW FAILED\n');
        fprintf('========================================\n');

        fprintf('Stopped at    : %s\n', ...
            char(datetime('now')));

        fprintf('Elapsed time  : %.2f minutes\n', ...
            toc(workflowTimer)/60);

        fprintf('\nError report:\n\n');

        fprintf('%s\n',getReport(ME,'extended', ...
            'hyperlinks','off'));

        fprintf('\nLog saved to:\n%s\n',logFile);

        % Preserve the original MATLAB error.

        rethrow(ME);

    end

    %% Finalize workflow log

    fprintf('\nCommand Window log:\n%s\n',logFile);

    fprintf('\nMaster script snapshot:\n%s\n', ...
        scriptSnapshot);

    fprintf('\n========================================\n');

    diary off

end

%% Local function: Execute and time each processing step

function runStep(srcDir,scriptName)

    scriptPath = fullfile(srcDir,scriptName);

    assert(isfile(scriptPath), ...
        'Processing script not found: %s',scriptPath);

    fprintf('\n----------------------------------------\n');
    fprintf('Running: %s\n',scriptName);
    fprintf('Started: %s\n',char(datetime('now')));
    fprintf('----------------------------------------\n\n');

    stepTimer = tic;

    % Execute in a separate workspace so that clear commands
    % in processing scripts do not erase timing variables.

    executeScript(scriptPath);

    fprintf('\n----------------------------------------\n');
    fprintf('Completed: %s\n',scriptName);
    fprintf('Runtime  : %.2f seconds\n',toc(stepTimer));
    fprintf('----------------------------------------\n');

end

%% Local function: Isolated processing workspace

function executeScript(scriptPath)

    run(scriptPath);

end