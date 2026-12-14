"""Create portable LTspice runs from the Icarus waveform."""
import argparse
from pathlib import Path

VDD = 1.8
VIL = 0.63
VIH = 1.17
NSTAGES = 8
EFFORT = 54000 ** (1 / NSTAGES)
SCALES = [EFFORT ** i for i in range(NSTAGES)]
SKIP = 32
TAIL = 2
MODELS = [
    ".model NUNIT NMOS (LEVEL=1 VTO=0.45 KP=74.074074u LAMBDA=0 CGSO=0 CGDO=0)",
    ".model PUNIT PMOS (LEVEL=1 VTO=-0.45 KP=37.037037u LAMBDA=0 CGSO=0 CGDO=0)",
]
OPTIONS = [
    ".options plotwinsize=0 reltol=0.0001",
    ".temp 27",
    ".save V(pad) V(vdd) I(VDD)",
    ".tran 0 {StopTime} 0 {MaxStep}",
    ".meas tran SupplyJ INTEG (-V(vdd)*I(VDD)) FROM {StartEnergy} TO {StopEnergy}",
    ".meas tran EnergyPerBit PARAM SupplyJ/Nwindow",
]


def stimulus(bits, ui):
    points = [(0, int(bits[0]) * VDD)]
    for i, (previous, current) in enumerate(zip(bits, bits[1:]), 1):
        if current != previous:
            points.extend([(i * ui, int(previous) * VDD), (i * ui + 20e-12, int(current) * VDD)])
    points.append((len(bits) * ui, int(bits[-1]) * VDD))
    return "".join(f"{time:.13e} {volts:.3f}\n" for time, volts in points)


def generate(bits, rate, directory, pad_pf, step_divisor, schematic):
    directory.mkdir(parents=True, exist_ok=True)
    ui = 1e-6 / rate
    parameters = [
        f".param VSupply={VDD:g} UI={ui:.13e} PadCap={pad_pf * 1e-12:.13e}",
        f".param MaxStep={{UI/{step_divisor}}} StopTime={{UI*{len(bits)}}}",
        f".param StartEnergy={{UI*{SKIP}}} StopEnergy={{UI*{len(bits)-TAIL}}}",
        f".param Nwindow={len(bits)-SKIP-TAIL}",
    ]
    directives = parameters + MODELS + OPTIONS
    lines = ["* ECE 4203 | 8B/10B link | nominal CMOS",
             'VStim din 0 PWL FILE="stimulus.pwl"', "VDD vdd 0 {VSupply}"]
    for i, scale in enumerate(SCALES, 1):
        source = "din" if i == 1 else f"q{i-1}"
        drain = f"q{i}" if i != NSTAGES else "drv"
        lines.extend([f"MP{i} {drain} {source} vdd vdd PUNIT L=0.18u W={0.36*scale:.10g}u",
                      f"MN{i} {drain} {source} 0 0 NUNIT L=0.18u W={0.18*scale:.10g}u",
                      f"CG{i} {source} 0 {0.1*scale:.10g}f"])
    wire_nodes = ["drv", "w1", "w2", "w3", "w4", "pad"]
    for i, (near, far) in enumerate(zip(wire_nodes, wire_nodes[1:]), 1):
        lines.extend([f"RW{i} {near} {far} 320", f"CW{i} {far} 0 80f"])
    lines.append("COff pad 0 {PadCap}")
    (directory / "link.cir").write_text("\n".join(lines + directives + [".end", ""]), encoding="ascii")
    (directory / "stimulus.pwl").write_text(stimulus(bits, ui), encoding="ascii")
    if schematic:
        write_schematic(directory / "link.asc", directives)


def write_schematic(path, directives):
    sheet = ["Version 4.1", "SHEET 1 1584 1392"]

    def wire(x1, y1, x2, y2):
        if (x1, y1) != (x2, y2):
            sheet.append(f"WIRE {x2} {y2} {x1} {y1}")

    def flag(x, y, name):
        sheet.append(f"FLAG {x} {y} {name}")

    def symbol(kind, x, y, orientation, name, value, spice_line=None):
        sheet.extend([f"SYMBOL {kind} {x} {y} {orientation}",
                      f"SYMATTR InstName {name}", f"SYMATTR Value {value}"])
        if spice_line:
            sheet.append(f"SYMATTR SpiceLine {spice_line}")

    def comment(x, y, content, size=2):
        sheet.append(f"TEXT {x} {y} Left {size} ;{content}")

    comment(64, 32, "ECE 4203  |  8B/10B transmitter front end", 3)
    comment(64, 104, "RTL input and tapered CMOS driver  |  Stages 1-4")
    comment(64, 448, "Tapered CMOS driver  |  Stages 5-8")
    comment(64, 800, "2 mm on-chip RC ladder and external pad load")
    for group, center in enumerate((272, 624)):
        input_node = "din" if group == 0 else "q4"
        output_node = "q4" if group == 0 else "drv"
        stages = [352, 640, 928, 1216]
        for column, x in enumerate(stages):
            index = 4 * group + column + 1
            cap_x = x - 64
            drain_x = x + 48
            cap = 0.1 * SCALES[index - 1]
            p_width, n_width = 3.6 * cap, 1.8 * cap
            symbol("pmos", x, center-32, "M180", f"MP{index}", "PUNIT",
                   f"L=0.18u W={p_width:.10g}u")
            symbol("nmos", x, center+32, "R0", f"MN{index}", "NUNIT",
                   f"L=0.18u W={n_width:.10g}u")
            symbol("cap", cap_x-16, center+32, "R0", f"CG{index}", f"{cap:.10g}f")
            wire(x, center-112, x, center)
            wire(x, center, x, center+112)
            wire(cap_x, center, x, center)
            wire(cap_x, center, cap_x, center+32)
            wire(cap_x, center+96, cap_x, center+128)
            wire(drain_x, center-32, drain_x, center)
            wire(drain_x, center, drain_x, center+32)
            flag(drain_x, center-128, "vdd")
            flag(drain_x, center+128, "0")
            flag(cap_x, center+128, "0")
            if column:
                wire(stages[column-1]+48, center, cap_x, center)
            else:
                wire(224, center, cap_x, center)
                flag(224, center, input_node)
        wire(stages[-1]+48, center, 1456, center)
        flag(1456, center, output_node)

    symbol("voltage", 64, 272, "R0", "VStim", 'PWL FILE="stimulus.pwl"')
    flag(64, 288, "din")
    flag(64, 368, "0")
    symbol("voltage", 64, 624, "R0", "VDD", "{VSupply}")
    flag(64, 640, "vdd")
    flag(64, 720, "0")

    rail = 896
    previous = 96
    flag(previous, rail, "drv")
    for i in range(1, 6):
        tap = 96 + i * 208
        symbol("res", tap+32, rail-16, "R90", f"RW{i}", "320")
        wire(previous, rail, tap-64, rail)
        wire(tap+16, rail, tap+64, rail)
        symbol("cap", tap+48, rail+32, "R0", f"CW{i}", "80f")
        wire(tap+64, rail, tap+64, rail+32)
        wire(tap+64, rail+96, tap+64, rail+128)
        flag(tap+64, rail+128, "0")
        previous = tap+64
    wire(previous, rail, 1344, rail)
    flag(1344, rail, "pad")
    symbol("cap", 1328, rail+32, "R0", "COff", "{PadCap}")
    wire(1344, rail, 1344, rail+32)
    wire(1344, rail+96, 1344, rail+128)
    flag(1344, rail+128, "0")

    for i, directive in enumerate(directives):
        x, y = (64, 1088 + 32*i) if i < 6 else (816, 1088 + 32*(i-6))
        sheet.append(f"TEXT {x} {y} Left 2 !{directive}")
    path.write_text("\n".join(sheet) + "\n", encoding="ascii")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("rate", type=float, help="Line rate in Mb/s")
    parser.add_argument("--bits", type=Path, default=Path(__file__).with_name("serial_bits.txt"))
    parser.add_argument("--pad-pf", type=float, default=5.0)
    parser.add_argument("--step-divisor", type=int, default=48)
    parser.add_argument("--schematic", action="store_true")
    args = parser.parse_args()
    bits = "".join(args.bits.read_text(encoding="ascii").split())
    if len(bits) <= SKIP + TAIL or set(bits) != {"0", "1"}:
        parser.error("The stimulus must contain zeros and ones and cover the analysis window.")
    if args.rate <= 0 or args.pad_pf <= 0 or args.step_divisor <= 0:
        parser.error("Rate, pad capacitance and step divisor must be positive.")
    if 20e-12 >= 1e-6 / args.rate:
        parser.error("Line rate exceeds the 20 ps stimulus edge budget.")
    generate(bits, args.rate, args.directory, args.pad_pf, args.step_divisor, args.schematic)


if __name__ == "__main__":
    main()
