function rep = fe_check_requirements(R, FE)
%FE_CHECK_REQUIREMENTS  Assess the deck's example requirements on a run.
%
%   Plain-MATLAB version of the Simulink Test assessments (slide 4), so it
%   works on either engine. Each entry links a requirement id to a
%   pass/fail and the worst value seen.
%
%   REQ-T-01  Cell temperature stays in 10..50 C while discharging
%   REQ-A-02  Air flow meets O2 demand at rated power: lambda >= 1.5 and
%             outlet O2 >= 10 % when grid power >= 95 % of rating
%   REQ-P-03  Grid power tracks dispatch within +-2 % of rating, outside
%             15 min after a dispatch step and when no limit derates it
%   REQ-S-04  Cathode exhaust H2 below 25 % of LFL (1 vol%) at all times
t = R.t;  dis = R.stack.I_cell > 1;
Tc = R.therm.T_stack - 273.15;
rated = R.pcs.P_grid >= 0.95*FE.plant.P_dis_rated;
P_req = R.scn.P_dispatch;
step_t = t([false; abs(diff(P_req)) > 1e3]);
settled = true(size(t));
for k = 1:numel(step_t), settled(t >= step_t(k) & t < step_t(k) + 900) = false; end
trk = settled & abs(P_req) > 1e3 & R.cmd.derate > 0.999;
err = abs(R.pcs.P_grid - P_req)/FE.plant.P_dis_rated;

rep = struct('id', {}, 'text', {}, 'pass', {}, 'worst', {});
rep(end+1) = item('REQ-T-01', 'Cell temperature 10..50 C during discharge', ...
    ~any(dis) || (min(Tc(dis)) >= 10 && max(Tc(dis)) <= 50), ...
    sprintf('%.1f..%.1f C', minz(Tc(dis)), maxz(Tc(dis))));
rep(end+1) = item('REQ-A-02', 'O2 supply at rated power (lambda>=1.5, xO2>=10%)', ...
    ~any(rated) || (min(R.air.lambda(rated)) >= 1.5 && min(R.air.x_O2(rated)) >= 0.10), ...
    sprintf('lambda min %.2f, xO2 min %.1f %%', minz(R.air.lambda(rated)), 100*minz(R.air.x_O2(rated))));
rep(end+1) = item('REQ-P-03', 'Grid power within +-2 % of dispatch', ...
    ~any(trk) || max(err(trk)) <= 0.02, sprintf('max error %.2f %% of rating', 100*maxz(err(trk))));
rep(end+1) = item('REQ-S-04', 'H2 below 25 % LFL in exhaust', ...
    max(R.air.x_H2) < 0.01, sprintf('max %.2f vol%%', 100*max(R.air.x_H2)));
fprintf('\n%-9s %-52s %-5s %s\n', 'Req', 'Assessment', 'Pass', 'Worst case');
for k = 1:numel(rep)
    s = 'FAIL'; if rep(k).pass, s = 'pass'; end
    fprintf('%-9s %-52s %-5s %s\n', rep(k).id, rep(k).text, s, rep(k).worst);
end
end

function r = item(id, text, pass, worst)
r = struct('id', id, 'text', text, 'pass', logical(pass), 'worst', worst);
end
function v = minz(x), if isempty(x), v = NaN; else, v = min(x); end, end
function v = maxz(x), if isempty(x), v = NaN; else, v = max(x); end, end
