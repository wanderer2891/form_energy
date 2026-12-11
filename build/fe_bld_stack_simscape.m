function fe_bld_stack_simscape(sys)
%FE_BLD_STACK_SIMSCAPE  Cell-string electrical network in Simscape (Foundation library).
%
%   One series string of N_series average cells as an equivalent circuit:
%
%     GND -[CVS: N*E_eff]- n1 -[R0(T,SOC,c)]- n2 -[R1 || C1]- term -+- [CCS: I_string] - GND
%                                                                   +- [Voltage sensor] - GND
%
%   E_eff (OCV minus Butler-Volmer and transport overpotentials) and R0 come
%   from fe_core_stack_ecm, the same function as the native variant, so
%   both variants solve the same equations. The converter is the current
%   source (positive = discharge). The SOC integrator stays in Simulink.
%   Inports: Xpcs, Xtherm, Xair, Xelec. Outport: Y (StackBus).
ins = {'Xpcs','Xtherm','Xair','Xelec'};
fe_blk([sys '/X'], 'simulink/Continuous/Integrator', [520 420 40 40], 'InitialCondition', 'FE.x0.stack(1)');
fe_mlfcn([sys '/ecm'], {'E_str','R0_str','I_str'}, 'ecm', [{'x'} ins], strjoin({ ...
    '[~, ~, c] = fe_elec_props(Xelec(1), FE);', ...
    '[E, R0] = fe_core_stack_ecm(x(1), Xpcs(1), Xtherm(1), Xair(2), c, FE);', ...
    'E_str = FE.plant.N_series*E;', 'R0_str = FE.plant.N_series*R0;', 'I_str = Xpcs(1);'}, newline), ...
    [160 40 120 130]);
fe_mlfcn([sys '/out'], {'y'}, 'out', [{'x','V_str'} ins], strjoin({ ...
    'Ns = FE.plant.N_series;', '[~, ~, c] = fe_elec_props(Xelec(1), FE);', ...
    '[E, R0] = fe_core_stack_ecm(x(1), Xpcs(1), Xtherm(1), Xair(2), c, FE);', ...
    'V_rc = E - Xpcs(1)*R0 - V_str/Ns;   % RC voltage implied by the network solution', ...
    '[y, ~] = fe_core_stack([x(1); V_rc], Xpcs(1), Xtherm(1), Xair(2), Xelec(1), FE);'}, newline), ...
    [760 40 120 160], {'y','StackBus'});
fe_mlfcn([sys '/dx'], {'dx'}, 'dxfcn', [{'x'} ins], strjoin({ ...
    '[~, d] = fe_core_stack([x(1); 0], Xpcs(1), Xtherm(1), Xair(2), Xelec(1), FE);', 'dx = d(1);'}, newline), ...
    [300 420 120 130]);
fe_line(sys, 'X/1', 'ecm/1');  fe_line(sys, 'X/1', 'out/1');  fe_line(sys, 'X/1', 'dx/1');
for i = 1:numel(ins)
    fe_line(sys, [ins{i} '/1'], sprintf('ecm/%d', i+1));
    fe_line(sys, [ins{i} '/1'], sprintf('out/%d', i+2));
    fe_line(sys, [ins{i} '/1'], sprintf('dx/%d', i+1));
end
fe_line(sys, 'dx/1', 'X/1');
fe_line(sys, 'out/1', 'Y/1', 'y');

% ---- Simscape network
P = @(k) fe_ss_ports(k);
mk = @(name, key, pos) fe_blk([sys '/' name], fe_ss_lib(key), pos);
mk('SPS_E', 'sps', [320 40 30 30]);   fe_ss_set([sys '/SPS_E'], 'Unit', 'V');
mk('SPS_R', 'sps', [320 100 30 30]);  fe_ss_set([sys '/SPS_R'], 'Unit', 'Ohm');
mk('SPS_I', 'sps', [320 160 30 30]);  fe_ss_set([sys '/SPS_I'], 'Unit', 'A');
mk('CVS', 'cvs', [400 40 40 50]);
mk('R0', 'vres', [470 100 50 30]);
mk('R1', 'res', [550 60 50 30]);
fe_ss_set([sys '/R1'], 'R', 'FE.plant.N_series*FE.stack.ASR1/FE.stack.A');
mk('C1', 'cap', [550 140 50 30]);
fe_ss_set([sys '/C1'], {'c','C'}, 'FE.stack.tau1/(FE.stack.ASR1/FE.stack.A)/FE.plant.N_series');
mk('CCS', 'ccs', [640 160 40 50]);
mk('VS', 'vsens', [640 60 40 50]);
mk('PSS_V', 'pss', [700 60 30 30]);   fe_ss_set([sys '/PSS_V'], 'Unit', 'V');
mk('GND', 'eref', [500 260 30 30]);
mk('SC', 'solver', [400 260 40 30]);

fe_line(sys, 'ecm/1', 'SPS_E/1');  fe_line(sys, 'ecm/2', 'SPS_R/1');  fe_line(sys, 'ecm/3', 'SPS_I/1');
h = @(b) allports([sys '/' b]);
g = h('GND');  g = g(1);
spE = get_param([sys '/SPS_E'], 'PortHandles');  spR = get_param([sys '/SPS_R'], 'PortHandles');
spI = get_param([sys '/SPS_I'], 'PortHandles');  psV = get_param([sys '/PSS_V'], 'PortHandles');
cvs = h('CVS'); m = P('cvs');  add_line(sys, spE.RConn(1), cvs(m.ps));
add_line(sys, cvs(m.cons(2)), g);                     % CVS - to ground
r0 = h('R0'); mr = P('vres');  add_line(sys, spR.RConn(1), r0(mr.ps));
add_line(sys, cvs(m.cons(1)), r0(mr.cons(1)));        % CVS + to R0
r1 = get_param([sys '/R1'], 'PortHandles');  c1 = get_param([sys '/C1'], 'PortHandles');
add_line(sys, r0(mr.cons(2)), r1.LConn(1));           % n2
add_line(sys, r1.LConn(1), c1.LConn(1));
add_line(sys, r1.RConn(1), c1.RConn(1));              % term
ccs = h('CCS'); mc = P('ccs');  add_line(sys, spI.RConn(1), ccs(mc.ps));
add_line(sys, ccs(mc.cons(2)), r1.RConn(1));          % current enters the load from the terminal
add_line(sys, ccs(mc.cons(1)), g);                    % and returns to ground
vs = h('VS'); mv = P('vsens');
add_line(sys, vs(mv.cons(1)), r1.RConn(1));
add_line(sys, vs(mv.cons(2)), g);
add_line(sys, vs(mv.ps), psV.LConn(1));
sc = h('SC');  add_line(sys, sc(1), g);
fe_line(sys, 'PSS_V/1', 'out/2', 'V_string');
end

function hh = allports(blk)
ph = get_param(blk, 'PortHandles');
hh = [ph.LConn(:); ph.RConn(:)];
end
