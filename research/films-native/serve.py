#!/usr/bin/env python3
"""Runs emulator scripts against several images at once, one camera start per job.

serve.py OUT_DIR JOBS.json    JOBS: [{"image": PATH, "name": N, "nv": PATH, "card": PATH, "env": {..},
                                      "runs": {NAME: "tokens"}}]

Each job is one camera start. Its runs all begin from that start. Prints the reads and hits of each run.
nv, optional: a settings file to start on (copied, so the source is kept). The settings a run saves stay in
OUT_DIR/JOB-RUN.nv. card, optional: the card in the camera, else a blank one.
"""
import concurrent.futures as cf, json, os, pathlib, re, shutil, subprocess, sys, threading, time

HERE = pathlib.Path(__file__).resolve().parent
DRIVER = HERE.parents[1] / 'tools/emulator/session_ed1.mjs'
WORKERS = int(os.environ.get('WORKERS', 2))
SHOW = re.compile(r'^(GETV|VALS|MBYTES|expect|atmem )|[Ee]rror')
JOB_LIMIT = 900    # seconds a job may take before its camera is stopped


def job(out, j):
    w = os.environ
    t0 = time.time()
    first = out / f"{j['name']}.nv"
    first.unlink(missing_ok=True)
    if j.get('nv'):
        shutil.copy(j['nv'], first)
    env = {**w, 'OM_EMU_MODEL': 'E147', 'NV_FILE': str(first), 'MODE0': '2', 'PSET0': '2',
           **j.get('env', {})}
    err = open(out / f"{j['name']}.err", 'w')
    p = subprocess.Popen(['node', '--max-old-space-size=800', '--expose-gc', DRIVER, '--serve', w['OM3_EMU'], j['image'],
                          j.get('card') or f"{w['OM3_WORK']}/card-blank.omsd"], env=env, stdin=subprocess.PIPE,
                         stdout=subprocess.PIPE, stderr=err, text=True)
    timer = threading.Timer(JOB_LIMIT, p.kill)
    timer.start()
    lines = []
    try:
        def answer():
            for line in p.stdout:
                if line.startswith('{"ready"') or line.startswith('{"rc"'):
                    return json.loads(line)
            return None
        if answer() is None:
            return [f"== {j['name']}: no start\n" + (out / f"{j['name']}.err").read_text()[-1500:]]
        for name, tokens in j['runs'].items():
            nv = out / f"{j['name']}-{name}.nv"
            nv.unlink(missing_ok=True)
            if j.get('nv'):
                shutil.copy(j['nv'], nv)
            js = out / f"{j['name']}-{name}.json"
            p.stdin.write(json.dumps(dict(tokens=tokens, out=str(js), save=str(js) + '.omsd', nv=str(nv), marks=[])) + '\n')
            p.stdin.flush()
            r = answer()
            if r is None:
                lines.append(f"== {j['name']} {name}: driver died"); break
            (out / f"{j['name']}-{name}.log").write_text(r['output'])
            lines.append(f"== {j['name']} {name} rc={r['rc']} t={time.time() - t0:.0f}s")
            lines += [l[:1400] for l in r['output'].split('\n') if SHOW.search(l)]
            if js.exists():
                hits = json.loads(js.read_text()).get('hits') or []
                if hits:
                    lines.append(f'hits {len(hits)}: ' + ' '.join(f"{h['step']}:{h['pc'][-4:]}({h['d0'] & 0xffffffff:x},{h['d1'] & 0xffffffff:x})" for h in hits[-40:]))
    finally:
        p.stdin.close(); p.terminate(); p.wait()
        err.close()
        timer.cancel()
    return lines


def run(out, jobs, workers=WORKERS):
    out.mkdir(parents=True, exist_ok=True)
    with cf.ThreadPoolExecutor(workers) as ex:
        return list(ex.map(lambda j: job(out, j), jobs))


if __name__ == '__main__':
    for lines in run(pathlib.Path(sys.argv[1]), json.load(open(sys.argv[2]))):
        print('\n'.join(lines))
