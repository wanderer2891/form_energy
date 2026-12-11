function fe_configure_realtime(mdl, Ts)
%FE_CONFIGURE_REALTIME  Fixed-step settings for real-time / C code generation (deck step 4).
%
%   fe_configure_realtime('FormEnergyPlant', 1)
%
%   Fixed-step implicit solver (ode14x) for the stiff fast lags, Simscape
%   local solver (backward Euler, fixed cost) on every network, ERT target.
%   The controller already runs at FE.ctrl.Ts. Check the timing budget on
%   the target before trusting a step size; 1 s keeps the 2 s current
%   and sensor lags stable with ode14x.
if nargin < 2, Ts = 1; end
set_param(mdl, 'SolverType', 'Fixed-step', 'Solver', 'ode14x', 'FixedStep', num2str(Ts), ...
          'SolverJacobianMethodControl', 'auto');
sc = find_system(mdl, 'LookUnderMasks', 'all', 'FollowLinks', 'on', ...
                 'Variants', 'AllVariants', 'ReferenceBlock', 'nesl_utility/Solver Configuration');
for i = 1:numel(sc)
    set_param(sc{i}, 'UseLocalSolver', 'on', 'LocalSolverChoice', 'NE_BACKWARD_EULER_ADVANCER', ...
              'LocalSolverSampleTime', num2str(Ts), 'DoFixedCost', 'on');
end
try
    set_param(mdl, 'SystemTargetFile', 'ert.tlc');
catch err
    warning('fe_configure_realtime:ert', 'ERT target not set (%s).', err.message);
end
fprintf('%s: fixed-step %g s, %d Simscape network(s) on local solver.\n', mdl, Ts, numel(sc));
end
