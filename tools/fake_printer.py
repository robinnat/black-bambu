#!/usr/bin/env python3
"""A fake printer for trials: a small MQTT server over TLS, on this Mac only (127.0.0.1).

The serial number and the code are invented. It prints everything the app sends, to check that nothing leaves but its request for the state and the light.
Usage: tools/fake_printer.py [--announce] [--end 4] [--fail] [--next 45] [--steps "2=PAUSE 3=PAUSE:03008004 6=RUNNING:0"] [--camera image.jpg] [--light "ok refused silent"]
--end: the print ends after that many seconds, then the printer goes silent (--fail: it fails). --next: a new one starts, that many seconds after
the start of this script.
--steps: at each given second, a change of state, with its error code (in hexadecimal) if the printer gives one. Or a change of filament on its
screen: "6=FILAMENT:PLA:C8102EFF:GFA19". Or the part cooling fan, from 0 to 15: "8=FAN:15".
--scenario tools/scenarios/slots.json: ready made, invented reports. "0": the first state. The others: what changes, at each given second.
--camera image.jpg: a camera on port 6000, which sends this image every second. --camera-frames 3: it goes silent after that many.
--light: what it does with each request for the light, in order (ok: it obeys and says so in a report; refused; silent). After the last one: ok.
"""
import json, os, socket, ssl, subprocess, sys, tempfile, threading, time

SERIAL, CODE = "0300AA000000000", "12345678"

def certificate(folder):
    key, crt = os.path.join(folder, "key.pem"), os.path.join(folder, "crt.pem")
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", f"/CN={SERIAL}",
                    "-keyout", key, "-out", crt], check=True, capture_output=True)
    return crt, key

def length(n):
    out = b""
    while True:
        n, byte = n // 128, n % 128
        out += bytes([byte | (128 if n else 0)])
        if not n: return out

def packet(kind, body): return bytes([kind]) + length(len(body)) + body
def text(s): s = s.encode(); return len(s).to_bytes(2, "big") + s
def report(fields):
    return packet(0x30, text(f"device/{SERIAL}/report") + json.dumps({"print": {"command": "push_status", **fields}}).encode())

FULL = dict(msg=0, gcode_state="RUNNING", stg_cur=0, mc_percent=42, mc_remaining_time=72, layer_num=120, total_layer_num=286,
    nozzle_temper=219.4, nozzle_target_temper=220, bed_temper=60.1, bed_target_temper=60, spd_lvl=2, cooling_fan_speed="9", print_error=0, hms=[],
    subtask_name="Headphone stand", gcode_file="", task_id="0", wifi_signal="-48dBm",
    lights_report=[dict(node="chamber_light", mode="off")], ams=dict(ams=[], ams_exist_bits="0", tray_now="255"), vt_tray=dict(id="254", tray_type="PLA", tray_color="E8743BFF"))

def value(name): return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None
def number(name): return int(value(name)) if name in sys.argv else None
END, NEXT, subscribers = number("--end"), number("--next"), []
STEPS = {int(t): step.split(":") for t, step in (x.split("=") for x in (value("--steps") or "").split())}

def merge(old, new):
    """Like the printer: an object only says what changes, a list replaces the old one."""
    for key, v in new.items():
        if isinstance(v, dict) and isinstance(old.get(key), dict): merge(old[key], v)
        else: old[key] = v

SCENARIO = json.load(open(value("--scenario"), encoding="utf8")) if "--scenario" in sys.argv else {}
merge(FULL, SCENARIO.pop("0", {}))

LIGHT = (value("--light") or "").split()

def light(s, request):
    """The light, like on a real one: an answer with the same number, then a report that gives its new state."""
    behaviour = LIGHT.pop(0) if LIGHT else "ok"
    if behaviour == "silent": return
    answer = dict(request, result="success") if behaviour == "ok" else dict(request, result="failed", reason="mqtt message verify failed")
    s.sendall(packet(0x30, text(f"device/{SERIAL}/report") + json.dumps({"system": answer}).encode()))
    if behaviour == "refused": return
    FULL["lights_report"] = [dict(node=request["led_node"], mode=request["led_mode"])]
    time.sleep(0.3); tell(report(dict(msg=1, lights_report=FULL["lights_report"])))

def next_print():
    time.sleep(NEXT); FULL.update(gcode_state="RUNNING", mc_percent=1, subtask_name="Next one")
    for s in list(subscribers):
        try: s.sendall(report(FULL))
        except OSError: pass

def read(s, n):
    out = b""
    while len(out) < n:
        b = s.recv(n - len(out))
        if not b: raise ConnectionError
        out += b
    return out

def client(s):
    try:
        while True:
            kind, n, m = read(s, 1)[0], 0, 1
            while True:
                byte = read(s, 1)[0]; n += (byte & 127) * m; m *= 128
                if not byte & 128: break
            body = read(s, n)
            if kind >> 4 == 1:
                ok = body.endswith(text("bblp") + text(CODE))
                print("CONNECT", "accepted" if ok else "refused", flush=True)
                s.sendall(packet(0x20, bytes([0, 0 if ok else 5])))
                if not ok: return s.close()
            elif kind >> 4 == 8:
                print("SUBSCRIBE", body[4:-1].decode().replace(SERIAL, "<serial>"), flush=True)
                s.sendall(packet(0x90, body[:2] + b"\0")); subscribers.append(s)
            elif kind >> 4 == 3:
                k = int.from_bytes(body[:2], "big")
                print("PUBLISH", body[2:2 + k].decode().replace(SERIAL, "<serial>"), body[2 + k:].decode(), flush=True)
                request = json.loads(body[2 + k:]).get("system")
                if request: light(s, request); continue
                s.sendall(report(FULL))
                if not started: started.append(True); threading.Thread(target=go_on, daemon=True).start()
            elif kind >> 4 == 12: s.sendall(packet(0xD0, b""))
            elif kind >> 4 == 14: return print("DISCONNECT", flush=True)
    except (ConnectionError, OSError): print("connection closed", flush=True)

started = []

def tell(data):
    """To every subscriber, like a real printer: an app that was restarted gets what follows without asking."""
    for s in list(subscribers):
        try: s.sendall(data)
        except OSError: subscribers.remove(s)

def go_on():
    for i in range(1, 600):
        time.sleep(1)
        if i in STEPS:
            state, *code = STEPS[i]
            if state == "FILAMENT": new = dict(vt_tray=dict(id="254", tray_type=code[0], tray_color=code[1], tray_info_idx=code[2]))
            elif state == "FAN": new = dict(cooling_fan_speed=code[0])
            else: new = dict(gcode_state=state, **({"print_error": int(code[0], 16)} if code else {}))
            FULL.update(new); tell(report(dict(msg=1, **new))); print("step", i, state, *code, flush=True)
            continue
        if str(i) in SCENARIO:
            merge(FULL, SCENARIO[str(i)]); tell(report(dict(msg=1, **SCENARIO[str(i)]))); print("report", i, flush=True)
        if STEPS or SCENARIO: continue
        if i == END:
            end = dict(gcode_state="FAILED") if "--fail" in sys.argv else dict(gcode_state="FINISH", mc_percent=100, mc_remaining_time=0)
            FULL.update(end)
            return tell(report(dict(msg=1, **end)))
        tell(report(dict(msg=1, mc_percent=min(99, 42 + i), layer_num=120 + i)))

def camera(s, count):
    try:
        header = read(s, 80)
        ok = header == bytes([0x40, 0, 0, 0, 0, 0x30, 0, 0]) + bytes(8) + b"bblp".ljust(32, b"\0") + CODE.encode().ljust(32, b"\0")
        print("camera", count, "code accepted" if ok else "code refused", flush=True)
        if not ok: return s.close()
        with open(value("--camera"), "rb") as f: image = f.read()
        s.settimeout(1)
        for i in range(600):
            if not number("--camera-frames") or i < number("--camera-frames"):
                s.sendall(len(image).to_bytes(4, "little") + bytes([0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]) + image)
            try:
                if not s.recv(1): break
            except TimeoutError: pass
    except (ConnectionError, OSError): pass
    print("camera", count, "closed", flush=True)

def cameras():
    listener = socket.create_server(("127.0.0.1", 6000))
    for count in range(1, 100):
        c, _ = listener.accept()
        try: threading.Thread(target=camera, args=(context.wrap_socket(c, server_side=True), count), daemon=True).start()
        except (ssl.SSLError, OSError): print("camera", count, "port tried, nothing received", flush=True)

def announce():
    u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    m = ("NOTIFY * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nServer: UPnP/1.0\r\nLocation: 10.255.255.1\r\nNT: urn:bambulab-com:device:3dprinter:1\r\n"
         f"USN: {SERIAL}\r\nDevModel.bambu.com: N1\r\nDevName.bambu.com: Workshop\r\nDevConnect.bambu.com: cloud\r\n\r\n").encode()
    while True: u.sendto(m, ("127.0.0.1", 2021)); time.sleep(2)

with tempfile.TemporaryDirectory() as folder:
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(*certificate(folder))
listener = socket.create_server(("127.0.0.1", 8883))
if "--announce" in sys.argv: threading.Thread(target=announce, daemon=True).start()
if "--camera" in sys.argv: threading.Thread(target=cameras, daemon=True).start()
if NEXT: threading.Thread(target=next_print, daemon=True).start()
print("ready", flush=True)
while True:
    c, _ = listener.accept()
    try: threading.Thread(target=client, args=(context.wrap_socket(c, server_side=True),), daemon=True).start()
    except (ssl.SSLError, OSError) as e: print("TLS:", type(e).__name__, flush=True)
