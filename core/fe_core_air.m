function [y, dx] = fe_core_air(x, T_stack, stk, m_w, scn, cmd, FE)
%FE_CORE_AIR  Blower + cathode gas space (well-mixed) + humidity.
%
%   x = [mdot_air; x_O2; x_H2]  blower mass flow [kg/s] and outlet dry-basis
%   mole fractions. O2 is consumed on discharge and evolved on charge; H2
%   comes from hydrogen evolution and corrosion and must stay well below
%   the 4 % lower flammability limit. Outlet air leaves saturated over the
%   KOH solution (water activity a_w), which sets the evaporative water
%   loss and its latent heat.
a = FE.air;  c = FE.c;
mdot = max(x(1), 0);  xO2 = x(2);  xH2 = x(3);
n_in = mdot/c.M_air;
n_out = max(n_in - stk.n_O2 + stk.n_H2, 1e-6);
N_gas = c.p_atm*a.V_gas/(c.R*T_stack);

[~, ~, ~, a_w] = fe_elec_props(m_w, FE);
pw_in  = scn.RH*fe_psat(scn.T_amb);
pw_out = a_w*fe_psat(T_stack);
n_w_in  = n_in *pw_in /(c.p_atm - pw_in);
n_w_out = n_out*pw_out/(c.p_atm - pw_out);
m_evap  = (n_w_out - n_w_in)*c.M_w;              % kg/s (negative = condensation)

rho_air = c.p_atm*c.M_air/(c.R*scn.T_amb);
dp      = a.dp0 + a.dp_nom*(mdot/a.mdot_max)^2;
P_blow  = mdot*dp/(rho_air*a.eta) + a.P_idle;

y.mdot_air = mdot;
y.x_O2     = xO2;
y.x_H2     = xH2;
y.lambda   = min(n_in*c.x_O2_air/max(stk.n_O2, 1e-6), 99);
y.P_blower = P_blow;
y.m_evap   = m_evap;
y.Q_evap   = m_evap*c.h_fg;                        % W removed from stack
y.Q_air    = mdot*c.cp_air*(T_stack - scn.T_amb);  % W sensible, removed from stack
y.H2_LFL   = xH2/0.04;

mdot_cap = a.mdot_max*scn.blower_health;
mdot_cmd = min(max(cmd.mdot_air_cmd, 0), mdot_cap);
dx = [(mdot_cmd - x(1))/a.tau;
      (n_in*c.x_O2_air - stk.n_O2 - n_out*xO2)/N_gas;
      (stk.n_H2 - n_out*xH2)/N_gas];
end
