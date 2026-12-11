function export_params(outDir)
%EXPORT_PARAMS  Write fe_params(<scenario>) to JSON for the Python reference.
if nargin < 1, outDir = fileparts(mfilename('fullpath')); end
sc = {'nominal','hot','cold','blower_fault','short'};
for i = 1:numel(sc)
    FE = fe_params(sc{i});
    fid = fopen(fullfile(outDir, ['params_' sc{i} '.json']), 'w');
    fprintf(fid, '%s', jsonencode(FE));
    fclose(fid);
end
end
