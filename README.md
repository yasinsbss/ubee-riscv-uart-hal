# uBee RISC-V UART HAL

EHB326E project 2 implements a UART hardware abstraction layer in RV32 assembly and measures the CPU cost of two transmit routines on the uBee SoC. The Vivado testbench decodes the serial output and checks the payload byte by byte.

## Design

- `assembly/uart_hal.s` implements polling-based and buffered transmit routines for AXI UART Lite.
- `assembly/application.s` runs the workloads. `assembly/monitor.s` reads the performance counters.
- `RTL_files/sim_1/` contains the testbench. The prebuilt IMEM and DMEM images in `compiled_assembly_files/` support the smoke and full simulations.

## Run the simulation

Open Vivado 2023.1, close any active project, and run these commands in the Tcl console in order. Replace the paths with your checkout paths.

```tcl
source C:/uBee/HW2/run_smoke.tcl
source C:/uBee/HW2/run_full.tcl
```

The scripts create the simulation project and configure AXI UART Lite for a 100 MHz clock and 9600 baud, 8N1. The full run ends with `HW2_RESULT full: PASS`. You can rebuild the images after editing the assembly with `python3 tools/build.py --assembler /path/to/rv32` using the assembler from the upstream project.

## Recorded results

The full run contains one smoke measurement and 30 comparisons. The two implementations were measured three times at each payload length of 0, 1, 8, 16, and 32 bytes. At 16 bytes, median latency decreased from 1,075 to 647 CPU cycles, a 39.8% reduction. At 32 bytes, the two medians were nearly equal.

Latency is measured through acceptance into the transmit FIFO and includes status-register polling. The separate serial checks cover transmission of the payload. For the underlying records and reproducible analysis, use:

```sh
python3 tools/verify_package.py
python3 tools/analyze_results.py evidence/recorded_run/full_results.csv
```

## Upstream

The uBee SoC sources and assembler are from [GSTL-ITU/uBee](https://github.com/GSTL-ITU/uBee/tree/8531207ea2c05bc6ff11bc3ca50293a12df83f52). The UART register behavior follows the [AXI UART Lite product guide](https://docs.amd.com/v/u/en-US/pg142-axi-uartlite).
