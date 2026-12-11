function T = fe_verify_variants(scenario)
%FE_VERIFY_VARIANTS  Check every built model variant against the reference solver.
%
%   T = fe_verify_variants()          'short' scenario (14 h)
%   T = fe_verify_variants('nominal')
%
%   Runs fe_reference_sim (pure MATLAB, same core functions), then the
%   Simulink model with (1) native stack + native thermal and, if built,
%   (2) Simscape stack + Simscape thermal, and compares key signals.
%   Because both Simscape networks are wired by fe_ss_ports, a flipped
%   port would show up here as a sign error, not as a silent bias.
if nargin < 1, scenario = 'short'; end
fe_setup;
FE = fe_params(scenario);
Rref = fe_reference_sim(FE);
mdl = 'FormEnergyPlant';
if ~bdIsLoaded(mdl)
    f = fullfile(fileparts(mfilename('fullpath')), 'models', [mdl '.slx']);
    if exist(f, 'file'), load_system(f); else, fe_build_model('Scenario', scenario); end
end
assignin('base', 'FE', FE);  fe_define_buses(FE);
built = get_param([mdl '/Plant/Stack'], 'UserData');
vars = 1;
if iscell(built) && any(strcmp(built, 'Simscape')), vars = [1 2]; end
sig = {'stack','V_cell',0.005; 'stack','SOC',0.002; 'therm','T_stack',0.2; ...
       'pcs','P_grid',0.01*FE.plant.P_dis_rated; 'air','x_O2',0.003};
T = table();
for v = vars
    assignin('base', 'FE_VAR_STACK', v);  assignin('base', 'FE_VAR_THERM', v);
    out = sim(mdl, 'StopTime', num2str(FE.sim.t_end));
    R = fe_collect(out);
    for k = 1:size(sig,1)
        a = interp1(R.t, R.(sig{k,1}).(sig{k,2}), Rref.t, 'linear', 'extrap');
        b = Rref.(sig{k,1}).(sig{k,2});
        e = max(abs(a - b));
        T = [T; table(v, string(sig{k,2}), e, sig{k,3}, e <= sig{k,3}, ...
             'VariableNames', {'variant','signal','max_abs_err','tol','pass'})]; %#ok<AGROW>
    end
end
disp(T);
end
