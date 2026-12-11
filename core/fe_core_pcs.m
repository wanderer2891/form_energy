function [y, dx] = fe_core_pcs(x, stk, P_aux, cmd, FE)
%FE_CORE_PCS  Averaged DC/DC + inverter, current-regulated.
%
%   x = I_string [A] (+ discharge). The converter turns the DC power
%   command into a string current reference using the measured string
%   voltage; the current loop is a first-order lag. Losses are
%   P0 + k1|P| + k2 P^2. Auxiliaries are fed from the AC side.
p = FE.pcs;  Np = FE.plant.N_par;
I = x(1);
P_dc   = Np*stk.V_string*I;
P_loss = p.P_loss0 + p.k1*abs(P_dc) + p.k2*P_dc^2;
P_ac   = P_dc - P_loss;

y.I_string = I;
y.I_dc     = Np*I;
y.V_dc     = stk.V_string;
y.P_dc     = P_dc;
y.P_loss   = P_loss;
y.P_ac     = P_ac;
y.P_aux    = P_aux;
y.P_grid   = P_ac - P_aux;

I_ref = cmd.P_dc_cmd/(Np*max(stk.V_string, 1));
I_ref = min(max(I_ref, -p.I_max), p.I_max);
dx = (I_ref - I)/p.tau_i;
end
