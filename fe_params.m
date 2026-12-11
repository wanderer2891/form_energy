function FE = fe_params(scenario)
%FE_PARAMS  Parameter set for the iron-air multi-day storage plant model.
%
%   FE = fe_params()            nominal 10-day scenario
%   FE = fe_params('hot')       hot-day ambient
%   FE = fe_params('cold')      cold-soak ambient
%   FE = fe_params('blower_fault')  blower loses 65% capacity at t = 40 h
%
%   One struct, numeric fields only, so it can be passed as a non-tunable
%   parameter to MATLAB Function blocks and to code generation. SI units
%   everywhere, temperatures in kelvin. Sign convention: positive current
%   and positive power mean DISCHARGE (energy to the grid).
%
%   The values are engineering estimates for a generic aqueous iron-air
%   system built from public chemistry data (Fe/Fe(OH)2 anode, alkaline
%   air cathode, ~30 wt% KOH). They are NOT Form Energy data. Every value
%   marked [CAL] is a candidate for Step 2 calibration against test data.
%
%   Plant: 1.5 MW / 150 MWh (100 h) power block, 3 MW charge.

if nargin < 1 || isempty(scenario), scenario = 'nominal'; end

%% Physical constants
FE.c.F    = 96485.33;     % C/mol
FE.c.R    = 8.314462;     % J/mol/K
FE.c.M_air = 0.028965;    % kg/mol
FE.c.M_w  = 0.018015;     % kg/mol water
FE.c.M_KOH = 0.056106;    % kg/mol
FE.c.x_O2_air = 0.2095;   % mole fraction O2 in dry air
FE.c.p_atm = 101325;      % Pa
FE.c.cp_air = 1006;       % J/kg/K
FE.c.cp_w  = 4180;        % J/kg/K liquid water
FE.c.h_fg  = 2.43e6;      % J/kg latent heat of water at ~30 C
FE.c.T0C   = 273.15;      % K

%% Plant topology (cells -> strings -> power block)
FE.plant.N_series = 800;      % cells in series per string
FE.plant.N_par    = 25;       % parallel strings
FE.plant.N_cells  = FE.plant.N_series * FE.plant.N_par;   % 20,000 cells
FE.plant.P_dis_rated = 1.5e6; % W at grid, discharge
FE.plant.P_ch_rated  = 3.0e6; % W at grid, charge
FE.plant.E_rated     = 150e6 * 3600; % J (150 MWh)

%% Cell stack (per average cell) -- reduced-order electrochemical model
s.A        = 2.0;        % m2 active (geometric) area per cell, meter-scale double-sided
s.Q_Ah     = 9500;       % Ah reversible iron capacity per cell [CAL]
s.Q_C      = s.Q_Ah*3600;
s.T_ref    = 298.15;     % K
% Open-circuit voltage: Fe/Fe(OH)2 vs O2/OH-, theoretical 1.29 V at 25 C
s.E0       = 1.28;       % V plateau OCV at T_ref, air [CAL]
s.dEdT     = -0.59e-3;   % V/K, from dS of 2Fe + O2 + 2H2O -> 2Fe(OH)2
s.E_tn     = 1.47;       % V thermoneutral voltage (dH/nF), used for heat
s.ocv_soc  = [0    0.01  0.03  0.06  0.10  0.20  0.50  0.80  0.90  0.95  0.98  1.00];
s.ocv_dE   = [-0.30 -0.14 -0.06 -0.025 -0.012 -0.005 0 0.004 0.008 0.015 0.035 0.080]; % V [CAL]
% Kinetics, Butler-Volmer in asinh form, exchange currents per geometric m2
s.alpha    = 0.5;
s.i0_orr   = 0.40;   % A/m2 air cathode, discharge (O2 reduction) [CAL]
s.Ea_orr   = 45e3;   % J/mol
s.gamma_o2 = 1.0;    % reaction order in O2 partial pressure
s.i0_feox  = 26;     % A/m2 iron oxidation [CAL]
s.Ea_fe    = 30e3;
s.i0_oer   = 0.10;   % A/m2 O2 evolution electrode, charge [CAL]
s.Ea_oer   = 50e3;
s.i0_ferd  = 10;     % A/m2 iron reduction [CAL]
% O2 mass-transport limit on the air cathode (scales with O2 fraction)
s.k_lim    = 715;    % A/m2 per unit O2 mole fraction (150 A/m2 in air)
% Ohmic: area-specific resistance, Arrhenius in T, parabolic in KOH conc.
s.ASR0     = 4.0e-4; % ohm m2 at T_ref, optimum concentration [CAL]
s.Ea_ohm   = 12e3;
s.c_opt    = 6.5;    % mol/L, conductivity peak of KOH
s.k_c      = 0.04;   % 1/(mol/L)^2 conductivity loss away from peak
% Iron passivation near end of discharge (Fe(OH)2 film)
s.ASR_pass0 = 5.0e-3; % ohm m2 [CAL]
s.soc_pass  = 0.04;
% Slow polarisation (porous electrode diffusion / double layer): 1 RC
s.ASR1     = 3.0e-4; % ohm m2 [CAL]
s.tau1     = 600;    % s
% Charge (coulombic) efficiency: hydrogen evolution competes on the Fe electrode
s.etac0    = 0.90;   % at T_ref, mid SOC [CAL]
s.etac_T   = 0.003;  % 1/K drop with temperature
s.her_k    = 0.60;   % extra HER fraction near full charge
s.her_w    = 0.04;   % SOC width of the HER rise
% Self-discharge (iron corrosion, Fe + 2H2O -> Fe(OH)2 + H2)
s.ksd0     = 0.005/86400; % 1/s (0.5 %/day at 25 C) [CAL]
s.Ea_sd    = 50e3;
FE.stack = s;

%% Electrolyte (30 wt% KOH) and loop
e.m_KOH     = 178e3;     % kg KOH inventory (constant)
e.V_cells   = 370;       % m3 electrolyte held inside cells (18.5 L x 20k)
e.A_tank    = 40;        % m2 tank cross-section
e.rho_k     = 965;       % rho = 1000 + rho_k*w  [kg/m3]
e.cp        = 3100;      % J/kg/K
e.aw_k      = 1.45;      % water activity a_w = 1 - aw_k*w
e.Vdot_max  = 0.08;      % m3/s pump max flow
e.dp_nom    = 2.0e5;     % Pa at max flow (system curve, quadratic)
e.eta_pump  = 0.65;
e.tau_pump  = 3;         % s
e.mdot_makeup = 2.0;     % kg/s make-up water valve fully open
e.level_min = 0.3;       % m low-level alarm
FE.elec = e;

%% Air system (blower, cathode gas space)
a.mdot_max  = 12.0;      % kg/s blower max (sized for H2 purge on charge)
a.dp_nom    = 2.5e3;     % Pa at max flow (quadratic system curve)
a.dp0       = 200;       % Pa static (dampers, filters)
a.eta       = 0.60;
a.tau       = 5;         % s blower spool-up
a.V_gas     = 100;       % m3 total cathode gas holdup
a.P_idle    = 2e3;       % W blower controller standby
FE.air = a;

%% Thermal
t.C_stack   = 20000*75*2400; % J/K cells incl. internal electrolyte (75 kg, 2.4 kJ/kg/K)
t.C_loop    = 100*1290*3100; % J/K external electrolyte (tank + piping)
t.C_encl    = 5.0e7;     % J/K enclosure air + structure
t.UA_int    = 5.0e5;     % W/K cell-to-circulating-electrolyte
t.UA_se     = 2.0e4;     % W/K stack walls to enclosure air
t.UA_ea     = 1.5e4;     % W/K enclosure to ambient (insulated)
t.UA_hx     = 2.0e5;     % W/K dry cooler at full fan
t.UA_nat    = 3.0e3;     % W/K dry cooler, fans off
t.mdot_fan_max = 150;    % kg/s cooler air at full fan
t.P_fan_max = 30e3;      % W, cube law
t.P_heater_max = 500e3;  % W immersion heaters in the loop
t.P_internal = 5e3;      % W electronics heat inside enclosures
FE.therm = t;

%% Power conversion (averaged DC/DC + inverter)
p.tau_i     = 2.0;       % s current loop (averaged)
p.I_max     = 130;       % A per string
p.P_loss0   = 5e3;       % W no-load
p.k1        = 0.012;     % proportional loss
p.k2        = 0.01/3e6;  % 1/W conduction loss
p.P_ctrl    = 15e3;      % W controls, HVAC for electronics, lighting
p.S_rated   = 3.3e6;     % VA
FE.pcs = p;

%% Controller (discrete)
k.Ts        = 10;        % s
k.SOC_min   = 0.03;  k.SOC_lo = 0.08;   % discharge derate band
k.SOC_max   = 0.97;  k.SOC_hi = 0.93;   % charge derate band
k.V_min     = 0.70;  k.V_lo   = 0.78;   % V/cell
k.V_max     = 1.95;  k.V_hi   = 1.88;
k.T_set     = 308.15;    % K cooling setpoint (35 C)
k.T_max     = 328.15;    % K 55 C shutdown
k.T_hi      = 321.15;    % K 48 C derate start
k.T_min     = 268.15;    % K -5 C no operation below
k.T_lo      = 278.15;    % K +5 C derate start
k.T_heat_on = 288.15;    % K heater on below 15 C
k.T_heat_off= 293.15;    % K heater off above 20 C
k.t_heat_ramp = 900;     % s heater staging ramp 0 -> 100 %
k.Kp_fan    = 0.25;  k.Ki_fan = 0.25/1800;  % 1/K, 1/(K s)
k.lambda    = 2.5;       % O2 stoichiometry target on discharge
k.x_O2_min  = 0.12;      % keep cathode outlet O2 above this
k.x_O2_cut  = 0.08;      % zero discharge power at this outlet O2
k.x_H2_max  = 0.005;     % 12.5 % of LFL -- ventilation target, charge derate starts
k.x_H2_cut  = 0.009;     % 22.5 % of LFL -- charge power zero
k.mdot_air_min = 0.10;   % kg/s standby ventilation
k.u_pump_min = 0.25;  k.u_pump_idle = 0.10;
k.Kp_P      = 0.3;   k.Ki_P = 0.3/300;     % grid power trim
k.mw_band   = 3000;      % kg water make-up hysteresis
k.P_aux_ff  = 6e4;       % W aux estimate for feed-forward
FE.ctrl = k;

%% Sensors (first-order lags; also break algebraic loops)
FE.sens.tau = 2.0;       % s

%% Logging
FE.log.Ts = 60;          % s

%% Scenario
FE.scn = fe_scenario(scenario, FE);

%% Initial conditions
SOC0 = FE.scn.SOC0;  T0 = FE.scn.T0;
% water inventory consistent with SOC: discharge stores water in Fe(OH)2
FE.elec.m_w_full = 420e3;   % kg water at SOC = 1
FE.elec.dm_w_dSOC = FE.plant.N_cells * s.Q_C/(2*FE.c.F) * FE.c.M_w;  % kg per unit SOC
m_w0 = FE.elec.m_w_full - (1 - SOC0)*FE.elec.dm_w_dSOC;
FE.x0.stack = [SOC0; 0];                       % [SOC; V_rc]
FE.x0.pcs   = 0;                               % [I_string]
FE.x0.air   = [FE.ctrl.mdot_air_min; FE.c.x_O2_air; 0];  % [mdot; xO2; xH2]
FE.x0.elec  = [m_w0; FE.ctrl.u_pump_idle*FE.elec.Vdot_max]; % [m_w; Vdot]
FE.x0.therm = [T0; T0; T0];                    % [T_stack; T_loop; T_encl]

% Sensors start at the true plant outputs (computed with the idle command), so
% the sensor Integrator needs no external initial-condition port (that port has
% direct feedthrough and closed an algebraic loop through the controller).
cmd0 = struct('P_dc_cmd',0,'P_grid_target',0,'mdot_air_cmd',FE.ctrl.mdot_air_min, ...
              'u_pump',FE.ctrl.u_pump_idle,'u_fan',0,'u_heater',0,'valve_makeup',0,'mode',0,'derate',0);
[stk0, pcs0, air0, el0, th0] = fe_plant_outputs(FE.x0, cmd0, fe_core_scn(0, FE), FE);
FE.x0.sens = fe_meas_vec(stk0, pcs0, air0, el0, th0);
FE.n_meas = numel(FE.x0.sens);

%% Simulation
FE.sim.t_end = FE.scn.t_end;
FE.sim.max_step = 120;     % s
end
