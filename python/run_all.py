"""Run the Python reference for every scenario, save .npz and print KPIs."""
import sys, os, time
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fe_reference as f

def kpis(R, FE):
    t = R['t']; dt = np.diff(t, prepend=t[0])
    Pg = R['pcs']['P_grid']; dis = Pg > 0
    E_out = np.sum(np.clip(Pg, 0, None) * dt) / 3.6e9   # MWh
    E_in = -np.sum(np.clip(Pg, None, 0) * dt) / 3.6e9
    Tst = R['therm']['T_stack'] - 273.15
    disp = R['scn']['P_dispatch']
    act = (disp > 0)
    err = np.abs(Pg - disp)[act] / FE.plant.P_dis_rated
    return dict(E_out_MWh=E_out, E_in_MWh=E_in,
                T_min=Tst.min(), T_max=Tst.max(),
                SOC_min=R['stack']['SOC'].min(), SOC_end=R['stack']['SOC'][-1],
                V_dis_mean=R['stack']['V_cell'][(R['stack']['I_cell'] > 5)].mean() if np.any(R['stack']['I_cell'] > 5) else np.nan,
                V_ch_mean=R['stack']['V_cell'][(R['stack']['I_cell'] < -5)].mean() if np.any(R['stack']['I_cell'] < -5) else np.nan,
                xO2_min_dis=R['air']['x_O2'][R['stack']['I_cell'] > 5].min() if np.any(R['stack']['I_cell'] > 5) else np.nan,
                H2_max_pct=100 * R['air']['x_H2'].max(),
                dis_hours_at_rated=np.sum(dt[np.abs(Pg - 1.5e6) < 0.02 * 1.5e6]) / 3600,
                Paux_mean_kW=R['pcs']['P_aux'].mean() / 1e3,
                makeup_t=np.sum((R['cmd']['valve_makeup'] > 0.5) * dt) * FE.elec.mdot_makeup / 1e3,
                level_min=R['elec']['level'].min(), level_max=R['elec']['level'].max(),
                c_KOH_min=R['elec']['c_KOH'].min(), c_KOH_max=R['elec']['c_KOH'].max())

if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', 'results')
    os.makedirs(out, exist_ok=True)
    names = sys.argv[2:] or ['nominal', 'hot', 'cold', 'blower_fault']
    for n in names:
        FE = f.load_params(os.path.join(here, f'params_{n}.json'))
        t0 = time.time(); R = f.reference_sim(FE); el = time.time() - t0
        np.savez_compressed(os.path.join(out, f'ref_{n}.npz'), t=R['t'],
            **{f'{g}.{k}': v for g, d in R.items() if g != 't' for k, v in d.items()})
        print(f'== {n} ({el:.0f} s)')
        for k, v in kpis(R, FE).items():
            print(f'   {k:20s} {v:10.3f}')
