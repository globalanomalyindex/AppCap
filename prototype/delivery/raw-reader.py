#!/usr/bin/env python3
"""PROTOTYPE: how does the terminal itself deliver a paste?

Runs in a test window in place of an agent. It turns bracketed paste on and
reports, for each paste, how long the bytes took to arrive and a checksum.
"""
import hashlib
import os
import select
import time
import tty

START, END = b"\x1b[200~", b"\x1b[201~"
print("raw reader in", os.getcwd(), flush=True)
tty.setraw(0)
os.write(1, b"\x1b[?2004h")
buf, t0, chunks, n = b"", 0.0, 0, 0


def say(s):
    os.write(1, s.encode() + b"\r\n")


while True:
    if not select.select([0], [], [], 0.5 if buf else None)[0]:
        say(f"[no paste end] {len(buf)} bytes: {buf[:60]!r}")
        buf = b""
        continue
    data = os.read(0, 65536)
    if not data or data == b"\x03":
        break
    if not buf:
        t0, chunks = time.monotonic(), 0
    buf += data
    chunks += 1
    while END in buf:
        paste, buf = buf.split(END, 1)
        n += 1
        ms = (time.monotonic() - t0) * 1000
        body = paste[len(START):].replace(b"\r", b"\n")
        ok = "ok" if paste.startswith(START) else "BROKEN"
        sha = hashlib.sha1(body).hexdigest()[:8]
        say(f"[Pasted text #{n} raw] {len(body)} bytes, {chunks} chunks, {ms:.0f} ms, markers {ok}, sha {sha}")
        t0, chunks = time.monotonic(), 0
os.write(1, b"\x1b[?2004l")
