function ok = fe_ss_set(blk, names, value, varargin)
%FE_SS_SET  Set the first dialog parameter of NAMES that the block has.
%   Extra pairs (e.g. 'T_specify','on') are applied only if they exist.
%   Parameter names of Simscape blocks have changed across releases; a
%   missing name gives a warning instead of an error.
dp = get_param(blk, 'DialogParameters');
ok = false;
if ischar(names), names = {names}; end
for i = 1:numel(names)
    if isfield(dp, names{i})
        set_param(blk, names{i}, value);  ok = true;  break
    end
end
if ~ok
    warning('fe_ss_set:missing', '%s: none of {%s} found; left at default.', blk, strjoin(names, ','));
end
for i = 1:2:numel(varargin)
    if isfield(dp, varargin{i}), set_param(blk, varargin{i}, varargin{i+1}); end
end
end
