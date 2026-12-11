function map = fe_ss_ports(key, opts)
%FE_SS_PORTS  Find which physical port of a Simscape block is which, by experiment.
%
%   map = fe_ss_ports('cvs')
%
%   Simscape reports every physical port as an anonymous LConn/RConn, and
%   the order differs between blocks and releases (a controlled source can
%   have its signal input in RConn(1) in one release and LConn(1) in
%   another). A wrong guess builds a model that runs with a flipped sign.
%   So the builder never guesses: this function places the block in a
%   throw-away model and
%     1 classifies each port by trying lines to a domain reference
%       (conserving port), from a Simulink-PS converter (signal input) and
%       into a PS-Simulink converter (signal output) -- Simscape rejects a
%       line between incompatible ports immediately;
%     2 orients two-terminal sources and sensors with a 1-second probe
%       simulation (which terminal rises for a positive signal).
%
%   map.h2i   function: port handles of a placed block -> [cons1 cons2 ps]
%   map.cons  indices into [LConn RConn] of conserving ports, ordered so
%             cons(1) is "pos": the node that receives the heat / current /
%             higher voltage for a positive signal, or the measured node.
%   map.ps    index of the physical signal port ([] if none)
%
%   Results are cached per MATLAB session and in sim/cache/ per release.
if nargin < 2, opts = struct; end
force = isfield(opts, 'force') && opts.force;
persistent cache
cdir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'cache');
cfile = fullfile(cdir, ['ssports_' version('-release') '.mat']);
if isempty(cache)
    cache = struct();
    if exist(cfile, 'file'), s = load(cfile); cache = s.cache; end
end
if ~force && isfield(cache, key)
    map = cache.(key);  return
end

lib = fe_ss_lib(key);
switch key
    case {'eref','res','vres','cap','cvs','ccs','vsens'}, dom = 'electrical';
    otherwise, dom = 'thermal';
end
map = classify(lib, dom);
if numel(map.cons) == 2 && ~isempty(map.ps) && ismember(key, {'cvs','ccs','qsrc','vsens','tsens'})
    map.cons = orient(key, lib, dom, map);
end
cache.(key) = map;
if ~exist(cdir, 'dir'), mkdir(cdir); end
save(cfile, 'cache');
end

% ------------------------------------------------------------------------
function m = probe_model()
m = 'fe_ssprobe__';
if bdIsLoaded(m), close_system(m, 0); end
new_system(m);
end

function h = allports(blk)
ph = get_param(blk, 'PortHandles');
h = [ph.LConn(:); ph.RConn(:)];
end

function ok = tryline(m, a, b)
try
    l = add_line(m, a, b);  delete_line(l);  ok = true;
catch
    ok = false;
end
end

function map = classify(lib, dom)
m = probe_model();  c = onCleanup(@() close_system(m, 0));
add_block(lib, [m '/X'], 'Position', [200 100 260 160]);
if strcmp(dom, 'electrical'), ref = fe_ss_lib('eref'); else, ref = fe_ss_lib('tref'); end
add_block(ref, [m '/REF'], 'Position', [200 260 230 290]);
add_block(fe_ss_lib('sps'), [m '/SPS'], 'Position', [60 100 90 130]);
add_block(fe_ss_lib('pss'), [m '/PSS'], 'Position', [360 100 390 130]);
h = allports([m '/X']);
r = allports([m '/REF']);  s = get_param([m '/SPS'], 'PortHandles');  q = get_param([m '/PSS'], 'PortHandles');
map = struct('lib', lib, 'cons', [], 'ps', [], 'psDir', '', 'n', numel(h));
for i = 1:numel(h)
    if tryline(m, h(i), r(1)) || tryline(m, r(1), h(i))
        map.cons(end+1) = i;
    elseif tryline(m, s.RConn(1), h(i))
        map.ps = i;  map.psDir = 'in';
    elseif tryline(m, h(i), q.LConn(1))
        map.ps = i;  map.psDir = 'out';
    end
end
assert(~isempty(map.cons), 'fe_ss_ports: no conserving port found on %s', lib);
end

function cons = orient(key, lib, dom, map)
% Probe: port A = map.cons(1) grounded, port B = map.cons(2) to a load.
% For a sensor, B gets a known positive quantity instead.
if strcmp(key, 'vsens')
    src = fe_ss_ports('cvs');    % orient the source first (uses the probe model too)
end
m = probe_model();  c = onCleanup(@() close_system(m, 0));
add_block(lib, [m '/X'], 'Position', [200 100 260 160]);
h = allports([m '/X']);
A = h(map.cons(1));  B = h(map.cons(2));  P = h(map.ps);
add_block(fe_ss_lib('solver'), [m '/SC'], 'Position', [60 300 100 330]);
if strcmp(dom, 'electrical')
    add_block(fe_ss_lib('eref'), [m '/GND'], 'Position', [200 300 230 330]);
    g = allports([m '/GND']);
    add_block(fe_ss_lib('res'), [m '/R'], 'Position', [360 200 400 230]);
    r = get_param([m '/R'], 'PortHandles');     % LConn1 = +, RConn1 = - (2-terminal convention)
else
    add_block(fe_ss_lib('tref'), [m '/GND'], 'Position', [200 300 230 330]);
    g = allports([m '/GND']);
end
sc = allports([m '/SC']);
add_line(m, sc(1), g(1));
switch map.psDir
    case 'in'      % source: drive +1 and watch the load
        add_block('simulink/Sources/Constant', [m '/K'], 'Position', [0 100 30 130], 'Value', '1');
        add_block(fe_ss_lib('sps'), [m '/SPS'], 'Position', [60 100 90 130]);
        u = struct('cvs','V','ccs','A','qsrc','W');
        fe_ss_set([m '/SPS'], 'Unit', u.(key));
        sp = get_param([m '/SPS'], 'PortHandles');
        add_line(m, 'K/1', 'SPS/1');
        add_line(m, sp.RConn(1), P);
        add_line(m, A, g(1));
        if strcmp(dom, 'electrical')
            add_line(m, B, r.LConn(1));  add_line(m, r.RConn(1), g(1));
            s = runlog(m);  v = s.R.v.series.values;  resp = v(end);
        else
            add_block(fe_ss_lib('tmass'), [m '/M'], 'Position', [360 200 400 240]);
            fe_ss_set([m '/M'], 'mass', '1');  fe_ss_set([m '/M'], 'sp_heat', '1');
            mp = allports([m '/M']);  add_line(m, B, mp(1));
            s = runlog(m);  v = s.M.T.series.values;  resp = v(end) - v(1);
        end
    case 'out'     % sensor: put a positive quantity on B, A grounded
        add_block(fe_ss_lib('pss'), [m '/PSS'], 'Position', [360 100 390 130]);
        add_block('simulink/Sinks/To Workspace', [m '/Y'], 'Position', [440 100 480 130], ...
                  'VariableName', 'yprobe', 'SaveFormat', 'Array');
        q = get_param([m '/PSS'], 'PortHandles');
        add_line(m, P, q.LConn(1));  add_line(m, 'PSS/1', 'Y/1');
        add_line(m, A, g(1));
        if strcmp(dom, 'electrical')
            add_block(src.lib, [m '/V'], 'Position', [360 200 400 240]);
            vh = allports([m '/V']);
            add_block('simulink/Sources/Constant', [m '/K'], 'Position', [260 360 290 390], 'Value', '1');
            add_block(fe_ss_lib('sps'), [m '/SPS'], 'Position', [300 360 330 390]);
            fe_ss_set([m '/SPS'], 'Unit', 'V');
            sp = get_param([m '/SPS'], 'PortHandles');
            add_line(m, 'K/1', 'SPS/1');  add_line(m, sp.RConn(1), vh(src.ps));
            add_line(m, vh(src.cons(1)), B);  add_line(m, vh(src.cons(2)), g(1));
            add_line(m, B, r.LConn(1));  add_line(m, r.RConn(1), g(1));
        else
            add_block(fe_ss_lib('tmass'), [m '/M'], 'Position', [360 200 400 240]);
            mp = allports([m '/M']);  add_line(m, B, mp(1));   % default initial T ~ 300 K
        end
        o = sim(m, 'StopTime', '1', 'ReturnWorkspaceOutputs', 'on');
        y = o.get('yprobe');  resp = y(end);
end
if resp > 0
    cons = [map.cons(2) map.cons(1)];    % B responded positively: B is "pos"
elseif resp < 0
    cons = [map.cons(1) map.cons(2)];
else
    error('fe_ss_ports:orient', 'Probe of %s gave no response; check the block.', lib);
end
end

function s = runlog(m)
o = sim(m, 'StopTime', '1', 'SimscapeLogType', 'all', 'SimscapeLogName', 'sslog', ...
        'ReturnWorkspaceOutputs', 'on');
s = o.get('sslog');
end
