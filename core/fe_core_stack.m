function [y, dx] = fe_core_stack(x, I, T, xO2, m_w, FE)
%FE_CORE_STACK  Cell-stack reduced-order model (average cell, scaled).
%
%   x  = [SOC; V_rc]      states (fraction of reversible iron as Fe; RC volt)
%   I  = string current [A], + discharge (the same current flows in every cell)
%   T  = stack temperature [K];  xO2 = cathode O2 mole fraction;  m_w = water [kg]
%
%   Side reactions: hydrogen evolution on charge (coulombic efficiency
%   eta_c), iron self-discharge by corrosion. Gas and water rates are plant
%   totals in mol/s, heat in W. Field order defines the StackBus.
s = FE.stack;  F = FE.c.F;  N = FE.plant.N_cells;
SOC = x(1);  V_rc = x(2);
[~, ~, c_KOH] = fe_elec_props(m_w, FE);
[E_eff, R0, R1, C1, E_ocv, eta_act, eta_conc] = fe_core_stack_ecm(SOC, I, T, xO2, c_KOH, FE);
V_cell = E_eff - I*R0 - V_rc;

arr_sd = exp(-s.Ea_sd/FE.c.R*(1/max(T,230) - 1/s.T_ref));
I_sd   = s.ksd0*arr_sd*max(SOC,0)*s.Q_C;        % A-equivalent corrosion current
if I < 0
    eta_c = min(max(s.etac0 - s.etac_T*(T - s.T_ref) - s.her_k*exp((SOC - 1)/s.her_w), 0.05), 1);
    I_fe  = eta_c*I;                             % part of charge current that reduces iron
    n_H2O_cell = -I/F*(0.5 - eta_c);             % OER returns water, HER consumes it
    n_H2_cell  = (1 - eta_c)*(-I)/(2*F);
else
    eta_c = 1;
    I_fe  = I;
    n_H2O_cell = I/(2*F);                        % 2Fe + O2 + 2H2O -> 2Fe(OH)2
    n_H2_cell  = 0;
end
n_H2O_cell = n_H2O_cell + I_sd/F;                % corrosion consumes 2 H2O per Fe
n_H2_cell  = n_H2_cell  + I_sd/(2*F);

y.SOC      = SOC;
y.V_cell   = V_cell;
y.V_string = V_cell*FE.plant.N_series;
y.I_cell   = I;
y.i_mAcm2  = I/s.A/10;
y.E_ocv    = E_ocv;
y.eta_act  = eta_act;
y.eta_conc = eta_conc;
y.eta_ohm  = I*R0;
y.V_rc     = V_rc;
y.eta_c    = eta_c;
y.Q_heat   = N*I*(s.E_tn - V_cell);              % W, total heat (irreversible + entropic)
y.n_O2     = N*I/(4*F);                          % mol/s consumed (+) / evolved (-)
y.n_H2     = N*n_H2_cell;                        % mol/s produced
y.n_H2O    = N*n_H2O_cell;                       % mol/s consumed
y.P_cells  = N*I*V_cell;                         % W DC at the cells

dx = [-(I_fe + I_sd)/s.Q_C;
      I/C1 - V_rc/(R1*C1)];
end
