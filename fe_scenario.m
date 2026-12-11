function scn = fe_scenario(name, FE) %#ok<INUSD>
%FE_SCENARIO  Dispatch and weather profiles for the test scenarios.
%
%   Numeric struct only (used inside MATLAB Function blocks):
%     t_bp     breakpoints [s]
%     P_bp     grid dispatch request at breakpoints [W], + discharge
%     T_mean, T_amp  ambient temperature daily sine [K], [K]
%     RH       ambient relative humidity [-]
%     t_fault, health_fault   blower capacity drops to health_fault at t_fault
%     SOC0, T0, t_end
%
%   Scenarios mirror the deck's Test Sequence list: dispatch profile,
%   -30 C cold soak (here -20 C mean), 50 C hot day (here 38 C mean,
%   46 C peak), blower fault.

h = 3600;
% 2 h idle, 100 h rated discharge, 4 h rest, 120 h charge, idle to 240 h
t_bp = [0  2   2+1/60  102  102+1/60  106  106+1/60  226  226+1/60  240]*h;
P_bp = [0  0   1.5     1.5  0         0    -3.0      -3.0 0         0  ]*1e6;

scn.t_bp = t_bp;
scn.P_bp = P_bp;
scn.T_mean = 273.15 + 25;
scn.T_amp  = 7;
scn.RH     = 0.5;
scn.t_fault = 1e12;
scn.health_fault = 1;
scn.SOC0 = 0.95;
scn.T0   = 273.15 + 30;
scn.t_end = 240*h;
scn.id = 1;

switch lower(name)
    case 'nominal'
    case 'hot'
        scn.T_mean = 273.15 + 38;  scn.T_amp = 8;  scn.RH = 0.25;
        scn.T0 = 273.15 + 40;  scn.id = 2;
    case 'cold'
        scn.T_mean = 273.15 - 20;  scn.T_amp = 5;  scn.RH = 0.7;
        scn.T0 = 273.15 + 8;   scn.id = 3;
    case 'blower_fault'
        scn.t_fault = 40*h;  scn.health_fault = 0.35;  scn.id = 4;
    case 'short'   % quick smoke test: 6 h discharge, 6 h charge
        scn.t_bp = [0 0.5 0.5+1/60 6.5 6.5+1/60 7 7+1/60 13 13+1/60 14]*h;
        scn.P_bp = [0 0 1.5 1.5 0 0 -3 -3 0 0]*1e6;
        scn.t_end = 14*h;  scn.id = 5;
    otherwise
        error('fe_scenario:unknown', 'Unknown scenario "%s".', name);
end
end
