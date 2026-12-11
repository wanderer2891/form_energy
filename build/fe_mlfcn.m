function fe_mlfcn(path, outs, fname, ins, body, pos, outBus, inSize)
%FE_MLFCN  MATLAB Function block with generated code.
%
%   fe_mlfcn(path, {'y'}, 'f', {'x','u'}, '[y,~] = fe_core_x(x,u,FE);', pos, {'y','XBus'})
%   The block gets a non-tunable struct parameter FE (from the base or
%   model workspace), optional bus types for its outputs and optional
%   explicit input sizes, e.g. {'zs','[16 1]'}.
if nargin < 7, outBus = {}; end
if nargin < 8, inSize = {}; end
hdr = sprintf('function [%s] = %s(%s)', strjoin(outs, ', '), fname, strjoin([ins {'FE'}], ', '));
code = sprintf('%s\n%%#codegen\n%s\nend\n', hdr, body);
fe_blk(path, 'simulink/User-Defined Functions/MATLAB Function', pos);
rt = sfroot;
ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', path);
assert(~isempty(ch), 'fe_mlfcn: chart not found for %s', path);
ch.Script = code;
d = ch.find('-isa', 'Stateflow.Data', 'Name', 'FE');
d.Scope = 'Parameter';
d.Tunable = false;
for i = 1:2:numel(outBus)
    d = ch.find('-isa', 'Stateflow.Data', 'Name', outBus{i});
    d.DataType = ['Bus: ' outBus{i+1}];
end
for i = 1:2:numel(inSize)
    d = ch.find('-isa', 'Stateflow.Data', 'Name', inSize{i});
    d.Props.Array.Size = inSize{i+1};
end
end
