function cs = fe_ctrl_init(FE) %#ok<INUSD>
%FE_CTRL_INIT  Controller internal state.
cs.int_fan  = 0;     % fan PI integrator [-]
cs.int_P    = 0;     % grid power trim integrator [W]
cs.heater   = 0;     % heater latch
cs.u_heat   = 0;     % heater command after staging ramp
cs.makeup   = 0;     % make-up valve latch
cs.mode     = 0;     % 0 idle, 1 discharge, 2 charge
end
