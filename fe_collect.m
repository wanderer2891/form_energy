function R = fe_collect(out)
%FE_COLLECT  Simulink.SimulationOutput (To Workspace buses) -> plain struct R.
map = {'scn','scn'; 'cmd','cmd'; 'meas','meas'; 'log_stack','stack'; 'log_air','air'; ...
       'log_elec','elec'; 'log_therm','therm'; 'log_pcs','pcs'};
R = struct();
for i = 1:size(map,1)
    s = out.get(map{i,1});
    f = fieldnames(s);
    if ~isfield(R, 't'), R.t = s.(f{1}).Time(:); end
    for j = 1:numel(f)
        R.(map{i,2}).(f{j}) = squeeze(s.(f{j}).Data);
        R.(map{i,2}).(f{j}) = R.(map{i,2}).(f{j})(:);
    end
end
end
