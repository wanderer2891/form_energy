"""Python port of the iron-air plant reference model (fe_core_*.m, fe_ctrl_step.m).

Line-by-line mirror of the MATLAB core used inside the Simulink MATLAB
Function blocks, so the physics can be checked without MATLAB. Parameters
come from the MATLAB parameter file itself, exported to JSON by
export_params.m (run in MATLAB or GNU Octave), so there is one source of
truth for the numbers.

Usage:
    python3 fe_reference.py params_nominal.json [out_prefix]
"""
import json
import math
import sys

import numpy as np


class S(dict):
    """dict with attribute access (mirrors MATLAB structs)."""
    __getattr__ = dict.__getitem__

    def __setattr__(self, k, v):
        self[k] = v


def to_s(o):
    if isinstance(o, dict):
        return S({k: to_s(v) for k, v in o.items()})
    if isinstance(o, list):
        return np.array(o, dtype=float)
    return o


def interp1(xp, fp, x):
    return float(np.interp(x, xp, fp))


# ---------------------------------------------------------------- scenario
def core_scn(t, FE):
    sc = FE.scn
    y = S()
    y.t_h = t / 3600
    y.P_dispatch = interp1(sc.t_bp, sc.P_bp, min(max(t, sc.t_bp[0]), sc.t_bp[-1]))
    y.T_amb = sc.T_mean - sc.T_amp * math.cos(2 * math.pi * (t / 3600 - 5) / 24)
    y.RH = sc.RH
    y.blower_health = sc.health_fault if t >= sc.t_fault else 1.0
    return y


def elec_props(m_w, FE):
    e = FE.elec
    m_w = max(m_w, 1)
    w = e.m_KOH / (e.m_KOH + m_w)
    rho = 1000 + e.rho_k * w
    c = w * rho / FE.c.M_KOH / 1000
    a_w = max(1 - e.aw_k * w, 0.2)
    V = (e.m_KOH + m_w) / rho
    return w, rho, c, a_w, V


def psat(T):
    Tc = T - 273.15
    return 610.94 * math.exp(17.625 * Tc / (Tc + 243.04))


def arrh(Ea, T, Tref, R):
    return math.exp(-Ea / R * (1 / T - 1 / Tref))


# ---------------------------------------------------------------- stack
def stack_ecm(SOC, I, T, xO2, c_KOH, FE):
    s = FE.stack; F = FE.c.F; R = FE.c.R
    T = max(T, 230); xO2 = max(xO2, 1e-3); SOCc = min(max(SOC, 0), 1)
    i = I / s.A
    E_ocv = (s.E0 + interp1(s.ocv_soc, s.ocv_dE, SOCc) + s.dEdT * (T - s.T_ref)
             + R * T / (4 * F) * math.log(xO2 / FE.c.x_O2_air))
    b = R * T / (s.alpha * F)
    if i >= 0:
        i0c = s.i0_orr * arrh(s.Ea_orr, T, s.T_ref, R) * (xO2 / FE.c.x_O2_air) ** s.gamma_o2
        i0a = s.i0_feox * arrh(s.Ea_fe, T, s.T_ref, R)
        eta_act = b * math.asinh(i / (2 * i0c)) + b * math.asinh(i / (2 * i0a))
        i_lim = s.k_lim * xO2 * arrh(15e3, T, s.T_ref, R)
        eta_conc = -R * T / (4 * F) * math.log(max(1 - i / i_lim, 1e-3))
    else:
        ic = -i
        eta_act = -(b * math.asinh(ic / (2 * s.i0_oer * arrh(s.Ea_oer, T, s.T_ref, R)))
                    + b * math.asinh(ic / (2 * s.i0_ferd * arrh(s.Ea_fe, T, s.T_ref, R))))
        eta_conc = 0.0
    f_c = max(1 - s.k_c * (c_KOH - s.c_opt) ** 2, 0.3)
    ASR = s.ASR0 / (arrh(s.Ea_ohm, T, s.T_ref, R) * f_c) + s.ASR_pass0 * math.exp(-SOCc / s.soc_pass)
    R0 = ASR / s.A
    R1 = s.ASR1 / s.A
    C1 = s.tau1 / R1
    return E_ocv - eta_act - eta_conc, R0, R1, C1, E_ocv, eta_act, eta_conc


def core_stack(x, I, T, xO2, m_w, FE):
    s = FE.stack; F = FE.c.F; N = FE.plant.N_cells
    SOC, V_rc = x
    c_KOH = elec_props(m_w, FE)[2]
    E_eff, R0, R1, C1, E_ocv, eta_act, eta_conc = stack_ecm(SOC, I, T, xO2, c_KOH, FE)
    V = E_eff - I * R0 - V_rc
    I_sd = s.ksd0 * arrh(s.Ea_sd, max(T, 230), s.T_ref, FE.c.R) * max(SOC, 0) * s.Q_C
    if I < 0:
        eta_c = min(max(s.etac0 - s.etac_T * (T - s.T_ref) - s.her_k * math.exp((SOC - 1) / s.her_w), 0.05), 1)
        I_fe = eta_c * I
        nw = -I / F * (0.5 - eta_c)
        nh = (1 - eta_c) * (-I) / (2 * F)
    else:
        eta_c = 1.0; I_fe = I; nw = I / (2 * F); nh = 0.0
    nw += I_sd / F
    nh += I_sd / (2 * F)
    y = S(SOC=SOC, V_cell=V, V_string=V * FE.plant.N_series, I_cell=I, i_mAcm2=I / s.A / 10,
          E_ocv=E_ocv, eta_act=eta_act, eta_conc=eta_conc, eta_ohm=I * R0, V_rc=V_rc, eta_c=eta_c,
          Q_heat=N * I * (s.E_tn - V), n_O2=N * I / (4 * F), n_H2=N * nh, n_H2O=N * nw, P_cells=N * I * V)
    dx = np.array([-(I_fe + I_sd) / s.Q_C, I / C1 - V_rc / (R1 * C1)])
    return y, dx


# ---------------------------------------------------------------- air
def core_air(x, T_stack, stk, m_w, scn, cmd, FE):
    a = FE.air; c = FE.c
    mdot = max(x[0], 0); xO2 = x[1]; xH2 = x[2]
    n_in = mdot / c.M_air
    n_out = max(n_in - stk.n_O2 + stk.n_H2, 1e-6)
    N_gas = c.p_atm * a.V_gas / (c.R * T_stack)
    a_w = elec_props(m_w, FE)[3]
    pw_in = scn.RH * psat(scn.T_amb)
    pw_out = a_w * psat(T_stack)
    n_w_in = n_in * pw_in / (c.p_atm - pw_in)
    n_w_out = n_out * pw_out / (c.p_atm - pw_out)
    m_evap = (n_w_out - n_w_in) * c.M_w
    rho_air = c.p_atm * c.M_air / (c.R * scn.T_amb)
    dp = a.dp0 + a.dp_nom * (mdot / a.mdot_max) ** 2
    P_blow = mdot * dp / (rho_air * a.eta) + a.P_idle
    y = S(mdot_air=mdot, x_O2=xO2, x_H2=xH2,
          **{'lambda': min(n_in * c.x_O2_air / max(stk.n_O2, 1e-6), 99)},
          P_blower=P_blow, m_evap=m_evap, Q_evap=m_evap * c.h_fg,
          Q_air=mdot * c.cp_air * (T_stack - scn.T_amb), H2_LFL=xH2 / 0.04)
    cap = a.mdot_max * scn.blower_health
    mcmd = min(max(cmd.mdot_air_cmd, 0), cap)
    dx = np.array([(mcmd - x[0]) / a.tau,
                   (n_in * c.x_O2_air - stk.n_O2 - n_out * xO2) / N_gas,
                   (stk.n_H2 - n_out * xH2) / N_gas])
    return y, dx


# ---------------------------------------------------------------- electrolyte
def core_elec(x, stk, air, cmd, FE):
    e = FE.elec
    m_w = x[0]; Vdot = max(x[1], 0)
    w, rho, c, a_w, V = elec_props(m_w, FE)
    V_tank = V - e.V_cells
    dp = e.dp_nom * (Vdot / e.Vdot_max) ** 2
    mk = min(max(cmd.valve_makeup, 0), 1) * e.mdot_makeup
    m_cons = stk.n_H2O * FE.c.M_w + air.m_evap
    y = S(m_w=m_w, w_KOH=w, c_KOH=c, a_w=a_w, rho=rho, V_tank=V_tank, level=V_tank / e.A_tank,
          Vdot=Vdot, mdot_elec=rho * Vdot, P_pump=Vdot * dp / e.eta_pump, mdot_makeup=mk, m_cons=m_cons)
    Vcmd = min(max(cmd.u_pump, 0), 1) * e.Vdot_max
    return y, np.array([mk - m_cons, (Vcmd - x[1]) / e.tau_pump])


# ---------------------------------------------------------------- thermal
def core_therm(x, stk, air, el, cmd, scn, FE):
    t = FE.therm; c = FE.c
    Ts, Tl, Te = x; Ta = scn.T_amb
    C_l = max(el.mdot_elec * FE.elec.cp, 1)
    eps_int = 1 - math.exp(-t.UA_int / C_l)
    Q_s2l = eps_int * C_l * (Ts - Tl)
    u = min(max(cmd.u_fan, 0), 1)
    C_a = max(u * t.mdot_fan_max * c.cp_air, 1e-3)
    Cmin = min(C_l, C_a); Cmax = max(C_l, C_a); Cr = Cmin / Cmax
    NTU = t.UA_hx * math.sqrt(u) / Cmin
    if abs(1 - Cr) < 1e-6:
        eps = NTU / (1 + NTU)
    else:
        eps = (1 - math.exp(-NTU * (1 - Cr))) / (1 - Cr * math.exp(-NTU * (1 - Cr)))
    Q_cool = eps * Cmin * (Tl - Ta) + t.UA_nat * (Tl - Ta)
    P_heat = min(max(cmd.u_heater, 0), 1) * t.P_heater_max
    Q_mk = el.mdot_makeup * c.cp_w * (Tl - Ta)
    Q_s2e = t.UA_se * (Ts - Te)
    Q_e2a = t.UA_ea * (Te - Ta)
    y = S(T_stack=Ts, T_loop=Tl, T_encl=Te, Q_s2l=Q_s2l, Q_cooler=Q_cool, Q_s2e=Q_s2e, Q_e2a=Q_e2a,
          P_fan=t.P_fan_max * u ** 3, P_heater=P_heat)
    y.Q_net_stack = stk.Q_heat - air.Q_evap - air.Q_air - Q_s2l
    y.Q_net_loop = Q_s2l + P_heat - Q_cool - Q_mk
    y.Q_net_encl = t.P_internal - Q_e2a
    dx = np.array([(y.Q_net_stack - Q_s2e) / t.C_stack, y.Q_net_loop / t.C_loop,
                   (y.Q_net_encl + Q_s2e) / t.C_encl])
    return y, dx


# ---------------------------------------------------------------- PCS
def core_pcs(x, stk, P_aux, cmd, FE):
    p = FE.pcs; Np = FE.plant.N_par
    I = x[0]
    P_dc = Np * stk.V_string * I
    P_loss = p.P_loss0 + p.k1 * abs(P_dc) + p.k2 * P_dc ** 2
    P_ac = P_dc - P_loss
    y = S(I_string=I, I_dc=Np * I, V_dc=stk.V_string, P_dc=P_dc, P_loss=P_loss, P_ac=P_ac,
          P_aux=P_aux, P_grid=P_ac - P_aux)
    I_ref = cmd.P_dc_cmd / (Np * max(stk.V_string, 1))
    I_ref = min(max(I_ref, -p.I_max), p.I_max)
    return y, np.array([(I_ref - I) / p.tau_i])


def plant_outputs(X, cmd, scn, FE):
    stk, ds = core_stack(X['stack'], X['pcs'][0], X['therm'][0], X['air'][1], X['elec'][0], FE)
    air, da = core_air(X['air'], X['therm'][0], stk, X['elec'][0], scn, cmd, FE)
    el, de = core_elec(X['elec'], stk, air, cmd, FE)
    th, dt = core_therm(X['therm'], stk, air, el, cmd, scn, FE)
    P_aux = air.P_blower + el.P_pump + th.P_fan + th.P_heater + FE.pcs.P_ctrl
    pcs, dp = core_pcs(X['pcs'], stk, P_aux, cmd, FE)
    return stk, pcs, air, el, th, dict(stack=ds, pcs=dp, air=da, elec=de, therm=dt)


MEAS = ['SOC', 'V_cell', 'I_string', 'T_stack', 'T_loop', 'T_encl', 'x_O2', 'x_H2', 'mdot_air',
        'P_grid', 'P_aux', 'P_dc', 'm_w', 'c_KOH', 'level', 'Vdot']


def meas_vec(stk, pcs, air, el, th):
    return np.array([stk.SOC, stk.V_cell, pcs.I_string, th.T_stack, th.T_loop, th.T_encl, air.x_O2,
                     air.x_H2, air.mdot_air, pcs.P_grid, pcs.P_aux, pcs.P_dc, el.m_w, el.c_KOH,
                     el.level, el.Vdot])


def meas_pack(z):
    return S(zip(MEAS, z))


# ---------------------------------------------------------------- controller
def ramp(x, a, b):
    return min(max((x - a) / (b - a), 0), 1)


def ctrl_init():
    return S(int_fan=0.0, int_P=0.0, heater=0.0, u_heat=0.0, makeup=0.0, mode=0)


def ctrl_step(cs, m, scn, FE):
    k = FE.ctrl; c = FE.c; Ts = k.Ts; N = FE.plant.N_cells
    P_req = scn.P_dispatch
    d_T = ramp(m.T_stack, k.T_min, k.T_lo) * ramp(-m.T_stack, -k.T_max, -k.T_hi)
    if P_req > 1e3:
        der = (ramp(m.SOC, k.SOC_min, k.SOC_lo) * ramp(m.V_cell, k.V_min, k.V_lo) * d_T
               * ramp(m.x_O2, k.x_O2_cut, k.x_O2_min))
        P_lim = FE.plant.P_dis_rated
    elif P_req < -1e3:
        der = (ramp(-m.SOC, -k.SOC_max, -k.SOC_hi) * ramp(-m.V_cell, -k.V_max, -k.V_hi) * d_T
               * ramp(-m.x_H2, -k.x_H2_cut, -k.x_H2_max))
        P_lim = FE.plant.P_ch_rated
    else:
        der = 0.0; P_lim = 0.0
    P_target = min(max(P_req, -P_lim), P_lim) * der
    mode = (1 if P_target > 0 else 2) if abs(P_target) > 1e3 else 0
    if mode != cs.mode:
        cs.int_P = 0.0
    if mode == 0:
        P_dc_cmd = 0.0; cs.int_P = 0.0
    else:
        P_ac = P_target + m.P_aux
        P_dc = P_ac
        for _ in range(3):
            P_dc = P_ac + FE.pcs.P_loss0 + FE.pcs.k1 * abs(P_dc) + FE.pcs.k2 * P_dc ** 2
        e_P = P_target - m.P_grid
        cs.int_P = min(max(cs.int_P + k.Ki_P * e_P * Ts, -0.1 * P_lim), 0.1 * P_lim)
        P_dc_cmd = P_dc + k.Kp_P * e_P + cs.int_P
    I = m.I_string
    n_O2 = N * max(I, 0) / (4 * c.F)
    mdot_O2 = k['lambda'] * n_O2 / c.x_O2_air * c.M_air
    if m.x_O2 < k.x_O2_min + 0.02 and mode == 1:
        mdot_O2 *= (1 + 10 * (k.x_O2_min + 0.02 - m.x_O2))
    I_sd_est = FE.stack.ksd0 * m.SOC * FE.stack.Q_C * math.exp(-FE.stack.Ea_sd / c.R * (1 / m.T_stack - 1 / FE.stack.T_ref))
    n_H2_est = N * (max(-I, 0) * 0.2 + I_sd_est) / (2 * c.F)
    mdot_H2 = n_H2_est / k.x_H2_max * c.M_air * (1 + 5 * max(m.x_H2 / k.x_H2_max - 0.8, 0))
    mdot_air_cmd = max(k.mdot_air_min, mdot_O2, mdot_H2)
    e_T = m.T_stack - k.T_set
    u_unsat = k.Kp_fan * e_T + cs.int_fan + k.Ki_fan * e_T * Ts
    if (u_unsat < 1 or e_T < 0) and (u_unsat > 0 or e_T > 0):
        cs.int_fan += k.Ki_fan * e_T * Ts
    cs.int_fan = min(max(cs.int_fan, 0), 1)
    u_fan = min(max(k.Kp_fan * e_T + cs.int_fan, 0), 1)
    if m.T_stack < k.T_heat_on:
        cs.heater = 1.0
    elif m.T_stack > k.T_heat_off:
        cs.heater = 0.0
    if cs.heater > 0.5:
        u_fan = 0.0; cs.int_fan = 0.0
    cs.u_heat = min(max(cs.u_heat + np.sign(cs.heater - cs.u_heat) * Ts / k.t_heat_ramp, 0), 1)
    if abs(cs.u_heat - cs.heater) < Ts / k.t_heat_ramp:
        cs.u_heat = cs.heater
    if mode == 0 and cs.heater < 0.5:
        u_pump = max(k.u_pump_idle, u_fan)
    else:
        u_pump = max(k.u_pump_min, u_fan)
    target = FE.elec.m_w_full - (1 - m.SOC) * FE.elec.dm_w_dSOC
    if m.m_w < target - k.mw_band:
        cs.makeup = 1.0
    elif m.m_w > target:
        cs.makeup = 0.0
    cs.mode = mode
    cmd = S(P_dc_cmd=P_dc_cmd, P_grid_target=P_target, mdot_air_cmd=mdot_air_cmd, u_pump=u_pump,
            u_fan=u_fan, u_heater=cs.u_heat, valve_makeup=cs.makeup, mode=mode, derate=der)
    return cmd, cs


# ---------------------------------------------------------------- solver
def reference_sim(FE, dt=1.0):
    Ts = FE.ctrl.Ts; nsub = max(round(Ts / dt), 1); h = Ts / nsub
    X = {k: np.atleast_1d(np.array(v, dtype=float)).copy() for k, v in FE.x0.items()}
    cs = ctrl_init()
    cmd0 = S(P_dc_cmd=0, P_grid_target=0, mdot_air_cmd=FE.ctrl.mdot_air_min, u_pump=FE.ctrl.u_pump_idle,
             u_fan=0, u_heater=0, valve_makeup=0, mode=0, derate=0)
    stk, pcs, air, el, th, _ = plant_outputs(X, cmd0, core_scn(0, FE), FE)
    zs = meas_vec(stk, pcs, air, el, th)
    log = {}
    next_log = 0.0
    n_steps = int(round(FE.sim.t_end / Ts))
    keys = ['stack', 'pcs', 'air', 'elec', 'therm']

    def deriv(X, zs, cmd, scn):
        stk, pcs, air, el, th, dx = plant_outputs(X, cmd, scn, FE)
        dx['sens'] = (meas_vec(stk, pcs, air, el, th) - zs) / FE.sens.tau
        return dx, dict(stack=stk, pcs=pcs, air=air, elec=el, therm=th, scn=scn)

    for ks in range(n_steps):
        t = ks * Ts
        cmd, cs = ctrl_step(cs, meas_pack(zs), core_scn(t, FE), FE)
        for j in range(nsub):
            tj = t + j * h
            k1, out = deriv(X, zs, cmd, core_scn(tj, FE))
            if tj >= next_log - 1e-9:
                log.setdefault('t', []).append(tj)
                for g, s in out.items():
                    for f, v in s.items():
                        log.setdefault(g, {}).setdefault(f, []).append(v)
                for f, v in cmd.items():
                    log.setdefault('cmd', {}).setdefault(f, []).append(v)
                for f, v in meas_pack(zs).items():
                    log.setdefault('meas', {}).setdefault(f, []).append(v)
                next_log += FE.log.Ts
            Xp = {k: X[k] + h * k1[k] for k in keys}
            k2, _ = deriv(Xp, zs + h * k1['sens'], cmd, core_scn(tj + h, FE))
            X = {k: X[k] + h / 2 * (k1[k] + k2[k]) for k in keys}
            zs = zs + h / 2 * (k1['sens'] + k2['sens'])
    out = {'t': np.array(log['t'])}
    for g, d in log.items():
        if g != 't':
            out[g] = {f: np.array(v) for f, v in d.items()}
    return out


def load_params(path):
    with open(path) as f:
        return to_s(json.load(f))


if __name__ == '__main__':
    FE = load_params(sys.argv[1])
    R = reference_sim(FE)
    prefix = sys.argv[2] if len(sys.argv) > 2 else 'ref'
    np.savez_compressed(prefix + '.npz', t=R['t'],
                        **{f'{g}.{f}': v for g, d in R.items() if g != 't' for f, v in d.items()})
    print('saved', prefix + '.npz')
