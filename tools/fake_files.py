#!/usr/bin/env python3
"""A fake file server of a printer, for trials: implicit FTPS on this Mac only (127.0.0.1:9990).

Like some printers, it refuses a data channel that does not reuse the TLS session of the command channel (--no-reuse: it accepts it).
The code and the serial number are invented. It prints every command it receives and the bytes it serves.
With --no-seek it also refuses REST, like the A1 mini.
Usage: tools/fake_files.py, then "Black Bambu" --files 12345678 <the fingerprint it prints>
"""
import hashlib, os, socket, ssl, struct, subprocess, sys, tempfile, zipfile, io, zlib

SERIAL, CODE, PORT = "0300AA000000000", "12345678", 9990

def png(side=512):
    rows = b"".join(b"\0" + b"".join(b"\x12\x12\x14\xff" if 120 < x < 400 and 90 < y < 430 else b"\0\0\0\0" for x in range(side)) for y in range(side))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")

def sliced_file():
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w", zipfile.ZIP_DEFLATED) as z:
        # With seeking: the objects first. Without: the order of the files from the cloud, settings and image first.
        if CAN_SEEK: z.writestr("3D/3dmodel.model", os.urandom(9_000_000))
        z.writestr("Metadata/model_settings.config", '<config><plate><metadata key="plater_id" value="1"/><metadata key="plater_name" value="Frame"/></plate></config>')
        z.writestr("Metadata/slice_info.config", '<config><plate><metadata key="index" value="1"/></plate></config>')
        z.writestr("Metadata/plate_1.png", png())
        z.writestr("Metadata/plate_1.gcode", "G28\n" * 1000)
        if not CAN_SEEK: z.writestr("3D/3dmodel.model", os.urandom(9_000_000))
    return b.getvalue()

CAN_SEEK = "--no-seek" not in sys.argv
FILES = {"/cache/Headphone stand.3mf": sliced_file()}
MUST_REUSE = "--no-reuse" not in sys.argv

with tempfile.TemporaryDirectory() as folder:
    key, crt = os.path.join(folder, "key.pem"), os.path.join(folder, "crt.pem")
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", f"/CN={SERIAL}", "-keyout", key, "-out", crt], check=True, capture_output=True)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.maximum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(crt, key)
    der = ssl.PEM_cert_to_DER_cert(open(crt).read())

def client(s):
    say = lambda t: s.sendall((t + "\r\n").encode())
    say("220 ready"); known = False; passive = None; start = 0; f = s.makefile("rb")
    for line in f:
        command, _, value = line.decode().rstrip("\r\n").partition(" ")
        print(command, "<code>" if command == "PASS" else value, flush=True)
        if command == "USER": say("331 code")
        elif command == "PASS":
            known = value == CODE; say("230 ok" if known else "530 no")
        elif command == "QUIT": say("221 bye"); return
        elif not known: say("530 no")
        elif command in ("PBSZ", "PROT", "TYPE"): say("200 ok")
        elif command == "SIZE": say(f"213 {len(FILES[value])}" if value in FILES else "550 not there")
        elif command == "PASV":
            passive = socket.create_server(("127.0.0.1", 0)); p = passive.getsockname()[1]
            say(f"227 Entering Passive Mode (0,0,0,0,{p >> 8},{p & 255}).")
        elif command == "REST" and not CAN_SEEK: say("502 unknown")
        elif command == "REST": start = int(value); say("350 ok")
        elif command == "RETR":
            say("150 here it is"); c, _ = passive.accept(); passive.close(); served = 0
            try:
                c = context.wrap_socket(c, server_side=True)
                print("  session reused:", c.session_reused, flush=True)
                if MUST_REUSE and not c.session_reused: c.close(); say("522 the session must be reused"); continue
                body = FILES[value][start:]
                for i in range(0, len(body), 16384): c.sendall(body[i:i + 16384]); served += len(body[i:i + 16384])
                c.close(); say("226 done")
            except OSError: say("426 cut")
            print("  bytes served:", served, "of", len(FILES[value]), flush=True); start = 0
        else: print("  FORBIDDEN COMMAND", flush=True); say("502 no")

listener = socket.create_server(("127.0.0.1", PORT))
print("ready", hashlib.sha256(der).hexdigest(), flush=True)
while True:
    c, _ = listener.accept()
    try: client(context.wrap_socket(c, server_side=True))
    except (ssl.SSLError, OSError) as e: print("cut before any command:", type(e).__name__, flush=True)
