function R = fe_reference_sim(FE, dt)
%FE_REFERENCE_SIM  Simulink-free reference solution of the plant model.
%
%   R = fe_reference_sim(FE)        Heun (RK2) with 1 s steps
%   R = fe_reference_sim(FE, dt)
%
%   Uses exactly the same core functions as the MATLAB Function blocks in
%   the Simulink model (fe_core_*, fe_ctrl_step), with the controller
%   sampled every FE.ctrl.Ts and first-order sensors. Use it to
%   cross-check the Simulink build (fe_verify_variants) and to iterate on
%   physics without building the model. Runs in MATLAB and in GNU Octave.
%
%   R.t [s] and R.<bus>.<field> arrays logged every FE.log.Ts.
if nargin < 2, dt = 1; end
Ts = FE.ctrl.Ts;  nsub = max(round(Ts/dt), 1);  h = Ts/nsub;
X = rmfield(FE.x0, 'sens');
cs = fe_ctrl_init(FE);
zs = FE.x0.sens;                             % sensors start at the true values
nLog = floor(FE.sim.t_end/FE.log.Ts) + 1;
R = struct();  iLog = 0;  nextLog = 0;
t = 0;
nSteps = round(FE.sim.t_end/Ts);
for kstep = 0:nSteps-1
    t = kstep*Ts;
    scn = fe_core_scn(t, FE);
    [cmd, cs] = fe_ctrl_step(cs, fe_meas_pack(zs), scn, FE);
    for j = 1:nsub
        tj = t + (j-1)*h;
        [k1, out] = deriv(X, zs, cmd, fe_core_scn(tj, FE), FE);
        if tj >= nextLog - 1e-9 && iLog < nLog
            iLog = iLog + 1;
            R = logit(R, iLog, nLog, tj, out, cmd, zs);
            nextLog = nextLog + FE.log.Ts;
        end
        [Xp, zp] = addx(X, zs, k1, h);
        k2 = deriv(Xp, zp, cmd, fe_core_scn(tj + h, FE), FE);
        [X, zs] = addx2(X, zs, k1, k2, h);
    end
end
names = fieldnames(R);
for i = 1:numel(names)
    if isstruct(R.(names{i}))
        f = fieldnames(R.(names{i}));
        for j = 1:numel(f), R.(names{i}).(f{j}) = R.(names{i}).(f{j})(1:iLog); end
    else
        R.(names{i}) = R.(names{i})(1:iLog);
    end
end
R.X_end = X;
end

function [d, out] = deriv(X, zs, cmd, scn, FE)
[stk, pcs, air, el, th, dx] = fe_plant_outputs(X, cmd, scn, FE);
z = fe_meas_vec(stk, pcs, air, el, th);
d = dx;
d.sens = (z - zs)/FE.sens.tau;
out = struct('stack',stk,'pcs',pcs,'air',air,'elec',el,'therm',th,'scn',scn);
end

function [Xn, zn] = addx(X, zs, d, h)
Xn = X;
f = {'stack','pcs','air','elec','therm'};
for i = 1:numel(f), Xn.(f{i}) = X.(f{i}) + h*d.(f{i}); end
zn = zs + h*d.sens;
end

function [Xn, zn] = addx2(X, zs, d1, d2, h)
Xn = X;
f = {'stack','pcs','air','elec','therm'};
for i = 1:numel(f), Xn.(f{i}) = X.(f{i}) + h/2*(d1.(f{i}) + d2.(f{i})); end
zn = zs + h/2*(d1.sens + d2.sens);
end

function R = logit(R, i, n, t, out, cmd, zs)
if i == 1, R.t = zeros(n,1); end
R.t(i) = t;
grp = {'stack','pcs','air','elec','therm','scn'};
for g = 1:numel(grp)
    s = out.(grp{g});  f = fieldnames(s);
    for j = 1:numel(f)
        if i == 1, R.(grp{g}).(f{j}) = zeros(n,1); end
        R.(grp{g}).(f{j})(i) = s.(f{j});
    end
end
f = fieldnames(cmd);
for j = 1:numel(f)
    if i == 1, R.cmd.(f{j}) = zeros(n,1); end
    R.cmd.(f{j})(i) = cmd.(f{j});
end
mp = fe_meas_pack(zs);  f = fieldnames(mp);
for j = 1:numel(f)
    if i == 1, R.meas.(f{j}) = zeros(n,1); end
    R.meas.(f{j})(i) = mp.(f{j});
end
end
