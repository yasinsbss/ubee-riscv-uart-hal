#!/usr/bin/env python3
"""Verify the delivered files and the real measurement set without extra packages."""
from pathlib import Path
import hashlib
from analyze_results import load_measurements

root=Path(__file__).resolve().parents[1]
count=0
for line in (root/'SHA256SUMS.txt').read_text().splitlines():
    expected,name=line.split('  ',1)
    p=root/name
    if not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=expected:
        raise SystemExit('Dosya eksik veya değiştirilmiş: '+name)
    count+=1
rows=load_measurements(root/'evidence/full_results.csv')
assert len(rows)==31
assert (root/'evidence/recorded_run/full_results.csv').read_bytes()==(root/'evidence/full_results.csv').read_bytes()
print(f'PASS: {count} dosya hash kontrolü; 1 kısa ölçüm ve 30 geçerli karşılaştırma kaydı.')
