function fe_setup()
%FE_SETUP  Add the model folders to the MATLAB path.
root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root,'core'), fullfile(root,'build'));
end
