function h = fe_line(sys, src, dst, name)
%FE_LINE  Connect 'Blk/1' -> 'Blk/2' (or port handles) with autorouting.
%   Optional name labels the signal (shows on the diagram, used by logging).
h = add_line(sys, src, dst, 'autorouting', 'on');
if nargin > 3 && ~isempty(name)
    set_param(h, 'Name', name);
end
end
