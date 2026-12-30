#!/usr/bin/env python3
"""Concatenate RV32 Assembly and assemble with the repository's own tool."""
import argparse
import pathlib
import subprocess

root = pathlib.Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--assembler', default=str(root.parent / 'rv32_tools' / 'rv32'))
args = parser.parse_args()
out = root / 'compiled_assembly_files'
out.mkdir(exist_ok=True)
sources = root / 'assembly'
for mode, smoke in [('smoke', 1), ('full', 0)]:
    text = f'.equ MODE_SMOKE, {smoke}\n' + (sources / 'application.s').read_text()
    text += '\n.text\n' + (sources / 'uart_hal.s').read_text()
    text += '\n.text\n' + (sources / 'monitor.s').read_text()
    combined = sources / f'combined_{mode}.s'
    combined.write_text(text)
    subprocess.run([args.assembler, 'asm', str(combined), '--devices', str(root / 'ubee.toml'),
                    '--pad', '-o', str(out / f'imem_{mode}.hex'),
                    '--dmem', str(out / f'dmem_{mode}.hex')], check=True)
print('Both images assembled. Hardware performance is NOT measured by this step.')
