function h = fe_blk(path, lib, pos, varargin)
%FE_BLK  add_block with a position [x y w h] and parameter pairs.
h = add_block(lib, path, 'Position', [pos(1) pos(2) pos(1)+pos(3) pos(2)+pos(4)], varargin{:});
end
