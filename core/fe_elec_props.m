function [w, rho, c, a_w, V_elec] = fe_elec_props(m_w, FE)
%FE_ELEC_PROPS  KOH solution properties from the water inventory [kg].
%   w      KOH mass fraction [-]
%   rho    density [kg/m3] (linear fit, ~1290 at 30 wt%)
%   c      molarity [mol/L]
%   a_w    water activity [-] (sets vapour pressure over the electrolyte)
%   V_elec total electrolyte volume [m3]
e = FE.elec;
m_w = max(m_w, 1);
w   = e.m_KOH/(e.m_KOH + m_w);
rho = 1000 + e.rho_k*w;
c   = w*rho/FE.c.M_KOH/1000;
a_w = max(1 - e.aw_k*w, 0.2);
V_elec = (e.m_KOH + m_w)/rho;
end
