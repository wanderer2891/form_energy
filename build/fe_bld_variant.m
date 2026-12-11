function path = fe_bld_variant(parent, name, pos, ins, outs, choices, useVariants)
%FE_BLD_VARIANT  Variant Subsystem with one choice per implementation.
%
%   choices(k).name, .cond (e.g. 'FE_VAR_STACK == 2'), .build (function
%   handle taking the choice subsystem path). Choices whose build throws
%   are removed with a warning (e.g. Simscape not licensed or a library
%   change), so the model always builds. Without variants (or if the
%   Variant Subsystem cannot be created) the first working choice is
%   placed in a plain subsystem.
if nargin < 7, useVariants = true; end
path = [parent '/' name];
isVar = false;
if useVariants
    try
        fe_blk(path, 'simulink/Ports & Subsystems/Variant Subsystem', pos);
        Simulink.SubSystem.deleteContents(path);
        isVar = true;
    catch err
        warning('fe_bld_variant:noVariant', '%s: Variant Subsystem not available (%s); using a plain subsystem.', path, err.message);
        if getSimulinkBlockHandle(path) > 0, delete_block(path); end
    end
end
if ~isVar
    fe_blk(path, 'built-in/Subsystem', pos);
end
for i = 1:numel(ins)
    fe_blk([path '/' ins{i}], 'built-in/Inport', [30 40+60*(i-1) 30 14], 'Port', num2str(i));
end
for i = 1:numel(outs)
    fe_blk([path '/' outs{i}], 'built-in/Outport', [700 40+60*(i-1) 30 14], 'Port', num2str(i));
end
built = {};
for k = 1:numel(choices)
    if ~isVar && ~isempty(built), break; end
    child = fe_subsys(path, choices(k).name, [250 60+150*(k-1) 200 100], ins, outs);
    try
        choices(k).build(child);
        built{end+1} = choices(k).name; %#ok<AGROW>
        if isVar
            set_param(child, 'VariantControl', choices(k).cond);
        end
    catch err
        warning('fe_bld_variant:choiceFailed', '%s/%s not built: %s', path, choices(k).name, err.message);
        delete_block(child);
    end
end
assert(~isempty(built), 'fe_bld_variant: no choice of %s could be built.', path);
if ~isVar
    child = [path '/' built{1}];
    for i = 1:numel(ins),  fe_line(path, [ins{i} '/1'],  sprintf('%s/%d', built{1}, i)); end
    for i = 1:numel(outs), fe_line(path, sprintf('%s/%d', built{1}, i), [outs{i} '/1']); end
    set_param(child, 'Name', built{1});
end
set_param(path, 'UserData', built, 'UserDataPersistent', 'on');
end
