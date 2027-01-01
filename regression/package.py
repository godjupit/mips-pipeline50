"""Build the course simulation project from the files tested by verify.py."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json, shutil, subprocess, sys, zipfile
from xml.etree import ElementTree as ET

root = Path(__file__).resolve().parents[1]
project_folder = 'Pipeline50'
name = 'PipelineCPU-50inst'
with TemporaryDirectory() as work:
    base = Path(work) / project_folder
    proj = base / name
    (proj/'src').mkdir(parents=True)
    (proj/'tb').mkdir()
    shutil.copyfile(root/'mips_tb.v', proj/'tb/mips_tb.v')
    for f in (root/'rtl').iterdir():
        if f.suffix in ('.v','.sv','.svh'):
            dest = f.with_suffix('.sv').name if f.stem in ('TopLevel','DataMemory','InstructionMemory') else f.name
            shutil.copyfile(f,proj/'src'/dest)
    meta = dict(compiler='vivado',test_file=f'./{name}/{name}.xpr',
                data_path=f'./{name}/src/DataMemory.sv',code_path=f'./{name}/src/InstructionMemory.sv')
    (base/'meta.json').write_text(json.dumps(meta, indent=2))
    x = ET.Element('Project', Version='7', Minor='40', Path=f'{name}.xpr')
    config = ET.SubElement(x,'Configuration')
    for key,val in [('Part','xc7a35tcpg236-1'),('TargetLanguage','Verilog'),('SimulatorLanguage','Mixed'),('TargetSimulator','XSim'),('ActiveSimSet','sim_1')]:
        ET.SubElement(config,'Option',Name=key,Val=val)
    sets = ET.SubElement(x,'FileSets',Version='1',Minor='31')
    for fs,kind,top in [('sources_1','DesignSrcs','TopLevel'),('constrs_1','Constrs',''),('sim_1','SimulationSrcs','mips_tb')]:
        node = ET.SubElement(sets,'FileSet',Name=fs,Type=kind,RelSrcDir=f'$PSRCDIR/{fs}',RelGenDir=f'$PGENDIR/{fs}')
        ET.SubElement(node,'Filter',Type='Srcs' if top else 'Constrs')
        # TopLevel includes the MDU. Compile it only once.
        paths = sorted(p for p in (proj/'src').iterdir() if p.suffix in ('.v','.sv') and p.name!='MultiplicationDivisionUnit.sv') if fs=='sources_1' else ([proj/'tb/mips_tb.v'] if fs=='sim_1' else [])
        for path in paths:
            f = ET.SubElement(node,'File',Path='$PPRDIR/'+path.relative_to(proj).as_posix())
            info = ET.SubElement(f,'FileInfo')
            ET.SubElement(info,'Attr',Name='UsedIn',Val='simulation')
        cfg=ET.SubElement(node,'Config')
        if top:
            for key,val in [('DesignMode','RTL'),('TopModule',top),('TopAutoSet','FALSE'),('IncludeDirs','$PPRDIR/src')]:
                ET.SubElement(cfg,'Option',Name=key,Val=val)
        if fs=='sim_1':
            ET.SubElement(cfg,'Option',Name='SrcSet',Val='sources_1')
            ET.SubElement(cfg,'Option',Name='TopLib',Val='xil_defaultlib')
    ET.indent(x)
    ET.ElementTree(x).write(proj/(name+'.xpr'),encoding='utf-8',xml_declaration=True)
    subprocess.run([sys.executable,root/'实验指导书/Test/check.py',base/'meta.json'],check=True)
    with zipfile.ZipFile(root/'Pipeline50.zip','w',zipfile.ZIP_DEFLATED) as z:
        for p in sorted(base.rglob('*')):
            if p.is_file():
                z.write(p,p.relative_to(work))
