"""Python mirror of fe_check_requirements.m for the reference runs."""
import sys, os, numpy as np
def check(npz, P_rated=1.5e6):
    d = np.load(npz); t = d['t']
    dis = d['stack.I_cell'] > 1; Tc = d['therm.T_stack'] - 273.15
    rated = d['pcs.P_grid'] >= 0.95 * P_rated
    P_req = d['scn.P_dispatch']
    steps = t[1:][np.abs(np.diff(P_req)) > 1e3]
    settled = np.ones_like(t, bool)
    for s in steps: settled[(t >= s) & (t < s + 900)] = False
    trk = settled & (np.abs(P_req) > 1e3) & (d['cmd.derate'] > 0.999)
    err = np.abs(d['pcs.P_grid'] - P_req) / P_rated
    out = [('REQ-T-01', Tc[dis].min() >= 10 and Tc[dis].max() <= 50, f'{Tc[dis].min():.1f}..{Tc[dis].max():.1f} C'),
           ('REQ-A-02', d['air.lambda'][rated].min() >= 1.5 and d['air.x_O2'][rated].min() >= 0.10,
            f"lambda min {d['air.lambda'][rated].min():.2f}, xO2 min {100*d['air.x_O2'][rated].min():.1f} %"),
           ('REQ-P-03', err[trk].max() <= 0.02, f'max error {100*err[trk].max():.2f} % of rating'),
           ('REQ-S-04', d['air.x_H2'].max() < 0.01, f"max {100*d['air.x_H2'].max():.2f} vol%")]
    return out
if __name__ == '__main__':
    for n in sys.argv[2:]:
        print('==', n)
        for r in check(os.path.join(sys.argv[1], f'ref_{n}.npz')):
            print(f'  {r[0]}  {"pass" if r[1] else "FAIL"}  {r[2]}')
