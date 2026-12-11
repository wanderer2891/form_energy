function fe_update_therm_blocks(mdl)
%FE_UPDATE_THERM_BLOCKS  Refresh the code of the "q" and "out" MATLAB
%Function blocks in Plant/Thermal/Simscape from fe_therm_block_code,
%without rebuilding the model. Only the block code changes: layout, lines
%and annotations are kept. Save the model afterwards to keep the change.
%
%   fe_update_therm_blocks                    model FormEnergyPlant
%   fe_update_therm_blocks('FormEnergyPlant')
if nargin < 1, mdl = 'FormEnergyPlant'; end
load_system(mdl);
base = [mdl '/Plant/Thermal/Simscape'];
hdr.q   = 'function [Qs, Ql, Qe] = q(xT, StackY, AirY, ElecY, cmd, scn, FE)';
hdr.out = 'function [y] = out(xT, StackY, AirY, ElecY, cmd, scn, FE)';
rt = sfroot;
for b = {'q', 'out'}
    ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', [base '/' b{1}]);
    assert(~isempty(ch), 'fe_update_therm_blocks: block %s not found', [base '/' b{1}]);
    ch.Script = sprintf('%s\n%%#codegen\n%s\nend\n', hdr.(b{1}), fe_therm_block_code(b{1}));
    fprintf('Updated %s/%s\n', base, b{1});
end
end
