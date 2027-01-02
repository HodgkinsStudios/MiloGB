#!/usr/bin/env python3
"""Compare all X11 surface pixels against forced full redraw using a test-only peer."""
import hashlib
import os
import resource
import time
from pathlib import Path
import socket
import struct
import subprocess
import tempfile
from check_player import fixture

ROOT = Path(__file__).resolve().parents[1]

def build_pair(directory):
    x = (ROOT/"frontend/ui/x11.s").read_text()
    anchor = "    mov     dword ptr [r12 + UI_X11_FD], -1\n\n    # Check UI_DISPLAY_ENV"
    assert anchor in x
    x = x.replace(anchor, """    mov     dword ptr [r12 + UI_X11_FD], -1
    mov eax,32
    mov edi,198
    syscall
    test eax,eax
    js .x11_fail
    mov ebx,eax
    jmp .x11_connected

    # Check UI_DISPLAY_ENV""",1)
    # Test scheduling only: await peer acknowledgement on a separate pipe
    # after each full presentation marker, so events injected at frame N
    # necessarily reach the next poll in both variants.
    marker=x.index(".pr_marker:")
    anchor="    test eax,eax\n    jz .pr_done"
    i=x.index(anchor,marker)
    x=x[:i]+x[i:].replace(anchor,"""    test eax,eax
    jnz .pr_fail
    mov eax,0
    mov edi,199
    lea rsi,[rip+test_ack]
    mov edx,1
    syscall
    cmp eax,1
    je .pr_done""",1)
    x+="\n.bss\ntest_ack: .space 1\n"
    ui = (ROOT/"frontend/ui/ui_theme.s").read_text()
    for name, source, module in (
            ("cache-x", x, "x11"),
            ("full-x", x.replace(".cache_check:\n",".cache_check:\n    jmp .full_invalidate\n",1), "x11"),
            ("full-ui", ui.replace("    cmp dword ptr [r12+UI_BACKEND],UI_BACKEND_X11","    jmp .vp_full_clear",1), "ui_theme")):
        src = directory/(name+".s")
        src.write_text(source)
        subprocess.run(["as","--64","-o",directory/(name+".o"),src],cwd=ROOT,check=True)
    objects = sorted(p for p in (ROOT/"build").glob("*.o") if p.name.startswith(("ui_","frontend_","core_")) and p.name!="ui_x11.o")
    subprocess.run(["ld","-z","noexecstack","-o",directory/"cache",directory/"cache-x.o",*objects],check=True)
    objects = [p for p in objects if p.name!="ui_ui_theme.o"]
    subprocess.run(["ld","-z","noexecstack","-o",directory/"full",directory/"full-x.o",directory/"full-ui.o",*objects],check=True)

def session(exe, rom, home):
    home.mkdir()
    sock, child = socket.socketpair()
    sock.settimeout(20)
    os.dup2(child.fileno(),198,inheritable=True); child.close()
    sync, ack = socket.socketpair()
    os.dup2(ack.fileno(),199,inheritable=True);ack.close()
    env = {**os.environ,"HOME":str(home),"DISPLAY":":0","XAUTHORITY":str(home/"unused")}
    before=resource.getrusage(resource.RUSAGE_CHILDREN)
    t0=time.monotonic()
    proc = subprocess.Popen([exe,"--x11","--no-audio","--headless-frames","68",rom],env=env,pass_fds=(198,199),stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
    os.close(198);os.close(199)
    def read(n):
        b=bytearray()
        while len(b)<n:
            data=sock.recv(n-len(b))
            if not data: raise EOFError
            b+=data
        return b
    def key(code):
        nonlocal stamp
        for event in (2,3):
            stamp+=1; packet=bytearray(32);packet[0]=event;packet[1]=code
            struct.pack_into("<I",packet,4,stamp);sock.sendall(packet)
    def mouse(event, x, y):
        packet=bytearray(32);packet[0]=event;packet[1]=1
        struct.pack_into("<hh",packet,24,x,y);sock.sendall(packet)
    def resize(width,height):
        nonlocal w,h,image
        packet=bytearray(32);packet[0]=22;struct.pack_into("<I",packet,8,wid)
        struct.pack_into("<HH",packet,20,width,height);sock.sendall(packet)
        w,h=width,height;image=bytearray(w*h*4)
    frames=[];total=0;stamp=100;seq=0;w=h=wid=0
    try:
        hello=read(12);a,b=struct.unpack_from("<HH",hello,6);read((a+3)&~3);read((b+3)&~3)
        body=bytearray(72)
        struct.pack_into("<I",body,4,0x20000000);struct.pack_into("<H",body,18,15000);body[20]=1
        struct.pack_into("<I",body,32,1);struct.pack_into("<HH",body,52,1280,900)
        struct.pack_into("<I",body,64,1);body[70]=24
        sock.sendall(struct.pack("<BBHHH",1,0,11,0,len(body)//4)+body)
        while True:
            hdr=read(4);op=hdr[0];words=struct.unpack_from("<H",hdr,2)[0]
            assert 0<words<=16384
            d=hdr+read(words*4-4);seq+=1
            if op==1:
                wid=struct.unpack_from("<I",d,4)[0];w,h=struct.unpack_from("<HH",d,16);image=bytearray(w*h*4)
            elif op==12:
                w,h=struct.unpack_from("<II",d,12);image=bytearray(w*h*4)
            elif op==16:
                rep=bytearray(32);rep[0]=1;struct.pack_into("<H",rep,2,seq&0xffff)
                struct.pack_into("<I",rep,8,20+seq);sock.sendall(rep)
            elif op==72:
                ww,hh,xx,yy=struct.unpack_from("<HHhh",d,12)
                if xx==0 and yy==0 and ww!=w:
                    # Configure notifications and earlier queued requests
                    # may cross. The next complete paint sets the extent.
                    assert ww in (640,960)
                    w,h=ww,{640:512,960:720}[ww]
                    image=bytearray(w*h*4)
                assert 0<=xx<=w-ww and 0<=yy<=h-hh and len(d)==24+ww*hh*4,(w,h,ww,hh,xx,yy)
                total+=len(d)
                for row in range(hh):
                    i=((yy+row)*w+xx)*4;j=24+row*ww*4
                    image[i:i+ww*4]=d[j:j+ww*4]
            elif op==127:
                frames.append((w,h,hashlib.sha256(image).hexdigest()))
                n=len(frames)
                if n==6: mouse(6,45,12)
                if n==10: mouse(4,45,12) # open menu
                if n==14: key(76) # close/toggle
                if n==20: key(71) # pause
                if n==24: key(71) # resume
                if n==30: resize(960,720)
                if n==37: resize(640,512)
                if n==43: key(69) # reset
                if n==50:
                    packet=bytearray(32);packet[0]=12;sock.sendall(packet) # expose
                sync.sendall(b"+")
    except EOFError:
        pass
    finally:
        sock.close();sync.close()
        assert proc.wait(timeout=8)==0,proc.stderr.read()
    assert len(frames)==68
    after=resource.getrusage(resource.RUSAGE_CHILDREN)
    ms=1000*((after.ru_utime-before.ru_utime)+(after.ru_stime-before.ru_stime))/len(frames)
    return frames,total,ms,(time.monotonic()-t0)

def main():
    with tempfile.TemporaryDirectory(prefix="mgb-x11-") as tmp:
        d=Path(tmp)
        rom=d/"fixture.gb";fixture(rom)
        build_pair(d)
        cached,cb,cc,_=session(d/"cache",rom,d/"cached-home")
        full,fb,fc,_=session(d/"full",rom,d/"full-home")
        assert cached==full,next((i for i,(a,b) in enumerate(zip(cached,full)) if a!=b),None)
        assert cb<fb,(cb,fb)
        print(f"X11 damage: {len(full)} exact composed frames, {cb} vs {fb} image-wire bytes, {cc:.2f} vs {fc:.2f} CPU ms/frame")
if __name__=="__main__":
    main()
