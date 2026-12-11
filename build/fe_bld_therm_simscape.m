function fe_bld_therm_simscape(sys)
%FE_BLD_THERM_SIMSCAPE  Three-node thermal network in Simscape (Foundation library).
%
%   Thermal masses: stack (cells + internal electrolyte), electrolyte loop
%   (tank + piping), enclosure. Stack-to-enclosure conduction is a physical
%   Convective Heat Transfer element; the flow-dependent terms (cell heat,
%   evaporation, stack-to-loop by circulation, dry cooler epsilon-NTU,
%   heater, enclosure losses) are computed by fe_core_therm and injected
%   with controlled heat-flow sources, so the native and Simscape variants
%   share the same equations.
%   Inports: StackY, AirY, ElecY, cmd, scn. Outports: Y (ThermBus), X_out [Ts;Tl;Te].
ins = {'StackY','AirY','ElecY','cmd','scn'};
% The two MATLAB Function blocks get fully documented code (every input
% and output with units, see fe_therm_block_code). Both call fe_core_therm
% with the same inputs.
% Block "q": net heat into each thermal mass, to SPS_Ms/Ml/Me and the
% Controlled Heat Flow Rate Sources Q_Ms/Ml/Me.
fe_mlfcn([sys '/q'], {'Qs','Ql','Qe'}, 'q', [{'xT'} ins], fe_therm_block_code('q'), [160 40 120 150]);
% Block "out": the full ThermBus for the rest of the plant.
fe_mlfcn([sys '/out'], {'y'}, 'out', [{'xT'} ins], fe_therm_block_code('out'), ...
    [760 300 120 150], {'y','ThermBus'});
fe_blk([sys '/Tmux'], 'simulink/Signal Routing/Mux', [640 300 5 90], 'Inputs', '3');
for i = 1:numel(ins)
    fe_line(sys, [ins{i} '/1'], sprintf('q/%d', i+1));
    fe_line(sys, [ins{i} '/1'], sprintf('out/%d', i+1));
end
fe_line(sys, 'Tmux/1', 'q/1', 'T_nodes');
fe_line(sys, 'Tmux/1', 'out/1');
fe_line(sys, 'Tmux/1', 'X_out/1');
fe_line(sys, 'out/1', 'Y/1', 'y');

mk = @(name, key, pos) fe_blk([sys '/' name], fe_ss_lib(key), pos);
mq = fe_ss_ports('qsrc');  mt = fe_ss_ports('tsens');  mcv = fe_ss_ports('conv');
mk('TREF', 'tref', [450 420 30 30]);
tr = allports([sys '/TREF']);  tr = tr(1);
nodes = {'Ms','Ml','Me'};
C = {'FE.therm.C_stack','FE.therm.C_loop','FE.therm.C_encl'};
for i = 1:3
    y0 = 40 + 110*(i-1);
    mk(nodes{i}, 'tmass', [450 y0 40 40]);
    fe_ss_set([sys '/' nodes{i}], 'mass', C{i});
    fe_ss_set([sys '/' nodes{i}], 'sp_heat', '1');
    fe_ss_set([sys '/' nodes{i}], {'T','temperature'}, sprintf('FE.x0.therm(%d)', i), ...
              'T_specify', 'on', 'T_priority', 'High');
    mp = allports([sys '/' nodes{i}]);  mp = mp(1);
    % heat injection
    mk(['SPS_' nodes{i}], 'sps', [320 y0 30 30]);  fe_ss_set([sys '/SPS_' nodes{i}], 'Unit', 'W');
    mk(['Q_' nodes{i}], 'qsrc', [380 y0 40 40]);
    qh = allports([sys '/Q_' nodes{i}]);
    fe_line(sys, sprintf('q/%d', i), ['SPS_' nodes{i} '/1']);
    sp = get_param([sys '/SPS_' nodes{i}], 'PortHandles');
    add_line(sys, sp.RConn(1), qh(mq.ps));
    add_line(sys, qh(mq.cons(1)), mp);       % heat goes into the mass
    add_line(sys, qh(mq.cons(2)), tr);
    % absolute temperature
    mk(['TS_' nodes{i}], 'tsens', [530 y0 40 40]);
    th = allports([sys '/TS_' nodes{i}]);
    add_line(sys, th(mt.cons(1)), mp);
    add_line(sys, th(mt.cons(2)), tr);
    mk(['PSS_' nodes{i}], 'pss', [590 y0 30 30]);  fe_ss_set([sys '/PSS_' nodes{i}], 'Unit', 'K');
    ps = get_param([sys '/PSS_' nodes{i}], 'PortHandles');
    add_line(sys, th(mt.ps), ps.LConn(1));
    fe_line(sys, ['PSS_' nodes{i} '/1'], sprintf('Tmux/%d', i));
end
% stack <-> enclosure conduction through cell walls
mk('UA_se', 'conv', [520 360 40 30]);
fe_ss_set([sys '/UA_se'], 'area', 'FE.therm.UA_se');
fe_ss_set([sys '/UA_se'], 'heat_tr_coeff', '1');
cv = allports([sys '/UA_se']);
ms = allports([sys '/Ms']);  me = allports([sys '/Me']);
add_line(sys, cv(mcv.cons(1)), ms(1));
add_line(sys, cv(mcv.cons(2)), me(1));
mk('SC', 'solver', [380 420 40 30]);
sc = allports([sys '/SC']);  add_line(sys, sc(1), ms(1));
end

function hh = allports(blk)
ph = get_param(blk, 'PortHandles');
hh = [ph.LConn(:); ph.RConn(:)];
end
