function fig = fe_plot_results(R, FE, ttl)
%FE_PLOT_RESULTS  Nine-panel overview of a run (works in MATLAB and Octave).
if nargin < 3, ttl = ''; end
h = R.t/3600;  C = 273.15;
fig = figure('Name', ['Iron-air plant ' ttl], 'Position', [50 50 1500 900], 'Color', 'w');
ax = @(k) subplot(3, 3, k);

ax(1); plot(h, R.scn.P_dispatch/1e6, 'k--', h, R.pcs.P_grid/1e6, 'b', 'LineWidth', 1.2);
ylabel('MW'); title('Grid power (+ discharge)'); legend('dispatch', 'grid', 'Location', 'best'); grid on

ax(2); plot(h, R.stack.SOC*100, 'b', 'LineWidth', 1.2);
ylabel('%'); title('State of charge (iron as Fe)'); ylim([0 100]); grid on

ax(3); plot(h, R.stack.V_cell, 'b', h, R.stack.E_ocv, 'k:', 'LineWidth', 1.2);
ylabel('V'); title('Cell voltage'); legend('terminal', 'OCV', 'Location', 'best'); grid on

ax(4); plot(h, R.therm.T_stack - C, 'r', h, R.therm.T_loop - C, 'm', h, R.therm.T_encl - C, 'g', ...
            h, R.scn.T_amb - C, 'k:', 'LineWidth', 1.2);
ylabel('C'); title('Temperatures'); legend('stack', 'electrolyte loop', 'enclosure', 'ambient', 'Location', 'best'); grid on

ax(5); plot(h, R.stack.Q_heat/1e3, 'r', h, R.therm.Q_cooler/1e3, 'b', h, R.air.Q_evap/1e3, 'c', ...
            h, R.therm.P_heater/1e3, 'm', 'LineWidth', 1.2);
ylabel('kW'); title('Heat'); legend('cell heat', 'dry cooler', 'evaporation', 'heater', 'Location', 'best'); grid on

ax(6); plot(h, 100*R.air.x_O2, 'b', h, 100*R.air.H2_LFL, 'r', 'LineWidth', 1.2);
ylabel('%'); title('Cathode exhaust'); legend('O2 [vol %]', 'H2 [% of LFL]', 'Location', 'best'); grid on

ax(7); plot(h, R.elec.level, 'b', 'LineWidth', 1.2);
ylabel('m'); title(sprintf('Electrolyte tank level (KOH %.1f..%.1f mol/L)', min(R.elec.c_KOH), max(R.elec.c_KOH))); grid on

ax(8); plot(h, R.air.P_blower/1e3, h, R.elec.P_pump/1e3, h, R.therm.P_fan/1e3, h, R.therm.P_heater/1e3, ...
            h, R.pcs.P_loss/1e3, 'LineWidth', 1.2);
ylabel('kW'); title('Auxiliaries and PCS losses'); legend('blower', 'pump', 'cooler fans', 'heater', 'PCS loss', 'Location', 'best'); grid on

ax(9); plot(h, R.stack.eta_act, h, R.stack.eta_ohm, h, R.stack.eta_conc, h, R.stack.V_rc, 'LineWidth', 1.2);
ylabel('V'); title('Overpotentials per cell (+ discharge)'); legend('activation', 'ohmic', 'O2 transport', 'RC', 'Location', 'best'); grid on
for k = 1:9, subplot(3,3,k); xlabel('time [h]'); xlim([0 h(end)]); end

% energy summary
dt = [0; diff(R.t)];
Eo = sum(max(R.pcs.P_grid, 0).*dt)/3.6e9;  Ei = -sum(min(R.pcs.P_grid, 0).*dt)/3.6e9;
s = sprintf('%s   delivered %.1f MWh, absorbed %.1f MWh', ttl, Eo, Ei);
if Ei > 0, s = sprintf('%s, round trip %.1f %% (SOC %.0f%% -> %.0f%%)', s, 100*Eo/Ei, 100*R.stack.SOC(1), 100*R.stack.SOC(end)); end
try
    sgtitle(s);
catch
    annotation('textbox', [0 0.96 1 0.04], 'String', s, 'EdgeColor', 'none', 'HorizontalAlignment', 'center');
end
end

