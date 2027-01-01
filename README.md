# 8-bit ALU: Ripple-Carry vs Carry-Lookahead, from RTL to GDSII

An 8-bit synchronous ALU for low-power devices, designed in Verilog and taken all the way to a verified chip layout (GDSII) with open-source tools and the SkyWater SKY130 process.

The ALU was built twice. The two versions are identical except for the adder:

- **RCA**: ripple-carry adder, simple and small
- **CLA**: carry-lookahead adder, faster in theory

Both went through the same flow so that their speed, area and power could be compared fairly.

![Final GDSII layout](docs/images/final_gds_layout.png)

*Final layout: RCA version, 60% core utilization, 71.5 × 82.3 µm die.*

## Results at a glance

**Chosen design: RCA, 20 ns clock (50 MHz), 60% core utilization.**

| Metric | Final design |
|---|---|
| Core area | 3605.96 µm² |
| Standard cell area, including tap cells | 2742.63 µm² |
| Estimated power at 50 MHz | 201.56 µW |
| Worst setup slack, all corners | 13.91 ns |
| Worst hold slack, all corners | 0.106 ns |
| Estimated maximum frequency | 315 MHz typical, 166 MHz slow corner |
| DRC | 0 errors |
| LVS | Match |

The surprise was that the RCA beat the CLA on speed, area and power under the default area-focused synthesis. [Experiment A](#experiment-a-rca-vs-cla) explains why.

## Contents

- [Repository contents](#repository-contents)
- [What the ALU does](#what-the-alu-does)
- [Architecture](#architecture)
- [Functional verification](#functional-verification)
- [RTL-to-GDSII flow](#rtl-to-gdsii-flow)
- [Experiments](#experiments)
- [Timing and sign-off](#timing-and-sign-off)
- [Tools](#tools)
- [How to run](#how-to-run)
- [Limitations](#limitations)
- [Glossary](#glossary)

## Repository contents

| Path | Contents |
|---|---|
| `src/alu_8bit_rca.v` | ALU with the ripple-carry adder. Top module `alu_8bit_rca` |
| `src/alu_8bit_cla.v` | ALU with the carry-lookahead adder. Top module `alu_8bit_cla` |
| `tb/tb_alu_rca.v`, `tb/tb_alu_cla.v` | Directed self-checking testbenches, one per version |
| `tb/tb_alu_full.v` | Exhaustive testbench for either version, RTL or netlist |
| `tb/tb_power.v` | Random stimulus for the activity-based power estimate |
| `constraints/` | SDC timing constraints for 10, 20 and 40 ns clocks |
| `configs/` | LibreLane configuration for each run, listed below |
| `scripts/run_one.sh` | Runs LibreLane on one configuration |
| `scripts/summarize.py` | Prints the metrics used in the tables below from a finished run |
| `sta/` | Post-route timing and power analysis with OpenSTA |
| `results/C_rca_util60/` | Final layout (`alu_8bit_rca.gds`) and its LibreLane `metrics.csv` |
| `docs/images/` | Diagrams, simulation screenshots and layout pictures |

Each file in `configs/` is one run:

| Configuration | Design | Clock | Floorplan | Synthesis | Used in |
|---|---|---|---|---|---|
| `A_rca_20ns` | RCA | 20 ns | Fixed 7807 µm² core | `AREA 0` | Experiments A and B |
| `A_cla_20ns` | CLA | 20 ns | Fixed 7807 µm² core | `AREA 0` | Experiment A |
| `S_rca_delay0` | RCA | 20 ns | Fixed 7807 µm² core | `DELAY 0` | Experiment A, speed-focused |
| `S_cla_delay0` | CLA | 20 ns | Fixed 7807 µm² core | `DELAY 0` | Experiment A, speed-focused |
| `B_rca_10ns` | RCA | 10 ns | Fixed 7807 µm² core | `AREA 0` | Experiment B |
| `B_rca_40ns` | RCA | 40 ns | Fixed 7807 µm² core | `AREA 0` | Experiment B |
| `C_rca_util40` | RCA | 20 ns | 40% utilization | `AREA 0` | Experiment C |
| `C_rca_util50` | RCA | 20 ns | 50% utilization | `AREA 0` | Experiment C |
| `C_rca_util60` | RCA | 20 ns | 60% utilization | `AREA 0` | Experiment C, **final design** |

## What the ALU does

### Ports

| Port | Direction | Width | Purpose |
|---|---|---|---|
| `clk` | input | 1 | Clock, rising edge |
| `reset` | input | 1 | Synchronous reset, active high |
| `enable` | input | 1 | When 0, all registers hold their values |
| `A`, `B` | input | 8 each | Operands |
| `Sel` | input | 3 | Operation select |
| `Result` | output | 8 | Result |
| `Z`, `C`, `N`, `V` | output | 1 each | Zero, carry, negative and overflow flags |

### Operations

| `Sel` | Operation | Function | C flag | V flag |
|---|---|---|---|---|
| `000` | ADD | A + B | Carry out | Signed overflow |
| `001` | SUB | A − B | 1 = no borrow | Signed overflow |
| `010` | AND | A & B | 0 | 0 |
| `011` | OR | A \| B | 0 | 0 |
| `100` | XOR | A ^ B | 0 | 0 |
| `101` | NOT | ~A | 0 | 0 |
| `110` | LSL | A shifted left by one | A[7] | 0 |
| `111` | LSR | A shifted right by one | A[0] | 0 |

`Z` is 1 when the result is zero. `N` equals `Result[7]`.

## Architecture

![Top-level architecture](docs/images/architecture.png)

The design has two register stages:

1. The first rising clock edge captures `A`, `B` and `Sel`.
2. The second rising edge stores the result and flags.

A result therefore appears two clock edges after its inputs, and a new operation can start every cycle.

Subtraction reuses the adder. `B` is inverted and the carry-in is set to 1, which computes A + ~B + 1 = A − B.

### Version 1: ripple-carry adder (RCA)

![Ripple-carry adder](docs/images/ripple_carry_adder.png)

Eight full adders are chained. Each one waits for the carry from the one before it, so the slowest path runs through all eight.

### Version 2: carry-lookahead adder (CLA)

![Carry-lookahead adder](docs/images/carry_lookahead_adder.png)

Carries are calculated directly from *propagate* (`p = a ^ b`) and *generate* (`g = a & b`) signals, in two groups of four bits. Only `c4` passes between the groups. This needs more logic but should have a shorter carry path.

## Functional verification

Both versions passed every check with zero errors.

| Test | Coverage |
|---|---|
| Directed | 13 vectors covering every operation, carry, borrow, overflow, zero, reset and enable hold |
| Exhaustive | All 8 × 256 × 256 = 524,288 input combinations against an independent reference model, plus latency, reset and enable checks |

The exhaustive test was run on the RTL, the synthesized netlist and the routed netlist. Netlist simulations had no gate delays; timing was checked separately with static timing analysis.

### Directed test output

![Simulation output with all tests passed](docs/images/simulation_pass.png)

*Captured before the files were renamed: `alu_8bit.v` and `tb_alu_8bit.v` are identical to `src/alu_8bit_rca.v` and `tb/tb_alu_rca.v`.*

`ZCNV` lists the four flags in that order. Three lines worth reading, in hexadecimal:

| Operation | Result | Flags set | Meaning |
|---|---|---|---|
| `64 + 32` | `96` | N, V | 100 + 50 = 150 does not fit in signed 8 bits, so it overflows |
| `FF + 01` | `00` | Z, C | The sum wraps to zero and produces a carry |
| `0A − 19` | `F1` | N | The result is −15, and C = 0 shows a borrow |

### Waveforms

Main signals of the directed test, drawn from the simulation's VCD file:

![Directed test waveform](docs/images/waveform.png)

The same simulation in GTKWave, showing inputs, outputs and expected values:

![GTKWave, top-level signals](docs/images/gtkwave_top.png)

Internal signals, including the carry of each full adder in the ripple chain:

![GTKWave, internal adder signals](docs/images/gtkwave_internal.png)

## RTL-to-GDSII flow

```mermaid
flowchart LR
    A[Verilog RTL] --> B[Simulation] --> C[Synthesis] --> D[Floorplan and power grid] --> E[Placement] --> F[Clock tree] --> G[Routing] --> H[Timing, DRC, LVS] --> I[GDSII]
```

![Layout after each stage](docs/images/layout_stages.png)

Results for the final design at each stage:

| Stage | What happens | Result |
|---|---|---|
| Floorplan | Core sized for 60% utilization | 3605.96 µm² core |
| I/O placement | Pins placed on all four sides | 34 signal pins |
| Power grid and tap cells | met1 rails with met4 and met5 straps | 0 power grid violations |
| Placement | Global, then detailed | Legal, 76.1% final utilization |
| Clock tree | Two-level tree for 30 flip-flops | 5 clock buffers, 0.0004 ns skew |
| Routing | Global, then detailed | 5515 µm of wire, 1847 vias, 0 DRC errors |
| Filler | Empty space filled with decap and filler cells | Rows filled |

The RTL has 31 register bits, but `N` always equals `Result[7]`, so synthesis merged the two and 30 flip-flops remain.

### First RCA layout in KLayout

![First RCA layout in KLayout](docs/images/klayout_rca.png)

This is the initial run with a fixed 7807 µm² core. Moving to 60% utilization later cut the core area by 54%.

### Synthesis results

| Metric, before layout | RCA | CLA |
|---|---|---|
| Mapped cells | 210 | 200 |
| Cell area (µm²) | 2195.86 | 2219.63 |
| Flip-flops | 30 | 30 |
| Register-to-register setup slack, typical (ns) | 17.12 | 16.36 |
| Estimated power (µW) | 109.9 | 111.4 |

The CLA uses fewer cells, but they are larger.

## Experiments

Values are post-route at the typical corner (25 °C, 1.80 V) unless stated otherwise.

### Experiment A: RCA vs CLA

Same 7807 µm² core, 20 ns clock, constraints and tool settings for both.

| Metric | RCA | CLA |
|---|---|---|
| Cells, excluding tap and filler | 250 | 250 |
| Standard cell area (µm²) | **2788.92** | 2909.04 |
| Critical path, register to register (ns) | **2.78** | 3.53 |
| Total power (µW) | **197.74** | 205.13 |
| Leakage power (µW) | 0.0051 | 0.0051 |
| Maximum frequency, typical (MHz) | **324** | 260 |
| Maximum frequency, slow corner (MHz) | **168** | 135 |

**Why was the CLA slower?** Area-focused synthesis restructures logic to save space, so the fast parallel carry equations written in the RTL do not survive. To test this, both versions were synthesized again with a speed-focused strategy:

| Design and strategy | Critical path (ns) | Max frequency, typical (MHz) | Max frequency, slow (MHz) | Cell area (µm²) | Power (µW) |
|---|---|---|---|---|---|
| RCA, area-focused (`AREA 0`) | 2.78 | 324 | 168 | 2788.92 | 197.74 |
| CLA, area-focused (`AREA 0`) | 3.53 | 260 | 135 | 2909.04 | 205.13 |
| RCA, speed-focused (`DELAY 0`) | 2.52 | 350 | 180 | 3289.40 | 221.43 |
| CLA, speed-focused (`DELAY 0`) | **2.51** | **359** | **192** | 3209.33 | 209.44 |

With speed-focused synthesis the CLA becomes the fastest. Compared with the area-focused RCA it costs 15% more cell area and 6% more power, and that speed has no use at a 50 MHz target.

### Experiment B: clock period

RCA with the Experiment A floorplan. Only the clock changes.

| Metric | 10 ns | 20 ns | 40 ns |
|---|---|---|---|
| Frequency (MHz) | 100 | 50 | 25 |
| Setup slack, typical (ns) | 6.41 | 16.41 | 36.41 |
| Setup slack, worst corner (ns) | 4.03 | 14.03 | 34.03 |
| Hold slack, worst corner (ns) | 0.102 | 0.102 | 0.102 |
| Standard cell area (µm²) | 2788.92 | 2788.92 | 2788.92 |
| Buffers | 41 | 41 | 41 |
| Power (µW) | 395.47 | 197.74 | 98.87 |
| Timing violations | 0 | 0 | 0 |

Power scales directly with frequency, while the energy per cycle stays at about 3.95 pJ. Area does not change because even 10 ns leaves plenty of slack.

### Experiment C: core utilization

RCA at 20 ns. Higher utilization means the cells are packed into a smaller core.

| Metric | 40% | 50% | 60% |
|---|---|---|---|
| Core area (µm²) | 5438.97 | 4324.15 | **3605.96** |
| Final utilization, after buffers and taps (%) | 50.5 | 64.8 | 76.1 |
| Wire length (µm) | 4790 | 4896 | 5515 |
| Routing resources used (%) | 13.75 | 17.03 | 22.43 |
| Routing overflow | 0 | 0 | 0 |
| Clock skew (ns) | 0.003 | 0.001 | 0.0004 |
| Setup slack, worst corner (ns) | 14.02 | 14.00 | 13.91 |
| Hold slack, worst corner (ns) | 0.104 | 0.104 | 0.106 |
| DRC violations | 0 | 0 | 0 |
| Power (µW) | 193.99 | 225.39 | 201.56 |

Going from 40% to 60% cuts the core area by 34% for 3.9% more power. Power is highest at 50% because the tool added two large clock-balancing cells in that run.

### Why this design was chosen

- **RCA over CLA:** smaller and lower in power, and already far faster than 50 MHz needs.
- **60% utilization:** the smallest core, with routing still well below its limit.
- **20 ns clock:** meets the 50 MHz target. 10 ns doubles the power with no need for the speed, and 40 ns misses the target.

## Timing and sign-off

The final design meets timing in all nine corners, with zero total negative slack.

| Corner | Setup slack (ns) | Hold slack (ns) |
|---|---|---|
| Typical: 25 °C, 1.80 V | 16.43 | 0.301 |
| Slow: 100 °C, 1.60 V | 13.91 | 0.777 |
| Fast: −40 °C, 1.95 V | 16.97 | 0.106 |

*Each row is the worst of the minimum, nominal and maximum wire models.*

The longest register-to-register path starts at the `Sel[0]` register, passes through the `B` inversion and the carry chain, and ends at an output register. It takes 2.87 ns at the typical corner.

Constraints: 2 ns input and output delay, 0.2 ns clock uncertainty, 0.1 ns input transition and 5 fF output load.

| Check | Tool | Result |
|---|---|---|
| DRC | Magic | 0 errors |
| DRC | KLayout | 0 errors |
| Routing DRC | OpenROAD | 0 errors |
| LVS | Netgen | Circuits match uniquely |
| Antenna | OpenROAD | 0 violations |
| GDS comparison, Magic against KLayout | KLayout XOR | 0 differences |
| Power grid connectivity | OpenROAD | 0 violations |

## Tools

| Tool | Version | Role |
|---|---|---|
| LibreLane | 3.0.14 | RTL-to-GDSII flow control |
| Yosys | 0.62 | Synthesis |
| OpenROAD | commit `dcf36133a369` | Floorplan to routing |
| OpenSTA | from the same Nix environment | Timing and power |
| Magic | 8.3.623 | DRC, GDS output, extraction |
| KLayout | 0.30.7 | DRC, layout viewing |
| Netgen | 1.5.316 | LVS |
| Verilator | 5.044 | Lint |
| Icarus Verilog | 11.0 | Simulation |
| GTKWave | 3.3.104 | Waveform viewing |

- **Process:** SkyWater `sky130A`, open_pdks revision `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`
- **Cell library:** `sky130_fd_sc_hd`
- **Operating system:** Ubuntu 22.04.5 LTS

## How to run

Run every command from the repository root.

### Simulation

This needs only Icarus Verilog, plus GTKWave to view waveforms.

Directed test, RCA version:

```bash
iverilog -g2012 -o sim_rca src/alu_8bit_rca.v tb/tb_alu_rca.v
vvp sim_rca
gtkwave alu_wave.vcd
```

Directed test, CLA version:

```bash
iverilog -g2012 -o sim_cla src/alu_8bit_cla.v tb/tb_alu_cla.v
vvp sim_cla
```

Both directed tests write `alu_wave.vcd`, so the second run replaces the first one's waveform. Each prints 13 `PASS` lines and then `ALL TESTS PASSED`.

Exhaustive test, with the design chosen by `-DDUT`:

```bash
iverilog -g2012 -DDUT=alu_8bit_rca -o sim_full_rca src/alu_8bit_rca.v tb/tb_alu_full.v
vvp sim_full_rca

iverilog -g2012 -DDUT=alu_8bit_cla -o sim_full_cla src/alu_8bit_cla.v tb/tb_alu_full.v
vvp sim_full_cla
```

Each ends with:

```text
checks=524301 errors=0 -> ALL TESTS PASSED
```

That is the 524,288 input combinations plus 13 latency, reset and enable checks.

### RTL to GDSII

This needs [LibreLane](https://github.com/librelane/librelane) installed through Nix, with the SKY130 PDK. The script expects the LibreLane checkout in `~/librelane`; set `LIBRELANE_DIR` if yours is elsewhere.

```bash
scripts/run_one.sh C_rca_util60
```

Replace `C_rca_util60` with any configuration name from `configs/`. Results go to `runs/<name>/`, with the layout in `runs/<name>/final/gds/`.

If you are already inside the LibreLane Nix shell, this does the same:

```bash
librelane --run-tag C_rca_util60 --design-dir . configs/C_rca_util60.json
```

Print the metrics of a finished run:

```bash
python3 scripts/summarize.py runs/C_rca_util60
```

Repeat the post-route timing and power analysis at the typical corner:

```bash
sta/run_sta.sh runs/C_rca_util60 alu_8bit_rca tt_025C_1v80
```

Open the final layout without running the flow:

```bash
klayout results/C_rca_util60/alu_8bit_rca.gds
```

## Limitations

- Power is an estimate based on the tool's default switching activity. With random inputs the final design rises to 290.7 µW.
- Maximum frequency is calculated by timing analysis, not measured on silicon.
- Each configuration was run once, except the final design, which gave identical metrics when repeated from this repository. Across configurations, small differences can come from tool heuristics.
- LVS compares connections between standard cells and treats each cell as a black box.
- I/O delays and loads are assumptions.
- This is a core-only educational layout with no pad ring. It is not ready for fabrication.

## Glossary

| Term | Meaning |
|---|---|
| RTL | Register-transfer level, the Verilog description of the circuit |
| GDSII | The final layout file, containing every mask shape |
| Synthesis | Converting RTL into real logic gates |
| Setup slack | Spare time before the clock edge. Positive means the design is fast enough |
| Hold slack | Margin against data changing too soon after the clock edge |
| Corner | A combination of process, voltage and temperature used to check timing |
| Utilization | The share of the core area filled with cells |
| DRC | Design rule check: the layout obeys the factory's rules |
| LVS | Layout versus schematic: the layout matches the circuit |
| PDK | Process design kit, the files that describe a manufacturing process |

## Author

**Ahmad** ([@oye-ahmad](https://github.com/oye-ahmad))

Department of Computer Engineering, University of Engineering and Technology, Taxila
