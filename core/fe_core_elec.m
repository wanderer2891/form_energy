function [y, dx] = fe_core_elec(x, stk, air, cmd, FE)
%FE_CORE_ELEC  Electrolyte inventory, concentration, tank level and pump.
%
%   x = [m_w; Vdot]  water mass [kg] and pump flow [m3/s].
%   Discharge stores water in Fe(OH)2 (the tank drains, KOH concentrates);
%   charge gives it back. Hydrogen evolution, corrosion and evaporation are
%   real losses, replaced by the make-up water valve.
e = FE.elec;
m_w = x(1);  Vdot = max(x(2), 0);
[w, rho, c, a_w, V_elec] = fe_elec_props(m_w, FE);
V_tank = V_elec - e.V_cells;
dp     = e.dp_nom*(Vdot/e.Vdot_max)^2;
mdot_mk = min(max(cmd.valve_makeup, 0), 1)*e.mdot_makeup;
m_cons  = stk.n_H2O*FE.c.M_w + air.m_evap;

y.m_w      = m_w;
y.w_KOH    = w;
y.c_KOH    = c;
y.a_w      = a_w;
y.rho      = rho;
y.V_tank   = V_tank;
y.level    = V_tank/e.A_tank;
y.Vdot     = Vdot;
y.mdot_elec = rho*Vdot;
y.P_pump   = Vdot*dp/e.eta_pump;
y.mdot_makeup = mdot_mk;
y.m_cons   = m_cons;

Vdot_cmd = min(max(cmd.u_pump, 0), 1)*e.Vdot_max;
dx = [mdot_mk - m_cons;
      (Vdot_cmd - x(2))/e.tau_pump];
end
