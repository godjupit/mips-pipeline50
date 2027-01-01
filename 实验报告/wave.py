"""从 Icarus VCD 读取上升沿前的信号，逐拍交叉核对 CSV，再输出 TikZ。"""
import csv
from pathlib import Path
d=Path(__file__).resolve().parent
ids,values,rows={}, {}, []
scope=[]
for raw in (d/'实测/pipeline50.vcd').read_text().splitlines():
    line=raw.strip()
    if line.startswith('$scope '): scope.append(line.split()[2])
    elif line.startswith('$upscope'): scope.pop()
    elif line.startswith('$var ') and scope==['trace_tb','dut']:
        a=line.split()
        ids[a[4]]=a[3]
    elif line.startswith('#'):
        if values.get(ids['clock'])=='0' and values.get(ids['reset'])=='0' and int(line[1:])%10==5:
            rows.append({k:values.get(v,'x') for k,v in ids.items()})
    elif line.startswith('b'):
        val,key=line[1:].split()
        values[key]=val
    elif line and line[0] in '01xz': values[line[1:]]=line[0]
cs=list(csv.DictReader((d/'实测/cycles.csv').open()))
assert len(rows)>=52
for row,ref in zip(rows,cs):
    for k,l in [('if_id_pc','id_pc'),('id_ex_pc','ex_pc'),('stall_load','stall_load'),('stall_mdu','stall_mdu'),('mdu_start','mdu_start'),('mdu_busy','mdu_busy'),('ex_mem_mem_write','mem_we'),('mem_wb_reg_write','reg_we')]:
        assert int(row[k],2)==int(ref[l],16),(k,ref)
print(len(rows),'edges,',min(len(rows),len(cs)),'cycles checked')
def plot(name,start,stop,signals,highlight):
    n=stop-start+1
    out=[r'\begin{tikzpicture}[x='+str(129/n)+r'mm,y=5.5mm,font=\scriptsize\ttfamily,draw=deep,text=deep]']
    emit=out.append
    for i in range(n):
        if start+i in highlight: emit(fr'\fill[amber!16] ({i},.48) rectangle ({i+1},{-len(signals)-.48});')
        emit(fr'\node[font=\sffamily\scriptsize\bfseries] at ({i+.5},0) {{{start+i}}};')
    emit(r'\node[anchor=east] at (-.1,0) {Cycle};')
    for i in range(n+1): emit(fr'\draw[black!20,densely dotted] ({i},.4)--({i},{-len(signals)-.45});')
    for j,sig in enumerate(signals,1):
        label=sig.replace('_',r'\_')
        emit(fr'\node[anchor=east] at (-.1,{-j}) {{{label}}};')
        data=[int(r[sig],2) for r in rows[start-1:stop]]
        print(sig, [f'{x:x}' for x in data])
        y=-j
        if sig in ['stall_load','id_ex_mem_read','ex_mem_mem_read','mdu_busy','mdu_start','stall_mdu','ex_mem_mem_write','mem_wb_reg_write','id_ex_reg_write']:
            points=[]
            for i,x in enumerate(data):
                h=y+.27 if x else y-.27
                points.extend([f'({i},{h})',f'({i+1},{h})'])
            emit(r'\draw[tealwave,line width=.85pt] '+'--'.join(points)+';')
        else:
            l=0
            for i in range(1,n+1):
                if i<n and data[i]==data[l]: continue
                value=f'{data[l]:04X}' if sig.endswith('_pc') or sig=='pc_value' else f'{data[l]:08X}'
                emit(fr'\draw[deep!75,thin] ({l},{y})--({l+.06},{y+.35})--({i-.06},{y+.35})--({i},{y})--({i-.06},{y-.35})--({l+.06},{y-.35})--cycle;')
                emit(fr'\node[font=\ttfamily\fontsize{{6.7}}{{7}}\selectfont] at ({(i+l)/2},{y}) {{{value}}};')
                l=i
    emit(r'\end{tikzpicture}')
    (d/(name+'.tex')).write_text('\n'.join(out))
plot('load',27,34,['pc_value','if_id_pc','id_ex_pc','stall_load','id_ex_mem_read','ex_mem_mem_read','ex_read_data1','mem_wb_reg_write','mem_wb_data'],[29,31])
plot('mult',42,51,['if_id_pc','id_ex_pc','mdu_start','mdu_busy','stall_mdu','ex_mem_mem_write','mdu_data','mem_wb_reg_write','mem_wb_data'],[46,47,48])
