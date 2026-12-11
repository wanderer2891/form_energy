function p = fe_ss_lib(key)
%FE_SS_LIB  Simscape Foundation library paths used by the model.
%   Candidates are tried in order, so renamed blocks in other releases
%   can be added here without touching the builders.
switch key
    case 'solver', c = {'nesl_utility/Solver Configuration'};
    case 'sps',    c = {'nesl_utility/Simulink-PS Converter'};
    case 'pss',    c = {'nesl_utility/PS-Simulink Converter'};
    case 'eref',   c = {'fl_lib/Electrical/Electrical Elements/Electrical Reference'};
    case 'res',    c = {'fl_lib/Electrical/Electrical Elements/Resistor'};
    case 'vres',   c = {'fl_lib/Electrical/Electrical Elements/Variable Resistor'};
    case 'cap',    c = {'fl_lib/Electrical/Electrical Elements/Capacitor'};
    case 'cvs',    c = {'fl_lib/Electrical/Electrical Sources/Controlled Voltage Source'};
    case 'ccs',    c = {'fl_lib/Electrical/Electrical Sources/Controlled Current Source'};
    case 'vsens',  c = {'fl_lib/Electrical/Electrical Sensors/Voltage Sensor'};
    case 'tref',   c = {'fl_lib/Thermal/Thermal Elements/Thermal Reference'};
    case 'tmass',  c = {'fl_lib/Thermal/Thermal Elements/Thermal Mass'};
    case 'conv',   c = {'fl_lib/Thermal/Thermal Elements/Convective Heat Transfer'};
    case 'qsrc',   c = {'fl_lib/Thermal/Thermal Sources/Controlled Heat Flow Rate Source', ...
                        'fl_lib/Thermal/Thermal Sources/Controlled Heat Flow Source'};
    case 'tsens',  c = {'fl_lib/Thermal/Thermal Sensors/Temperature Sensor', ...
                        'fl_lib/Thermal/Thermal Sensors/Ideal Temperature Sensor'};
    otherwise, error('fe_ss_lib:key', 'Unknown key %s', key);
end
load_system('fl_lib');  load_system('nesl_utility');
for i = 1:numel(c)
    if getSimulinkBlockHandle(c{i}) > 0
        p = c{i};  return
    end
end
error('fe_ss_lib:notFound', 'None of these library blocks exist in this release: %s', strjoin(c, ' | '));
end
