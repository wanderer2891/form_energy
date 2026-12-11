function [R, rep] = fe_run(scenario, varargin)
%FE_RUN  Run a scenario, plot the results, check the requirements.
%
%   R = fe_run()                       nominal, Simulink model
%   R = fe_run('hot')
%   R = fe_run('nominal', 'Engine','reference')   no Simulink (also runs in Octave)
%   R = fe_run('cold', 'Rebuild',true, 'Simscape','off')
%
%   Options
%     'Engine'   'simulink' (default) | 'reference'
%     'Simscape' 'auto' | 'on' | 'off'   which variants to use (Simulink engine)
%     'Rebuild'  rebuild the model even if models/FormEnergyPlant.slx exists
%     'Plot'     true
%   Scenarios: nominal, hot, cold, blower_fault, short (14 h smoke test)
%
%   R has the same layout for both engines: R.t [s] and R.<group>.<signal>
%   with groups scn, cmd, meas, stack, air, elec, therm, pcs.
if nargin < 1 || isempty(scenario), scenario = 'nominal'; end
o = struct('Engine','simulink', 'Simscape','auto', 'Rebuild',false, 'Plot',true);
for i = 1:2:numel(varargin), o.(varargin{i}) = varargin{i+1}; end
fe_setup;
FE = fe_params(scenario);

switch lower(o.Engine)
    case 'reference'
        tic;  R = fe_reference_sim(FE);  el = toc;
    case 'simulink'
        root = fileparts(mfilename('fullpath'));
        mdl = 'FormEnergyPlant';
        f = fullfile(root, 'models', [mdl '.slx']);
        if o.Rebuild || ~exist(f, 'file')
            fe_build_model('Scenario', scenario, 'Simscape', o.Simscape);
        else
            load_system(f);
            assignin('base', 'FE', FE);
            fe_define_buses(FE);
            hasSS = ~strcmpi(o.Simscape,'off') && license('test','Simscape') && ~isempty(which('fl_lib'));
            assignin('base', 'FE_VAR_STACK', 1 + hasSS);
            assignin('base', 'FE_VAR_THERM', 1 + hasSS);
        end
        assignin('base', 'FE', FE);
        tic;  out = sim(mdl, 'StopTime', num2str(FE.sim.t_end));  el = toc;
        R = fe_collect(out);
    otherwise
        error('fe_run:engine', 'Engine must be simulink or reference.');
end
fprintf('%s: %.0f h simulated in %.1f s (%s engine)\n', scenario, FE.sim.t_end/3600, el, o.Engine);
if o.Plot, fe_plot_results(R, FE, sprintf('%s (%s)', scenario, o.Engine)); end
rep = fe_check_requirements(R, FE);
end
