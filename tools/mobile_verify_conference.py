"""Pair the installed APK with the disposable TLS server through adb reverse."""
from contextlib import ExitStack
from pathlib import Path
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
from xml.etree import ElementTree

from mobile_verify_focus import PACKAGE, adb, shell, find_label


def picker(filename):
    selected = False
    labels = []
    for attempt in range(24):
        dump = shell("uiautomator", "dump", "/data/local/tmp/apex-picker.xml")
        if "dumped" not in dump.lower():
            time.sleep(.5)
            continue
        try:
            tree = ElementTree.fromstring(adb("exec-out", "cat", "/data/local/tmp/apex-picker.xml"))
        except ElementTree.ParseError:
            time.sleep(.5)
            continue
        labels = [n.get("text") or n.get("content-desc") for n in tree.iter("node")
                  if "documentsui" in n.get("package", "") and (n.get("text") or n.get("content-desc"))]
        entries = [(n.get("text", ""), n.get("content-desc", ""), n.get("bounds", ""))
                   for n in tree.iter("node") if "documentsui" in n.get("package", "")]
        if not entries:
            if selected and any(n.get("package") == PACKAGE for n in tree.iter("node")):
                return
            time.sleep(.4)
            continue
        def select(matches):
            for label, description, bounds in entries:
                if matches(label, description):
                    l, t, r, b = map(int, re.findall(r"\d+", bounds))
                    shell("input", "tap", str((l+r)//2), str((t+b)//2))
                    return True
            return False
        # DocumentsUI gives its preview icon a description containing the filename.
        # Tap the displayed filename, then wait for the picker to hand control back.
        if selected and select(lambda label, desc: label.upper() in ("OPEN", "SELECT")):
            pass
        elif select(lambda label, desc: label in (filename, Path(filename).stem) or desc == filename):
            selected = True
        elif not selected and not select(lambda label, desc: label == "Downloads"):
            select(lambda label, desc: desc in ("Show roots", "Open navigation drawer"))
        time.sleep(.5)
    raise RuntimeError(f"Picker did not complete the certificate handoff (selected={selected}, entries={labels})")


def run():
    assert adb("get-serialno").strip().startswith("emulator-")
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as done:
        log = Path(tmp) / "session.log"
        output = done.enter_context(log.open("w"))
        proc = subprocess.Popen([sys.executable, "-m", "tools.mobile_conference", "--usb", "--minutes", "5"],
                                stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        def stop():
            if proc.poll() is None:
                os.killpg(proc.pid, signal.SIGINT)
                proc.wait(timeout=20)
        done.callback(stop)
        for _ in range(120):
            status = log.read_text()
            if "Uvicorn running on" in status: break
            if proc.poll() is not None: raise RuntimeError("Conference startup failed")
            time.sleep(.5)
        else: raise RuntimeError("Conference server did not start")
        filename = re.search(r"Select this session certificate: /sdcard/Download/([^\s]+)", status)[1]
        shell("wm", "size", "900x2300")
        shell("wm", "density", "160")
        done.callback(shell, "wm", "density", "reset")
        done.callback(shell, "wm", "size", "reset")
        shell("am", "start", "-W", "-n", PACKAGE+"/.MainActivity")
        find_label("اتصال به سامانه")
        find_label("انتخاب گواهی همایش")
        picker(filename)
        # Pairing inserts a banner above the expansion tile; its details can collapse.
        # This banner appears only after the pinned client's capabilities request succeeds.
        find_label("سامانهٔ همایش · فقط کد و رمز ساختگی این جلسه را وارد کن.", tap=False)
        print("PASS: installed APK verified independent central capabilities over USB TLS using the session certificate.")


if __name__ == "__main__":
    run()
