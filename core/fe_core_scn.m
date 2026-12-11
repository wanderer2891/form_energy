function y = fe_core_scn(t, FE)
%FE_CORE_SCN  Scenario signals at time t [s]: dispatch, weather, faults.
sc = FE.scn;
y.t_h          = t/3600;
y.P_dispatch   = interp1(sc.t_bp, sc.P_bp, min(max(t, sc.t_bp(1)), sc.t_bp(end)));
% daily sine, minimum at 05:00, maximum at 17:00
y.T_amb        = sc.T_mean - sc.T_amp*cos(2*pi*(t/3600 - 5)/24);
y.RH           = sc.RH;
if t >= sc.t_fault
    y.blower_health = sc.health_fault;
else
    y.blower_health = 1;
end
end
