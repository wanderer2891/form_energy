function [cmd, cs] = fe_ctrl_step(cs, m, scn, FE)
%FE_CTRL_STEP  Supervisory plant controller, one sample (Ts = FE.ctrl.Ts).
%
%   m   MeasBus (sensor values), scn  ScnBus (dispatch request, ambient)
%   cmd CmdBus. Written as a plain function with explicit state so it runs
%   the same in a MATLAB Function block, in the reference solver and, later,
%   as Stateflow or generated C.
%
%   1 Mode and power: follow the grid dispatch request, derated near SOC,
%     cell-voltage, temperature, cathode-O2 and (charge) exhaust-H2 limits; feed-forward of the
%     converter losses and auxiliary load plus a PI trim on grid power
%     (REQ-P-03).
%   2 Air: O2 stoichiometry on discharge (REQ-A-02), H2 dilution on charge.
%   3 Thermal: dry-cooler fan PI on stack temperature, pump flow scheduled
%     with cooling demand, heater with hysteresis (REQ-T-01).
%   4 Electrolyte: SOC-compensated water make-up with hysteresis.
k = FE.ctrl;  c = FE.c;  Ts = k.Ts;
N = FE.plant.N_cells;

%% 1 Mode and power
P_req = scn.P_dispatch;
d_T  = ramp(m.T_stack, k.T_min, k.T_lo)*ramp(-m.T_stack, -k.T_max, -k.T_hi);
if P_req > 1e3
    der = ramp(m.SOC, k.SOC_min, k.SOC_lo)*ramp(m.V_cell, k.V_min, k.V_lo) ...
        * d_T*ramp(m.x_O2, k.x_O2_cut, k.x_O2_min);
    P_lim = FE.plant.P_dis_rated;
elseif P_req < -1e3
    der = ramp(-m.SOC, -k.SOC_max, -k.SOC_hi)*ramp(-m.V_cell, -k.V_max, -k.V_hi)*d_T ...
        * ramp(-m.x_H2, -k.x_H2_cut, -k.x_H2_max);   % less charge current = less H2
    P_lim = FE.plant.P_ch_rated;
else
    der = 0;
    P_lim = 0;
end
P_target = min(max(P_req, -P_lim), P_lim)*der;
if abs(P_target) > 1e3
    if P_target > 0, opmode = 1; else, opmode = 2; end
else
    opmode = 0;
end
if opmode ~= cs.mode
    cs.int_P = 0;               % bumpless: restart trim on mode change
end

if opmode == 0
    P_dc_cmd = 0;
    cs.int_P = 0;
else
    % feed-forward: P_dc - loss(P_dc) = P_target + P_aux (two fixed-point passes)
    P_ac = P_target + m.P_aux;
    P_dc = P_ac;
    for it = 1:3
        P_dc = P_ac + FE.pcs.P_loss0 + FE.pcs.k1*abs(P_dc) + FE.pcs.k2*P_dc^2;
    end
    e_P = P_target - m.P_grid;
    cs.int_P = min(max(cs.int_P + k.Ki_P*e_P*Ts, -0.1*P_lim), 0.1*P_lim);
    P_dc_cmd = P_dc + k.Kp_P*e_P + cs.int_P;
end

%% 2 Air
I = m.I_string;
n_O2 = N*max(I, 0)/(4*c.F);
mdot_O2 = k.lambda*n_O2/c.x_O2_air*c.M_air;
if m.x_O2 < k.x_O2_min + 0.02 && opmode == 1
    mdot_O2 = mdot_O2*(1 + 10*(k.x_O2_min + 0.02 - m.x_O2));
end
% H2 sources: up to 20 % HER on charge + iron corrosion (self-discharge)
I_sd_est = FE.stack.ksd0*m.SOC*FE.stack.Q_C*exp(-FE.stack.Ea_sd/c.R*(1/m.T_stack - 1/FE.stack.T_ref));
n_H2_est = N*(max(-I, 0)*0.2 + I_sd_est)/(2*c.F);
mdot_H2 = n_H2_est/k.x_H2_max*c.M_air*(1 + 5*max(m.x_H2/k.x_H2_max - 0.8, 0));
mdot_air_cmd = max([k.mdot_air_min, mdot_O2, mdot_H2]);

%% 3 Thermal
e_T = m.T_stack - k.T_set;
u_unsat = k.Kp_fan*e_T + cs.int_fan + k.Ki_fan*e_T*Ts;
if (u_unsat < 1 || e_T < 0) && (u_unsat > 0 || e_T > 0)   % clamping anti-windup
    cs.int_fan = cs.int_fan + k.Ki_fan*e_T*Ts;
end
cs.int_fan = min(max(cs.int_fan, 0), 1);
u_fan = min(max(k.Kp_fan*e_T + cs.int_fan, 0), 1);

if m.T_stack < k.T_heat_on
    cs.heater = 1;
elseif m.T_stack > k.T_heat_off
    cs.heater = 0;
end
if cs.heater > 0.5
    u_fan = 0;  cs.int_fan = 0;
end
% heater stages switch in over k.t_heat_ramp so the 500 kW step does not upset grid power
cs.u_heat = min(max(cs.u_heat + sign(cs.heater - cs.u_heat)*Ts/k.t_heat_ramp, 0), 1);
if abs(cs.u_heat - cs.heater) < Ts/k.t_heat_ramp, cs.u_heat = cs.heater; end
if opmode == 0 && cs.heater < 0.5
    u_pump = max(k.u_pump_idle, u_fan);
else
    u_pump = max(k.u_pump_min, u_fan);
end

%% 4 Electrolyte make-up water (target follows SOC: discharge stores water in Fe(OH)2)
m_w_target = FE.elec.m_w_full - (1 - m.SOC)*FE.elec.dm_w_dSOC;
if m.m_w < m_w_target - k.mw_band
    cs.makeup = 1;
elseif m.m_w > m_w_target
    cs.makeup = 0;
end

cs.mode = opmode;
cmd.P_dc_cmd     = P_dc_cmd;
cmd.P_grid_target = P_target;
cmd.mdot_air_cmd = mdot_air_cmd;
cmd.u_pump       = u_pump;
cmd.u_fan        = u_fan;
cmd.u_heater     = cs.u_heat;
cmd.valve_makeup = cs.makeup;
cmd.mode         = opmode;
cmd.derate       = der;
end

function r = ramp(x, a, b)
%RAMP  0 at x <= a, 1 at x >= b, linear between.
r = min(max((x - a)/(b - a), 0), 1);
end
