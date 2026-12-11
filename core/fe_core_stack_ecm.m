function [E_eff, R0, R1, C1, E_ocv, eta_act, eta_conc] = fe_core_stack_ecm(SOC, I, T, xO2, c_KOH, FE)
%FE_CORE_STACK_ECM  Equivalent-circuit parameters of one average cell.
%
%   V_cell = E_eff - I*R0 - V_rc,   dV_rc/dt = I/C1 - V_rc/(R1*C1)
%
%   E_eff = E_ocv - eta_act - eta_conc carries the non-linear kinetics, so
%   the same numbers drive both the native and the Simscape circuit.
%   I > 0 is discharge [A per cell].
s  = FE.stack;  F = FE.c.F;  R = FE.c.R;
T  = max(T, 230);
xO2 = max(xO2, 1e-3);
SOCc = min(max(SOC, 0), 1);
i  = I/s.A;                                   % A/m2

E_ocv = s.E0 + interp1(s.ocv_soc, s.ocv_dE, SOCc) ...
      + s.dEdT*(T - s.T_ref) ...
      + R*T/(4*F)*log(xO2/FE.c.x_O2_air);      % Nernst, O2 partial pressure

b = R*T/(s.alpha*F);
if i >= 0      % discharge: O2 reduction + iron oxidation
    i0c = s.i0_orr*arrh(s.Ea_orr, T, s.T_ref, R)*(xO2/FE.c.x_O2_air)^s.gamma_o2;
    i0a = s.i0_feox*arrh(s.Ea_fe, T, s.T_ref, R);
    eta_act = b*asinh(i/(2*i0c)) + b*asinh(i/(2*i0a));
    i_lim = s.k_lim*xO2*arrh(15e3, T, s.T_ref, R);
    eta_conc = -R*T/(4*F)*log(max(1 - i/i_lim, 1e-3));
else           % charge: O2 evolution + iron reduction (sign makes E_eff > E_ocv)
    ic = -i;
    eta_act = -(b*asinh(ic/(2*s.i0_oer*arrh(s.Ea_oer, T, s.T_ref, R))) + b*asinh(ic/(2*s.i0_ferd*arrh(s.Ea_fe, T, s.T_ref, R))));
    eta_conc = 0;
end

f_c  = max(1 - s.k_c*(c_KOH - s.c_opt)^2, 0.3);   % KOH conductivity vs conc.
ASR  = s.ASR0/(arrh(s.Ea_ohm, T, s.T_ref, R)*f_c) + s.ASR_pass0*exp(-SOCc/s.soc_pass);
R0   = ASR/s.A;
R1   = s.ASR1/s.A;
C1   = s.tau1/R1;
E_eff = E_ocv - eta_act - eta_conc;
end

function f = arrh(Ea, T, Tref, R)
%ARRH  Arrhenius factor, 1 at Tref, increases with T for Ea > 0.
f = exp(-Ea/R*(1/T - 1/Tref));
end
