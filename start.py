"""Set up GLiNER locally, then open the portable UI or run the sample suite."""
import json, sys, os, subprocess, argparse, venv
from pathlib import Path

BASE = Path(__file__).resolve().parent
HOME = BASE/'.local-ner'
ENV = HOME/'runtime'
PYTHON = ENV/('Scripts/python.exe' if os.name=='nt' else 'bin/python')
MARK = HOME/'verified'

def samples():
    return json.loads((BASE/'samples.json').read_text(encoding='utf-8'))

def check(data):
    if len(data)!=7: raise ValueError('Incomplete sample set')
    for row in data:
        assert 0 < len(row['text']) <= 240
        if 'target' in row:
            assert row['text'][row['start']:row['end']]==row['target']
            assert row['text'].count(row['target'])==1
    print('Passed: 7 samples, 4 reference spans. No model required.')

def setup():
    if sys.version_info[:2] != (3,12):
        raise SystemExit('Run this launcher with Python 3.12. See START-HERE.txt.')
    created = not PYTHON.exists()
    if created:
        print('Creating the project environment…',flush=True)
        venv.EnvBuilder(with_pip=True).create(ENV)
    if created or not MARK.is_file() or not (HOME/'7b005274e82da37dcf1f5fd9d6a2ef413c6a004c'/'model.safetensors').is_file():
        def run(*args):
            subprocess.run([str(PYTHON),*args],cwd=BASE,check=True)
        print('Installing dependencies and downloading the model (1.17 GB).',flush=True)
        if subprocess.run([str(PYTHON),'-c','import pip'],capture_output=True).returncode:
            run('-m','ensurepip','--upgrade')
        run('-m','pip','install','--disable-pip-version-check','-r','requirements.txt')
        run('gliner_local.py','--download')
        run('gliner_local.py','--test')
        MARK.write_text('team-1.2\n',encoding='utf-8')
    if Path(sys.prefix).resolve()!=ENV.resolve():
        raise SystemExit(subprocess.call([str(PYTHON),str(BASE/'start.py'),*sys.argv[1:]],cwd=BASE))

def assessment(sample,output):
    if 'target' not in sample: return 'No target annotation'
    for e in output['entities']:
        if all(e[k]==sample[k] for k in ('start','end','label')) and e['text']==sample['target']:
            return 'Exact person span'
    if any(e['start'] < sample['end'] and e['end'] > sample['start'] for e in output['entities']):
        return 'Partial span or wrong type'
    return 'Missed'

def batch(data):
    import gliner_local as g
    model=g.load()
    report=[]
    for sample in data:
        result=g.run(model,sample['text'])
        status=assessment(sample,result)
        print(sample['title'],'-',status)
        report.append(dict(sample=sample['title'],assessment=status,**result))
    from datetime import datetime
    file=BASE/datetime.now().strftime('Sample-results-%Y%m%d-%H%M%S-%f.json')
    with file.open('x',encoding='utf-8') as out:
        json.dump(report,out,ensure_ascii=False,indent=2)
    print('Local sample report saved to',file.name)

def gui(data):
    import tkinter as tk
    from tkinter import ttk
    import threading, queue
    import gliner_local as g
    root=tk.Tk()
    root.title('NER Lab Team  |  GLiNER2.5 Multi')
    root.minsize(670,480)
    root.geometry('870x640')
    outer=ttk.Frame(root,padding=18)
    outer.pack(fill='both',expand=True)
    outer.columnconfigure(0,weight=1)
    outer.rowconfigure(5,weight=1)
    ttk.Label(outer,text='NER Lab Team    /    GLiNER2.5 Multi',font=('TkDefaultFont',15,'bold')).grid(sticky='w')
    top=ttk.Frame(outer)
    top.grid(row=1,column=0,sticky='ew',pady=12)
    ttk.Label(top,text='Sample').pack(side='left')
    pick=ttk.Combobox(top,values=[r['title'] for r in data],state='readonly',width=25)
    pick.pack(side='left',padx=8)
    box=tk.Text(outer,wrap='word',height=6,padx=10,pady=8,undo=True)
    box.grid(row=2,column=0,sticky='ew')
    config=ttk.Frame(outer)
    config.grid(row=3,column=0,sticky='ew',pady=12)
    labels=tk.StringVar(value=', '.join(g.DEFAULT))
    threshold=tk.StringVar(value='0.50')
    ttk.Label(config,text='Entity types').pack(side='left')
    lab=ttk.Entry(config,textvariable=labels)
    lab.pack(side='left',fill='x',expand=True,padx=8)
    ttk.Label(config,text='Threshold').pack(side='left')
    spin=ttk.Spinbox(config,from_=0.05,to=0.95,increment=0.05,textvariable=threshold,width=6)
    spin.pack(side='left',padx=8)
    msg=tk.StringVar(value='Select a sample or enter up to 240 characters.')
    ttk.Label(outer,textvariable=msg,wraplength=630).grid(row=4,column=0,sticky='w',pady=(0,8))
    table=ttk.Treeview(outer,columns=('type','text','span','score'),show='headings')
    for key,title,width in zip(table['columns'],['Type','Entity','Offsets [start, end)','Confidence'],[110,240,130,90]):
        table.heading(key,text=title)
        table.column(key,width=width)
    table.grid(row=5,column=0,sticky='nsew')
    foot=ttk.Frame(outer)
    foot.grid(row=6,column=0,sticky='ew',pady=(12,0))
    ttk.Label(foot,text='Local CPU inference   ·   No automatic input logging').pack(side='left')
    outputs=queue.Queue()
    state={'result':None,'model':None}
    def reset(*_):
        table.delete(*table.get_children())
        state['result']=None
        copy.configure(state='disabled')
        msg.set('Enter up to 240 characters, then select Extract Entities.')
    def choose(*_):
        box.delete('1.0','end')
        box.insert('1.0',data[pick.current()]['text'])
        reset()
    def edit(*_):
        if box.edit_modified():
            reset()
            box.edit_modified(False)
    def copy_result():
        root.clipboard_clear()
        root.clipboard_append(json.dumps(state['result'],ensure_ascii=False,indent=2))
    def lock(on):
        for widget in (box,lab,spin,go): widget.configure(state='disabled' if on else 'normal')
        pick.configure(state='disabled' if on else 'readonly')
    def receive(s):
        try: r=outputs.get_nowait()
        except queue.Empty:
            root.after(100,receive,s)
            return
        lock(False)
        if isinstance(r,Exception):
            msg.set(str(r) if isinstance(r,ValueError) else 'Could not run the model. Check your installation.')
            return
        state['result']=r
        for e in r['entities']:
            table.insert('','end',values=(e['label'],e['text'],f"[{e['start']}, {e['end']})",f"{e['confidence']:.3f}"))
        match=next((a for a in data if a['text']==s and 'target' in a),None)
        note='    ·    '+assessment(match,r) if match else ''
        msg.set(f"Entities found: {len(r['entities'])}    ·    {r['elapsed_ms']:.1f} ms"+note)
        copy.configure(state='normal')
    def start():
        reset()
        s=box.get('1.0','end-1c')
        labs=labels.get().replace('，',',').split(',')
        try: limit=float(threshold.get())
        except ValueError:
            msg.set('Enter a number between 0 and 1.')
            return
        if not s.strip() or len(s)>240:
            msg.set('Enter 1 to 240 characters.')
            return
        lock(True)
        msg.set('Running locally. The first run may take a moment…')
        def task():
            try:
                if state['model'] is None: state['model']=g.load()
                outputs.put(g.run(state['model'],s,labs,limit))
            except Exception as e: outputs.put(e)
        threading.Thread(target=task,daemon=True).start()
        root.after(100,receive,s)
    go=ttk.Button(config,text='Extract Entities',command=start)
    go.pack(side='right')
    copy=ttk.Button(foot,text='Copy JSON',command=copy_result,state='disabled')
    copy.pack(side='right')
    pick.bind('<<ComboboxSelected>>',choose)
    box.bind('<<Modified>>',edit)
    for v in (labels,threshold): v.trace_add('write',reset)
    pick.current(0)
    choose()
    root.mainloop()

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--check',action='store_true',help='Validate the sample data without installing anything')
    parser.add_argument('--batch',action='store_true',help='Run all seven built-in samples and save a JSON report')
    args=parser.parse_args()
    data=samples()
    if args.check:
        check(data)
    else:
        setup()
        if args.batch: batch(data)
        else:
            try: gui(data)
            except ImportError as e:
                print('Missing dependency:',e)
                raise SystemExit('Install Tk for Python 3.12 or use --batch for a terminal-only test.')
