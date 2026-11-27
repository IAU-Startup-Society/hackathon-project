"""Summarise LiveMetrics JSONL files from the phone (docs/live-2/05). Only measured values; nothing is estimated."""
import glob, json, os, statistics, sys

def pct(v, p):
    v = sorted(x for x in v if x is not None)
    return None if not v else v[min(len(v) - 1, int(round(p * (len(v) - 1))))]

root = sys.argv[1]
for path in sorted(glob.glob(os.path.join(root, "**", "*.jsonl"), recursive=True)):
    rows = [json.loads(l) for l in open(path) if l.strip()]
    if not rows:
        continue
    live = [r for r in rows if r.get("framesAnalysed", 0) > 0]
    first, last = rows[0], rows[-1]
    col = lambda k: [r.get(k) for r in live]
    print(f"\n== {os.path.basename(path)}: {len(rows)} samples, {last['t'] - first['t']:.0f} s, model {last.get('model')} ({last.get('computeUnits')})")
    for k in ("cameraFPS", "inferenceMs", "inferenceMsP90", "inferencePerSecond", "inferenceInterval", "e2eMsP50", "e2eMsP90", "memoryMB"):
        vals = [x for x in col(k) if isinstance(x, (int, float))]
        if vals:
            print(f"  {k:20s} median {statistics.median(vals):8.1f}   min {min(vals):8.1f}   max {max(vals):8.1f}")
    print(f"  late camera frames   {last.get('lateCameraFrames')}  tracks created {last.get('tracksCreated')}  displayed-state changes {last.get('stateChanges')}")
    therm = [r.get('thermal') for r in rows]
    print(f"  thermal              start {therm[0]}  end {therm[-1]}  worst {max(therm, key=['nominal','fair','serious','critical'].index)}")
    if last.get("batteryDropSinceStart") is not None and last['t'] > first['t']:
        drop = last["batteryDropSinceStart"] * 100
        print(f"  battery              -{drop:.1f} % over {last['t'] - first['t']:.0f} s (≈ {drop * 3600 / (last['t'] - first['t']):.0f} %/h; coarse: iOS reports 5 % steps)")
    g = [r.get("ground", {}) for r in live]
    tot = {k: sum(x.get(k, 0) for x in g) for k in ("measured", "estimated", "imageOnly", "none")}
    s = sum(tot.values()) or 1
    print("  floor geometry       " + "  ".join(f"{k} {100 * v / s:.0f}%" for k, v in tot.items()))
    states = {}
    for r in live:
        for i in r.get("items", []):
            states[i["state"]] = states.get(i["state"], 0) + 1
    print(f"  shown item-samples   {states}")
    print(f"  cloud                calls {last.get('cloudCalls')}  latency p50 {last.get('cloudLatencyMsP50')} ms  p90 {last.get('cloudLatencyMsP90')} ms  errors {last.get('cloudErrors')}")
