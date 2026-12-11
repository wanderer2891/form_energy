"""Preview plots of the Python reference runs (same panels as fe_plot_results.m)."""
import sys, os
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

C = ['#257de0', '#f47230', '#00b894', '#f2a600', '#ee7fac', '#008a17', '#6a4ce2']
INK, INK2 = '#191919', '#666666'
plt.rcParams.update({'font.size': 9, 'axes.edgecolor': '#cccccc', 'axes.labelcolor': INK2,
                     'xtick.color': INK2, 'ytick.color': INK2, 'axes.titlecolor': INK,
                     'axes.grid': True, 'grid.color': '#eeeeee', 'lines.linewidth': 2,
                     'legend.frameon': False, 'legend.fontsize': 8})

def plot(npz, title, png):
    d = np.load(npz); g = lambda k: d[k]
    h = g('t') / 3600; K = 273.15
    fig, axs = plt.subplots(3, 3, figsize=(16, 10), constrained_layout=True)
    def panel(ax, series, ylabel, ttl):
        for i, (lab, y, *st) in enumerate(series):
            ax.plot(h, y, color=st[0] if st else C[i], ls='--' if st else '-', lw=1.5 if st else 2, label=lab)
        ax.set_ylabel(ylabel); ax.set_title(ttl, loc='left', fontsize=10); ax.set_xlim(0, h[-1]); ax.set_xlabel('time [h]')
        if len(series) > 1: ax.legend(loc='best')
    a = axs.ravel()
    panel(a[0], [('grid', g('pcs.P_grid') / 1e6), ('dispatch request', g('scn.P_dispatch') / 1e6, INK2)], 'MW', 'Grid power (+ discharge)')
    panel(a[1], [('SOC', 100 * g('stack.SOC'))], '%', 'State of charge (iron as Fe)'); a[1].set_ylim(0, 100)
    panel(a[2], [('terminal', g('stack.V_cell')), ('open circuit', g('stack.E_ocv'), INK2)], 'V', 'Cell voltage')
    panel(a[3], [('stack', g('therm.T_stack') - K), ('electrolyte loop', g('therm.T_loop') - K),
                 ('enclosure', g('therm.T_encl') - K), ('ambient', g('scn.T_amb') - K, INK2)], '°C', 'Temperatures')
    panel(a[4], [('cell heat', g('stack.Q_heat') / 1e3), ('dry cooler', g('therm.Q_cooler') / 1e3),
                 ('evaporation', g('air.Q_evap') / 1e3), ('heater', g('therm.P_heater') / 1e3)], 'kW', 'Heat flows')
    panel(a[5], [('O2 [vol %]', 100 * g('air.x_O2')), ('H2 [% of LFL]', 100 * g('air.H2_LFL'))], '%', 'Cathode exhaust')
    panel(a[6], [('tank level', g('elec.level'))], 'm',
          f"Electrolyte tank level (KOH {g('elec.c_KOH').min():.1f}–{g('elec.c_KOH').max():.1f} mol/L)")
    panel(a[7], [('blower', g('air.P_blower') / 1e3), ('pump', g('elec.P_pump') / 1e3), ('cooler fans', g('therm.P_fan') / 1e3),
                 ('heater', g('therm.P_heater') / 1e3), ('PCS loss', g('pcs.P_loss') / 1e3)], 'kW', 'Auxiliaries and PCS losses')
    panel(a[8], [('activation', g('stack.eta_act')), ('ohmic', g('stack.eta_ohm')), ('O2 transport', g('stack.eta_conc')),
                 ('RC (diffusion)', g('stack.V_rc'))], 'V', 'Overpotentials per cell (+ discharge)')
    t = g('t'); dt = np.diff(t, prepend=t[0]); P = g('pcs.P_grid')
    Eo = np.sum(np.clip(P, 0, None) * dt) / 3.6e9; Ei = -np.sum(np.clip(P, None, 0) * dt) / 3.6e9
    fig.suptitle(f"{title}: delivered {Eo:.1f} MWh, absorbed {Ei:.1f} MWh, round trip {100*Eo/Ei:.1f} %  "
                 f"(SOC {100*g('stack.SOC')[0]:.0f} % → {100*g('stack.SOC')[-1]:.0f} %)  [Python reference]",
                 color=INK, fontsize=12, x=0.01, ha='left')
    fig.savefig(png, dpi=90); plt.close(fig)

if __name__ == '__main__':
    res = sys.argv[1]
    for n in sys.argv[2:]:
        plot(os.path.join(res, f'ref_{n}.npz'), n, os.path.join(res, f'ref_{n}.png'))
        print('plotted', n)
