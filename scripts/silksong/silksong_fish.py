#!/usr/bin/env python3
"""Read-only Silksong fishing tracker: prints the 60 Reelbugs' state from the newest save as one JSON line.

Never writes to or locks the save folder (only open(path, "rb") and os.stat).
Modes: --once (default) | --watch (re-print when the save's mtime changes) | --self-test
"""
import base64, glob, json, os, re, sys, time
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

HERE = os.path.dirname(os.path.abspath(__file__))
KEY = b"UKu52ePUBwetZ9wNX88o54dnfKRu0T1l"
GLOBS = [
    "~/.config/unity3d/Team Cherry/Hollow Knight Silksong/*/",
    "~/.local/share/Steam/steamapps/compatdata/1030300/pfx/drive_c/users/steamuser/AppData/LocalLow/Team Cherry/Hollow Knight Silksong/*/",
]
SLOT_RE = re.compile(r"^user([1-4])\.dat$")  # not user1_1.1.33404.dat or .bak files
MILESTONES = [(12, "Memory Locket"), (22, "Lava Lure"), (36, "Bedchamber Key → Lifeblood Lure"), (60, "Reeler's Memento")]


def load_fish():
    with open(os.path.join(HERE, "fish_data.json"), encoding="utf-8") as f:
        return json.load(f)


def find_save():
    for pattern in GLOBS:
        files = [p for d in glob.glob(os.path.expanduser(pattern)) for p in glob.glob(d + "user[1-4].dat") if SLOT_RE.match(os.path.basename(p))]
        if files:
            return max(files, key=os.path.getmtime)
    return None


def decrypt_player_data(path):
    with open(path, "rb") as f:
        b = f.read()
    i, n, shift = 22, 0, 0  # skip the .NET BinaryFormatter header, then a 7-bit encoded length
    while True:
        c = b[i]; i += 1
        n |= (c & 0x7F) << shift; shift += 7
        if not c & 0x80:
            break
    d = Cipher(algorithms.AES(KEY), modes.ECB()).decryptor()
    raw = d.update(base64.b64decode(b[i:i + n])) + d.finalize()
    return json.loads(raw[:-raw[-1]])["playerData"]  # strip PKCS7


def extract(pd):
    deposited = {e["Name"] for e in pd["ReelbugsDeposited"]["savedData"] if e["Data"].get("IsDeposited")}
    carried = {e["Name"]: e["Data"]["Amount"] for e in pd["Collectables"]["savedData"]
               if e["Name"].startswith("Reelbug ") and e["Data"].get("Amount", 0) > 0}
    linecaster = any(e["Name"] == "Linecaster" and e["Data"].get("IsUnlocked") for e in pd["Tools"]["savedData"])
    return deposited, carried, linecaster, bool(pd.get("hasLavaLure")), bool(pd.get("HasLocketLure"))


def build(fish, deposited, carried, linecaster, lava, lifeblood, slot="", updated_at=0):
    catchable = {"Regular": linecaster, "Lava": lava, "Lifeblood": lifeblood}
    out = []
    for f in fish:
        amt = carried.get(f["id"], 0)
        status = "deposited" if f["id"] in deposited else "carried" if amt > 0 else "missing"
        out.append({**f, "status": status, "amount": amt, "catchableNow": catchable[f["lure"]]})
    dep = sum(f["status"] == "deposited" for f in out)
    car = sum(f["status"] == "carried" for f in out)
    nxt = next(({"target": t, "reward": r, "remaining": t - dep} for t, r in MILESTONES if dep < t), None)
    return {"slot": slot, "updatedAt": updated_at, "depositedCount": dep, "carriedCount": car,
            "collectedCount": dep + car, "missingCount": len(out) - dep - car, "total": len(out),
            "hasLinecaster": linecaster, "hasLavaLure": lava, "hasLifebloodLure": lifeblood,
            "nextMilestone": nxt, "fish": out}


def snapshot(path, fish):
    st = os.stat(path)
    try:
        pd = decrypt_player_data(path)
    except Exception:  # Unity may be mid-write: retry once
        time.sleep(0.15)
        pd = decrypt_player_data(path)
    return build(fish, *extract(pd), slot=os.path.basename(path)[4], updated_at=st.st_mtime_ns // 1_000_000_000)


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False, separators=(",", ":")), flush=True)


def watch(fish):
    last = None
    while True:
        path = find_save()
        try:
            mt = os.stat(path).st_mtime_ns if path else None
            if (path, mt) != last:
                last = (path, mt)  # set first so a bad read doesn't retry-spam every 2 s
                emit(snapshot(path, fish) if path else {"error": "no save found"})
        except Exception as e:
            emit({"error": str(e)})
        time.sleep(2.0)


def self_test():
    fish = load_fish()
    assert len(fish) == 60 and len({f["id"] for f in fish}) == 60 and [f["num"] for f in fish] == list(range(1, 61))
    path = find_save()
    assert path, "no save found"
    pd = decrypt_player_data(path)
    deposited, carried, *_ = extract(pd)
    ids = {f["id"] for f in fish}
    allsave = {e["Name"] for e in pd["ReelbugsDeposited"]["savedData"]} | set(carried)
    assert allsave <= ids, f"unknown save ids: {allsave - ids}"
    # synthetic: 12 deposited, 1 carried, only Linecaster
    d = {f["id"] for f in fish[:12]}
    s = build(fish, d, {fish[12]["id"]: 2}, True, False, False)
    assert (s["depositedCount"], s["carriedCount"], s["collectedCount"], s["missingCount"]) == (12, 1, 13, 47)
    assert s["nextMilestone"]["target"] == 22 and s["fish"][12]["status"] == "carried" and s["fish"][12]["amount"] == 2
    assert all(f["catchableNow"] == (f["lure"] == "Regular") for f in s["fish"])
    s = build(fish, ids, {}, True, True, True)
    assert s["nextMilestone"] is None and s["missingCount"] == 0 and all(f["catchableNow"] for f in s["fish"])
    print("ok:", os.path.basename(path), len(deposited), "deposited,", len(carried), "carried")


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        self_test()
    elif "--watch" in sys.argv:
        watch(load_fish())
    else:
        p = find_save()
        emit(snapshot(p, load_fish()) if p else {"error": "no save found"})
