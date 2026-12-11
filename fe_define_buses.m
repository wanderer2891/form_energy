function fe_define_buses(FE)
%FE_DEFINE_BUSES  Create the Simulink.Bus objects in the base workspace.
%
%   The element lists are read from the core functions themselves (field
%   names of the structs they return), so the buses can never drift out of
%   sync with the MATLAB Function code. All elements are scalar doubles.
%
%   ScnBus   scenario (dispatch request, ambient, faults)
%   CmdBus   controller -> plant commands
%   MeasBus  plant -> controller sensor values
%   StackBus, AirBus, ElecBus, ThermBus, PcsBus  component outputs
X = FE.x0;
scn = fe_core_scn(0, FE);
cs = fe_ctrl_init(FE);
cmd0 = struct('P_dc_cmd',0,'P_grid_target',0,'mdot_air_cmd',0,'u_pump',0,'u_fan',0, ...
              'u_heater',0,'valve_makeup',0,'mode',0,'derate',0);
[stk, pcs, air, el, th] = fe_plant_outputs(X, cmd0, scn, FE);
meas = fe_meas_pack(fe_meas_vec(stk, pcs, air, el, th));
cmd = fe_ctrl_step(cs, meas, scn, FE);
mk('ScnBus', scn);  mk('CmdBus', cmd);  mk('MeasBus', meas);
mk('StackBus', stk);  mk('AirBus', air);  mk('ElecBus', el);  mk('ThermBus', th);  mk('PcsBus', pcs);
end

function mk(name, s)
f = fieldnames(s);
els = Simulink.BusElement.empty;
for i = 1:numel(f)
    e = Simulink.BusElement;
    e.Name = f{i};
    e.DataType = 'double';
    e.Dimensions = 1;
    els(end+1) = e; %#ok<AGROW>
end
b = Simulink.Bus;
b.Elements = els;
assignin('base', name, b);
end
