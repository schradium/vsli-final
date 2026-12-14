ECE 4203 — 8B/10B serial transmitter
==================================

The nominal LTspice result is 99 Mb/s on the tested 1 Mb/s grid. The receiver
requires V(pad) <= 0.63 V for zeros and >= 1.17 V for ones over a 0.20 UI
sampling aperture. The report explains the model, testbench, eye, energy
measurement, and the correction to the brief's bit-by-bit disparity bound.

Files
-----

- encoder_8b10b.v, serializer_10to1.v, tb_serial_tx.v — RTL and tests
- test.log — output from the actual Icarus Verilog / VVP test run
- serial_bits.txt — 2,040 serial bits captured by that testbench
- link.asc, link.cir, stimulus.pwl — schematic, portable netlist and stimulus
  for the 99 Mb/s, 5 pF run at maximum timestep UI/96
- make_spice.py - generate the PWL stimulus and LTspice circuit files
- report.pdf - three-page project report

Digital simulation
------------------

Run in this directory with Icarus Verilog on PATH. The testbench rewrites
serial_bits.txt from the exact bits it checks on the serial output.

    iverilog -g2012 -Wall -s tb_serial_tx -o serial_tx.vvp encoder_8b10b.v serializer_10to1.v tb_serial_tx.v
    vvp serial_tx.vvp

The supplied log was generated with Icarus and VVP through
@veriflow/iverilog-wasm 0.1.4, executed locally. The RTL input uses a
ready/valid handshake at bit_clk. Set comma for K.28.5. The output uses
tx_valid and asserts tx_start on the first bit of each 10-bit symbol.
A continuous source delivers one byte per ten bit clocks after startup.

Analog simulation
-----------------

Open link.asc or link.cir in LTspice and run the transient. Keep
stimulus.pwl beside both circuit files. Plot V(pad) and check SupplyJ and
EnergyPerBit in the SPICE error log. The model is a nominal Level-1 CMOS
example. LTspice may issue Level-1 geometry notices.

To regenerate the 99 Mb/s stimulus, schematic, and netlist in a separate
directory, run this command from the repository root with Python 3:

    python make_spice.py repeat_99 99 --step-divisor 96 --schematic

The generator uses the included serial_bits.txt by default.
