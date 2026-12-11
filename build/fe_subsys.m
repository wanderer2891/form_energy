function path = fe_subsys(parent, name, pos, inNames, outNames, lib)
%FE_SUBSYS  Empty subsystem with named Inports/Outports.
%   lib defaults to 'built-in/Subsystem'.
if nargin < 6, lib = 'built-in/Subsystem'; end
path = [parent '/' name];
fe_blk(path, lib, pos);
for i = 1:numel(inNames)
    fe_blk([path '/' inNames{i}], 'built-in/Inport', [30 40+60*(i-1) 30 14], 'Port', num2str(i));
end
for i = 1:numel(outNames)
    fe_blk([path '/' outNames{i}], 'built-in/Outport', [900 40+60*(i-1) 30 14], 'Port', num2str(i));
end
end
