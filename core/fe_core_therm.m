function [y, dx] = fe_core_therm(x, stk, air, el, cmd, scn, FE)
%FE_CORE_THERM  Three-node thermal model: stack, electrolyte loop, enclosure.
%
%   [y, dx] = fe_core_therm(x, stk, air, el, cmd, scn, FE)
%
%   WHAT IT MODELS
%   Three lumped thermal masses ("nodes"), each at one uniform temperature:
%     node 1  Stack      20,000 cells plus the electrolyte inside them
%     node 2  Loop       external electrolyte: tank + piping + dry-cooler side
%     node 3  Enclosure  air and structure of the containers around the cells
%   Heat path in normal operation:
%     cell heat -> stack -> (pumped electrolyte) -> loop -> dry cooler -> ambient
%   with side paths: evaporation and process air cool the stack, the stack
%   walls leak to the enclosure, the enclosure leaks to ambient, heaters warm
%   the loop, and cold make-up water cools the loop.
%
%   INPUTS
%     x    [T_stack; T_loop; T_encl] node temperatures [K]
%     stk  StackBus  (uses Q_heat: cell heat [W], = N*I*(E_tn - V_cell))
%     air  AirBus    (uses Q_evap, Q_air: heat removed by the process air [W])
%     el   ElecBus   (uses mdot_elec: pumped electrolyte [kg/s],
%                         mdot_makeup: make-up water [kg/s])
%     cmd  CmdBus    (uses u_fan, u_heater: 0..1 controller commands)
%     scn  ScnBus    (uses T_amb: ambient temperature [K])
%     FE   parameter struct (FE.therm, FE.c, FE.elec)
%
%   OUTPUTS
%     y    ThermBus: node temperatures, every individual heat flow [W],
%          fan and heater electrical power [W], and the three NET heat flows
%          Q_net_stack / Q_net_loop / Q_net_encl (see below).
%     dx   d/dt [T_stack; T_loop; T_encl] [K/s] = (net heat into node)/C_node
%
%   HOW THE TWO MODEL VARIANTS USE IT
%   * Native variant: an Integrator integrates dx to get x. Uses y and dx.
%   * Simscape variant (Plant/Thermal/Simscape): Simscape Thermal Mass blocks
%     hold the temperatures. x comes from the Temperature Sensors (T_nodes).
%     dx is discarded ([y, ~] = ...) because Simscape does the integration.
%       - block "q"   takes y.Q_net_* and feeds them to the Controlled Heat
%                     Flow Rate Sources (Q_Ms, Q_Ml, Q_Me), one per mass.
%       - block "out" takes all of y and sends it out as ThermBus.
%     Both blocks call this same function with the same inputs, so they
%     always agree; they are split only because they feed different places.
%   * The stack-to-enclosure leak Q_s2e is NOT in the Q_net_* fields: in
%     Simscape it is a real Convective Heat Transfer block (UA_se) between
%     the Ms and Me masses. The native variant adds it explicitly in dx.
%
%   Sign convention: every Q_a2b is positive when heat flows from a to b.
t = FE.therm;  c = FE.c;
Ts = x(1);  Tl = x(2);  Te = x(3);  Ta = scn.T_amb;

% --- 1. Stack -> loop, carried by the pumped electrolyte -----------------
% The electrolyte enters the stack at T_loop, picks up heat, and returns.
% Treated as a heat exchanger with one side at constant T_stack (the stack
% is huge), so effectiveness = 1 - exp(-NTU), NTU = UA_int / C_l.
% C_l = mdot*cp is the electrolyte "capacity rate" [W/K]. More pump flow
% -> more heat carried, saturating at C_l*(Ts - Tl). Pump off -> almost no
% heat leaves the stack this way (floor of 1 W/K avoids divide by zero).
C_l = max(el.mdot_elec*FE.elec.cp, 1);
eps_int = 1 - exp(-t.UA_int/C_l);
Q_s2l = eps_int*C_l*(Ts - Tl);                     % W, stack -> loop

% --- 2. Loop -> ambient through the dry cooler (epsilon-NTU) -------------
% Cross-flow liquid-to-air exchanger. Fan speed u_fan (0..1) sets the air
% capacity rate C_a = mdot_air*cp_air and scales the conductance
% UA = UA_hx*sqrt(u_fan) (air-side film coefficient grows ~ sqrt(velocity)).
% epsilon = Q_actual / Q_max, with Q_max = Cmin*(T_hot_in - T_cold_in).
% Counter-flow epsilon formula; the Cr = 1 case uses its limit NTU/(1+NTU).
u_fan = min(max(cmd.u_fan, 0), 1);
C_a  = max(u_fan*t.mdot_fan_max*c.cp_air, 1e-3);   % W/K, air side
Cmin = min(C_l, C_a);  Cmax = max(C_l, C_a);  Cr = Cmin/Cmax;
NTU  = t.UA_hx*sqrt(u_fan)/Cmin;
if abs(1 - Cr) < 1e-6
    eps_hx = NTU/(1 + NTU);
else
    eps_hx = (1 - exp(-NTU*(1 - Cr)))/(1 - Cr*exp(-NTU*(1 - Cr)));
end
% Forced convection (fans) plus natural convection that remains with fans off.
Q_cool = eps_hx*Cmin*(Tl - Ta) + t.UA_nat*(Tl - Ta);   % W, loop -> ambient

% --- 3. Other heat flows --------------------------------------------------
P_heat = min(max(cmd.u_heater, 0), 1)*t.P_heater_max; % W, immersion heaters into the loop
Q_mk   = el.mdot_makeup*c.cp_w*(Tl - Ta);              % W, warming make-up water (enters at T_amb)
Q_s2e  = t.UA_se*(Ts - Te);                            % W, stack walls -> enclosure air
Q_e2a  = t.UA_ea*(Te - Ta);                            % W, enclosure -> ambient (insulated walls)

% --- 4. ThermBus outputs (for the controller, sensors, plots, PCS) -------
y.T_stack = Ts;
y.T_loop  = Tl;
y.T_encl  = Te;
y.Q_s2l   = Q_s2l;
y.Q_cooler = Q_cool;
y.Q_s2e   = Q_s2e;
y.Q_e2a   = Q_e2a;
y.P_fan   = t.P_fan_max*u_fan^3;    % W electrical, fan affinity law (power ~ speed^3)
y.P_heater = P_heat;                % W electrical, billed as auxiliary load in the PCS

% --- 5. Net heat into each node, EXCLUDING Q_s2e --------------------------
% These are what the Simscape variant injects with its heat-flow sources.
% Stack:  + cell heat  - evaporation latent heat  - process air sensible
%         heat  - heat carried to the loop
y.Q_net_stack = stk.Q_heat - air.Q_evap - air.Q_air - Q_s2l;
% Loop:   + heat from stack  + heaters  - dry cooler  - make-up water
y.Q_net_loop  = Q_s2l + P_heat - Q_cool - Q_mk;
% Enclosure: + electronics heat  - wall loss to ambient
y.Q_net_encl  = t.P_internal - Q_e2a;

% --- 6. Energy balance of each node: C * dT/dt = net heat in --------------
% (Native variant only. Here Q_s2e is added back in: out of the stack,
% into the enclosure.)
dx = [(y.Q_net_stack - Q_s2e)/t.C_stack;
      y.Q_net_loop/t.C_loop;
      (y.Q_net_encl + Q_s2e)/t.C_encl];
end
