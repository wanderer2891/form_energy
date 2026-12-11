function [y, dx] = fe_core_therm(x, stk, air, el, cmd, scn, FE)
%FE_CORE_THERM  Three-node thermal model: stack, electrolyte loop, enclosure.
%
%   x = [T_stack; T_loop; T_encl] [K]
%   Stack heat (I*(E_tn - V)) goes to the circulating electrolyte
%   (effectiveness set by pump flow), then out through a dry cooler
%   (epsilon-NTU, fan speed sets air flow and UA), with immersion heaters
%   for cold weather. Evaporation and process air also cool the stack.
%   The *_net fields are the heat flows the Simscape variant injects with
%   controlled heat-flow sources (Q_s2e is a physical element there).
t = FE.therm;  c = FE.c;
Ts = x(1);  Tl = x(2);  Te = x(3);  Ta = scn.T_amb;

C_l = max(el.mdot_elec*FE.elec.cp, 1);
eps_int = 1 - exp(-t.UA_int/C_l);
Q_s2l = eps_int*C_l*(Ts - Tl);

u_fan = min(max(cmd.u_fan, 0), 1);
C_a  = max(u_fan*t.mdot_fan_max*c.cp_air, 1e-3);
Cmin = min(C_l, C_a);  Cmax = max(C_l, C_a);  Cr = Cmin/Cmax;
NTU  = t.UA_hx*sqrt(u_fan)/Cmin;
if abs(1 - Cr) < 1e-6
    eps_hx = NTU/(1 + NTU);
else
    eps_hx = (1 - exp(-NTU*(1 - Cr)))/(1 - Cr*exp(-NTU*(1 - Cr)));
end
Q_cool = eps_hx*Cmin*(Tl - Ta) + t.UA_nat*(Tl - Ta);
P_heat = min(max(cmd.u_heater, 0), 1)*t.P_heater_max;
Q_mk   = el.mdot_makeup*c.cp_w*(Tl - Ta);
Q_s2e  = t.UA_se*(Ts - Te);
Q_e2a  = t.UA_ea*(Te - Ta);

y.T_stack = Ts;
y.T_loop  = Tl;
y.T_encl  = Te;
y.Q_s2l   = Q_s2l;
y.Q_cooler = Q_cool;
y.Q_s2e   = Q_s2e;
y.Q_e2a   = Q_e2a;
y.P_fan   = t.P_fan_max*u_fan^3;
y.P_heater = P_heat;
y.Q_net_stack = stk.Q_heat - air.Q_evap - air.Q_air - Q_s2l;
y.Q_net_loop  = Q_s2l + P_heat - Q_cool - Q_mk;
y.Q_net_encl  = t.P_internal - Q_e2a;

dx = [(y.Q_net_stack - Q_s2e)/t.C_stack;
      y.Q_net_loop/t.C_loop;
      (y.Q_net_encl + Q_s2e)/t.C_encl];
end
