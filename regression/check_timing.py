"""Check the specific ID and EX stalls in tests/timing.asm."""
import csv
from pathlib import Path

def check(path):
    with path.open() as f:
        rows = list(csv.DictReader(f))
    for signal, expected in {
        'stall_jump': [5, 9, 10],
        'stall_load': [16],
        'mdu_start': [20],
        'stall_mdu': list(range(24, 31)),
    }.items():
        got = [int(r['cycle']) for r in rows if r[signal] == '1']
        if got != expected:
            raise ValueError(f'{signal}: expected {expected}, got {got}')
    if len(rows) != 39 or (rows[21]['mdu_busy'], rows[21]['stall_syscall']) != ('1','0'):
        raise ValueError('Expected syscall 1 during DIV, 39 cycles in total')
    for i,r in enumerate(rows[:-1]):
        if any(r[k]=='1' for k in ('stall_load','stall_jump','stall_mdu','stall_syscall')):
            for key in ['if_pc','id_pc'] + (['ex_pc'] if r['stall_mdu']=='1' else []):
                if r[key] != rows[i+1][key]:
                    raise ValueError(f'{key} moved during stall, cycle {i+1}')
    print('PASS timing.asm: ID stalls, EX hold, DIV overlap and 39 cycles')

if __name__ == '__main__':
    check(Path(__file__).resolve().parents[1] / 'build/timing.csv')
