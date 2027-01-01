"""Read the ZIP, validate project settings, then test its source list with Icarus."""
from pathlib import Path
import subprocess, sys, zipfile, json, tempfile, re
import xml.etree.ElementTree as ET
from verify import compare
from run_test import ROOT, BUILD, HERE, prepare

BUILD.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory() as work:
    with zipfile.ZipFile(ROOT/'Pipeline50.zip') as z:
        assert z.testzip() is None
        assert all(f.startswith('Pipeline50/') and not f.endswith(('check.py','code.txt')) for f in z.namelist())
        z.extractall(work)
    base=Path(work)/'Pipeline50'
    meta=base/'meta.json'
    subprocess.run([sys.executable,ROOT/'实验指导书/Test/check.py',meta],check=True)
    settings=json.loads(meta.read_text())
    xpr=base/settings['test_file']
    proj=xpr.parent
    tree=ET.parse(xpr)
    assert tree.find("./Configuration/Option[@Name='ActiveSimSet']").get('Val')=='sim_1'
    design,=tree.findall(".//FileSet[@Type='DesignSrcs']")
    sim,=tree.findall(".//FileSet[@Type='SimulationSrcs']")
    assert sim.get('Name')=='sim_1' and design.get('Name')=='sources_1'
    assert sim.find("Config/Option[@Name='SrcSet']").get('Val')=='sources_1'
    for fs,top in [(design,'TopLevel'),(sim,'mips_tb')]:
        assert fs.find("Config/Option[@Name='TopModule']").get('Val')==top
    bench,=sim.findall('File')
    assert bench.get('Path')=='$PPRDIR/tb/mips_tb.v'
    files=[proj/f.get('Path').removeprefix('$PPRDIR/') for f in tree.findall('.//File')]
    assert all(base/settings[k] in files for k in ['code_path','data_path'])
    for src in (ROOT/'rtl').iterdir():
        if src.suffix in ('.v','.sv','.svh'):
            target,=(proj/'src').glob(src.stem+'.*')
            assert target.read_bytes()==src.read_bytes()
            assert target in files or any(f'`include "{target.name}"' in f.read_text() for f in files)
    for f in [proj/'tb/mips_tb.v',proj/'src/MultiplicationDivisionUnit.sv']:
        original=next((ROOT/'实验指导书').glob('7*/'+f.name))
        assert f.read_bytes()==b'`timescale 1us/1us\n'+original.read_bytes()
    im=(base/settings['code_path']).read_text()
    assert re.search(r'^\s*\$readmemh\("code.txt", memory\);\s*$',im,re.M)
    print('PASS project, sources_1, sim_1, mips_tb, includes and supplied modules')
    subprocess.run(['iverilog','-g2012','-I',proj/'src','-s','mips_tb','-o',proj/'sim.vvp',*files],check=True)
    cases=sorted((HERE/'tests').glob('*.asm'))
    if len(sys.argv)>1:
        cases+=sorted(Path(sys.argv[1]).resolve().glob('*.asm'))
    for asm in cases:
        ref=prepare(asm,2000000)
        code=(BUILD/'code.txt').read_bytes()
        (proj/'code.txt').write_bytes(code)
        log=subprocess.check_output(['vvp','-n','sim.vvp'],cwd=proj,timeout=60,text=True)
        counts=compare(ref,log,code.decode().splitlines())
        print('PASS',asm.name,counts,flush=True)
    print('ZIP regression passed:',len(cases))
