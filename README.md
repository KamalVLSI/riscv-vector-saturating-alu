# RISC-V Vector Saturating ALU Slice

A combinational SystemVerilog execution slice for saturating vector arithmetic. It handles eight 8-bit elements or four 16-bit elements and implements the integer behavior of `vsadd`, `vsaddu`, `vssub`, and `vssubu`. The inputs include the old destination and predication controls. [RISC-V Vector 1.0 specification](https://docs.riscv.org/reference/isa/unpriv/v-st-ext.html)

## Results

| Check | Measured result |
| --- | ---: |
| Exhaustive 8-bit active lane checks across the four operations | 262,144 |
| Total vector cases | 34,823 |
| Total active lane comparisons | 263,935 |
| Total suppressed lane comparisons | 10,469 |
| Cyclone IV E logic elements estimated by synthesis | 766 |

ModelSim compared all 65,536 8-bit operand pairs for each operation. The remaining checks include directed 16-bit limits, zero-length vectors, prestart protection, mask and tail policy, and generated cases checked against a scalar clamp model.

## Operation and predication

- Set `sew16` for four 16-bit elements or clear it for eight 8-bit elements. Element zero occupies the least-significant bits. `unsigned_op` selects the clamp range and `subtract` selects subtract versus add.
- `vl` and `vstart` are slice-local element counts. In the test configuration `vl` ranges from zero through the lane count. Elements before `vstart` retain their old value. If `vstart >= vl`, the entire old destination is preserved.
- Active lanes update the destination and contribute to the `saturated` flag. A masked-off element or a tail element preserves its old value in undisturbed mode. The slice chooses all ones in agnostic mode.
- A host vector unit can OR `saturated` into its sticky `vxsat` at instruction commit. The slice interface begins after instruction decode and ends before architectural writeback.

The project contains an independent, AI-assisted implementation of this subset. RISC-V International publishes the referenced instruction and predication definitions.

## Reproduce

From the repository root with ModelSim or Questa on `PATH`:

```sh
mkdir build
cd build
vlib work
vlog -sv ../rvv_sat_alu_slice.sv ../tb_rvv_sat_alu_slice.sv
vsim -c tb_rvv_sat_alu_slice -do 'run -all; quit -f'
```

The test prints `PASS: 34823 vector cases, 263935 active and 10469 suppressed lane comparisons`. FPGA synthesis used Quartus Prime Lite 20.1.1 and `EP4CE115F29C7`. Run `quartus_map design` inside `quartus` to generate `output_files/design.map.summary`.
