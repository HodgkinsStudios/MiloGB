#!/usr/bin/env python3
"""Play the authored integration ROM through the interactive player and record a private test sink."""
import array
import os
import pathlib
import subprocess
import sys
import tempfile
import time
from make_test_rom import build_test_rom

def run(exe):
    with tempfile.TemporaryDirectory(prefix="mgb-audio-", dir="/tmp") as tmp:
        root = pathlib.Path(tmp)
        runtime, home = root/"run", root/"home"
        for path in (runtime, home):
            path.mkdir(mode=0o700)
        env = {**os.environ, "HOME": str(home), "XDG_RUNTIME_DIR": str(runtime),
               "XDG_CONFIG_HOME":str(home/".config"), "PULSE_SERVER": f"unix:{runtime}/pulse/native"}
        rom = root/"integration.gb"
        build_test_rom(str(rom))
        def pactl(*args):
            return subprocess.run(["pactl", *args], env=env, capture_output=True)
        children = []
        with (root/"daemon.log").open("w+b") as log, (root/"sample.raw").open("w+b") as capture, (root/"player.log").open("w+b") as elog:
            try:
                daemon = subprocess.Popen(["pulseaudio","-n","--daemonize=no","--exit-idle-time=-1","--log-target=stderr",
                        "--load=module-native-protocol-unix","--load=module-null-sink sink_name=milogb rate=48000 channels=1 channel_map=mono"], env=env, stderr=log)
                children.append(daemon)
                for _ in range(50):
                    if pactl("info").returncode == 0: break
                    time.sleep(.08)
                else:
                    log.seek(0); raise RuntimeError("test server: "+log.read().decode())
                monitor = subprocess.Popen(["parec","--raw","--rate=48000","--channels=1","--format=s16le","--latency-msec=20","-d","milogb.monitor"], env=env, stdout=capture, stderr=log)
                children.append(monitor)
                player = subprocess.Popen([exe,*(["--x11"] if env.get("DISPLAY") else []),str(rom)],env=env,stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=elog)
                children.append(player)
                time.sleep(.45)
                live = pactl("list","short","sink-inputs").stdout.decode().strip()
                time.sleep(3)
                player.terminate()
                player.wait(timeout=3)
                time.sleep(.15)
                monitor.terminate(); monitor.wait(timeout=3)
                capture.seek(0); samples = array.array('h',capture.read())
                nz = sum(s != 0 for s in samples)
                print("sink:", live or "no stream", "samples:",len(samples),"nonzero:",nz,
                      "range:", (min(samples,default=0),max(samples,default=0)))
                if not live or nz <= 48000 or min(samples,default=0)>=0 or max(samples,default=0)<=0:
                    elog.seek(0); log.seek(0); print(elog.read().decode()[-1600:],log.read().decode()[-2200:]); raise SystemExit(1)
            finally:
                for p in reversed(children):
                    if p.poll() is None:
                        p.terminate()
                        try: p.wait(timeout=2)
                        except subprocess.TimeoutExpired: p.kill(); p.wait()
if __name__ == "__main__":
    run(str(pathlib.Path(sys.argv[1] if len(sys.argv)>1 else "build/milogb").resolve()))
