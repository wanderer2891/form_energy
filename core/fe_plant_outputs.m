function [stk, pcs, air, el, th, dx] = fe_plant_outputs(X, cmd, scn, FE)
%FE_PLANT_OUTPUTS  Whole plant in one call (reference solver, tests).
%   X struct with fields stack, pcs, air, elec, therm (state vectors).
%   Evaluation order is the same as the Simulink wiring:
%   stack -> air -> elec -> therm -> pcs, so there is no algebraic loop.
[stk, dx.stack] = fe_core_stack(X.stack, X.pcs(1), X.therm(1), X.air(2), X.elec(1), FE);
[air, dx.air]   = fe_core_air(X.air, X.therm(1), stk, X.elec(1), scn, cmd, FE);
[el,  dx.elec]  = fe_core_elec(X.elec, stk, air, cmd, FE);
[th,  dx.therm] = fe_core_therm(X.therm, stk, air, el, cmd, scn, FE);
P_aux = air.P_blower + el.P_pump + th.P_fan + th.P_heater + FE.pcs.P_ctrl;
[pcs, dx.pcs]   = fe_core_pcs(X.pcs, stk, P_aux, cmd, FE);
end
