# HANDOFF: Form Energy iron-air plant simulation

Start here. This file replaces the long chat history. Read it, then `README.md` for the full physics write-up.

- **Local copy (Julien):** `C:\DEV\form_energy`
- **Repo:** https://github.com/wanderer2891/form_energy (default branch `work-12-10-2026`)
- **Status (2026-12-11):** builds and runs in Julien's MATLAB (R2023b, Simscape port cache `cache/ssports_2023b.mat`). Nominal, hot and blower-fault scenarios pass all requirements. Cold fails REQ-T-01 (see open items).

## What it is

A 1.5 MW / 150 MWh (100 h) iron-air storage power block, modeled in MATLAB/Simulink/Simscape and **generated entirely by script** (`fe_build_model`). Delete `models/FormEnergyPlant.slx`, rebuild, and you get the same model. Purpose: portfolio demo for a Form Energy Modeling Engineer role (concept deck: `Form_Energy_Modeling_Demo_Concept.pptx`, in the project files, not in the repo).

Parameters are engineering estimates from public iron-air chemistry, not Form data. `[CAL]` tags in `fe_params.m` mark calibration targets.

## Architecture

```
Scenario --ScnBus--> Controller (discrete, Ts = 10 s) --CmdBus--> Plant --MeasBus--+
                         ^                                                          |
                         +----------------------------------------------------------+
Plant: Stack (variant: native | Simscape) -> Air -> Electrolyte -> Thermal (variant: native | Simscape) -> PCS
       Sensors (first-order lags) -> MeasBus
```

- Each component subsystem = Integrator (states `X`) + MATLAB Function `out` (`y = h(x,u)`) + MATLAB Function `dx` (`dx = f(x,u)`). Both call `core/fe_core_<component>.m`, so equations live in one place and are shared by Simulink, the pure-MATLAB reference solver and the Python port.
- Components read each other's outputs only in the order stack -> air -> electrolyte -> thermal -> PCS (no algebraic loops). Sensor lags and the discrete controller close the loop.
- Variant control variables: `FE_VAR_STACK`, `FE_VAR_THERM` (1 = native, 2 = Simscape).
- Plant: 25 parallel strings x 800 cells in series (20,000 cells, 2 m^2, 9,500 Ah). "String current" = current through one string; DC current = 25 x I_string.
- **PCS** = Power Conversion System (DC/DC + grid inverter + auxiliaries), averaged model. Its one state is `I_string`; `dx = dI/dt = (I_ref - I)/tau_i`, a first-order current-loop lag with `I_ref = P_dc_cmd / (Np * V_string)`, clamped to +-I_max.
- **Simscape parts:** stack electrical network (Controlled Voltage Source -> R0 -> R1||C1 -> Controlled Current Source, voltage sensor gives V_string) and 3-node thermal network (Thermal Masses, convection, controlled heat-flow sources). Foundation library only. Port order is probed, not guessed (`build/fe_ss_ports.m`, cached per release in `cache/`).
- **Identifying Simscape blocks:** `BlockType` is always `SimscapeBlock`. Use `ComponentPath` (e.g. `foundation.electrical.elements.resistor`) or `ReferenceBlock` (library path). Show on canvas with Block Annotation `%<ComponentPath>`, or filter with `find_system(gcs,'ComponentPath',...)`.

## Files

| Path | Role |
|---|---|
| `fe_params.m` | All parameters, struct `FE`, SI units, kelvin |
| `fe_scenario.m` | Dispatch, ambient, faults, initial SOC/T per scenario |
| `fe_build_model.m` | Build script (whole model, buses, variants, logging) |
| `fe_run.m` | Run script: Simulink or reference engine, plots, requirement check |
| `fe_define_buses.m` | Bus objects generated from core function outputs |
| `fe_check_requirements.m` | REQ-T-01, REQ-A-02, REQ-P-03, REQ-S-04 |
| `fe_verify_variants.m` | Native vs Simscape vs reference comparison |
| `fe_configure_realtime.m` | Fixed-step, local Simscape solver, ERT target |
| `fe_plot_results.m`, `fe_collect.m`, `fe_setup.m` | Plots, logging to struct, path setup |
| `core/` | Physics (`fe_core_*`), controller (`fe_ctrl_*`), reference solver (`fe_reference_sim`) |
| `build/` | Block builders, Simscape helpers, port prober |
| `python/` | Python mirror of the reference solver, scenario runner, plots |
| `results/` | Reference results `.npz` (preview `.png` plots are in the project files copy) |
| `models/FormEnergyPlant.slx` | Generated model (regenerate with `fe_build_model`) |

## How to build and run

```matlab
cd C:\DEV\form_energy
fe_setup
R = fe_run('short', 'Engine','reference');   % no Simulink, quick sanity check
mdl = fe_build_model();                       % builds models/FormEnergyPlant.slx (Simscape if licensed)
R = fe_run('nominal');                        % Simulink run + 9-panel plot + requirement table
fe_verify_variants('short')                   % native vs Simscape vs reference
```

Options: `fe_build_model('Simscape','off')` for Simulink-only; `fe_run('cold','Rebuild',true)` to force a rebuild.

## Scenarios and results (10 days each, reference solver)

| Scenario | Setup | Rated hours | Round trip | Stack T | Requirements |
|---|---|---|---|---|---|
| `nominal` | 25 +- 7 C ambient | 100.0 h | 43.5 % | 29-38 C | all pass |
| `hot` | 38 +- 8 C | 97.8 h (heat derate) | 42.6 % | 34-48 C | all pass |
| `cold` | -20 +- 5 C, starts at 8 C | 96.4 h (cold voltage derate) | 40.3 % | 8-33 C | **REQ-T-01 fails** |
| `blower_fault` | blower -65 % at 40 h | 100.0 h | (charge cut short) | 30-38 C | all pass |
| `short` | 14 h smoke test (6 h discharge, 6 h charge) | | | | |

Profile: 2 h idle, 100 h at 1.5 MW discharge, 4 h rest, 120 h at 3 MW charge, idle to 240 h.

Takeaways: ~0.8 MW of discharge heat drives the thermal design; H2 dilution on charge (not O2 on discharge) sizes the blower; water inventory swings ~55 t per cycle.

## Fixes so far

1. **Sensors algebraic loop (fixed, 2026-12-11).** The Sensors Integrator used an external initial-condition port, which has direct feedthrough and closed a loop plant -> sensors -> controller -> cmd -> plant; it also stopped Simulink from inferring the sensor vector size. Fix in `build_sensors` (`fe_build_model.m`): internal IC `FE.x0.sens`, and literal `[n 1]` sizes on the MATLAB Function data. Rebuild after pulling.

## Open items

1. **Cold start fails REQ-T-01** (`fe_scenario.m`, `cold`: `T0 = 8 C`). Dispatch begins at 2 h, before heaters bring the stack to 10 C (~10 h to reach 15 C). Options: add a preheat phase (controller holds dispatch until `T_stack >= 15 C`, or extend the initial idle period in the cold profile), or relax REQ-T-01 for cold sites.
2. Plain-Simulink placeholders that could become Simscape: electrolyte loop -> Thermal Liquid; cathode gas space -> Moist Air.
3. Supervisor -> Stateflow; components -> model references + data dictionary; Simulink Test harness with requirements links; calibration of `[CAL]` parameters with Simulink Design Optimization; code generation / FMU export. (Details: README "Next refinements".)

## Working notes for future threads

- Always write files into `C:\DEV\form_energy` (and commit to the repo). Files written only to the project's shared folder are hard for Julien to find.
- Keep the scripts as the source of truth: change a `.m` builder, then rebuild, rather than editing the `.slx` by hand.
