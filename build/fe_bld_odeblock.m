function fe_bld_odeblock(sys, spec)
%FE_BLD_ODEBLOCK  Fill a component subsystem with the y = h(x,u), dx = f(x,u) pattern.
%
%   Integrator 'X' holds the states, MATLAB Function 'out' computes the
%   component bus, MATLAB Function 'dx' the derivatives. spec fields:
%     inputs   inport names, already created in sys (in order)
%     outIn    inports used by 'out'   (must not close an algebraic loop)
%     dxIn     inports used by 'dx'
%     outBody  code computing y from x and outIn
%     dxBody   code computing dx
%     bus      bus type of y
%     x0       initial condition expression, e.g. 'FE.x0.stack'
%     outX     true to also drive an Outport 'X' with the states
fe_blk([sys '/X'], 'simulink/Continuous/Integrator', [520 300 40 40], ...
       'InitialCondition', spec.x0);
fe_mlfcn([sys '/out'], {'y'}, 'out', [{'x'} spec.outIn], spec.outBody, ...
         [300 40 140 40+25*numel(spec.outIn)], {'y', spec.bus});
fe_mlfcn([sys '/dx'], {'dx'}, 'dxfcn', [{'x'} spec.dxIn], spec.dxBody, ...
         [300 300 140 40+25*numel(spec.dxIn)]);
fe_line(sys, 'X/1', 'out/1', 'x');
fe_line(sys, 'X/1', 'dx/1');
for i = 1:numel(spec.outIn)
    fe_line(sys, [spec.outIn{i} '/1'], sprintf('out/%d', i+1));
end
for i = 1:numel(spec.dxIn)
    fe_line(sys, [spec.dxIn{i} '/1'], sprintf('dx/%d', i+1));
end
fe_line(sys, 'dx/1', 'X/1');
fe_line(sys, 'out/1', 'Y/1', 'y');
if isfield(spec, 'outX') && spec.outX
    fe_line(sys, 'X/1', 'X_out/1');
end
end
