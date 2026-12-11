function m = fe_meas_pack(z)
%FE_MEAS_PACK  Sensor vector -> MeasBus struct (order as FE_MEAS_VEC).
m.SOC      = z(1);
m.V_cell   = z(2);
m.I_string = z(3);
m.T_stack  = z(4);
m.T_loop   = z(5);
m.T_encl   = z(6);
m.x_O2     = z(7);
m.x_H2     = z(8);
m.mdot_air = z(9);
m.P_grid   = z(10);
m.P_aux    = z(11);
m.P_dc     = z(12);
m.m_w      = z(13);
m.c_KOH    = z(14);
m.level    = z(15);
m.Vdot     = z(16);
end
