"""Capture the public-domain BWV 846, bars 1-4, from BACH.ZE PSG writes."""
import wave
import numpy as np
from test_sky import boot, DEST, ScriptedBackend, scan, render_graphics

def verify(m, app):
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14_000_000)
    m.pio.a.int_enable=m.pio.b.int_enable=False
    serial.push_line('RUN /BIN/BACH.ZE')
    bank=ch=now=0
    period=[0]*8
    volume=[0]*8
    shape=[0]*8
    trace=[]
    attacks=[]
    def write(port,value):
        nonlocal bank,ch
        m.bus._io_write(port,value)
        port &= 255
        if port not in (72,73):
            return
        if port==73 and value in (248,249):
            bank=value&1
            return
        if port==72:
            ch=bank*4+((value>>5)&3)
            if value&16:
                volume[ch]=15-(value&15)
            elif ch!=3:
                period[ch]=value&15
        elif value&224==160:
            shape[ch]=value&31
        else:
            period[ch]|=(value&63)<<4
            if period[ch]:
                attacks.append(now)
        trace.append((now,period.copy(),volume.copy(),shape.copy()))
    m.cpu.set_output_callback(write)
    def run():
        nonlocal now
        m.run_ticks(8192)
        now+=8192
    def press(key):
        for code in (key,240,key):
            scan(m,code)
        for _ in range(300):
            run()
    for _ in range(36000):
        run()
        if len(attacks)==129:
            break
    assert len(attacks)==129,(len(attacks),serial.text()[-100:])
    print('Loop seconds',(attacks[-1]-attacks[0])/7372800)
    assert all(any(v[i] for _,_,v,_ in trace) for i in range(8))
    assert any(16 in s for _,_,_,s in trace)
    render(trace,attacks[0],attacks[-1])
    press(0x29)
    assert not any(volume)
    press(0x16)
    press(0x2d)
    assert volume[0]==0 and any(volume)
    press(0x15)
    assert not any(volume) and bank==0 and not m.gpu.mode_active
    print('BACH PASS')

def render(trace,start,end):
    # Approximate the register sequence at 48 kHz. The physical oscillator
    # and noise phases are not synchronized to emulator batch boundaries.
    rate=48000
    out=np.zeros(round((end-start)*rate/7372800))
    phase=np.zeros(8)
    noise=np.random.default_rng(846)
    for (t,p,v,s),(stop,*_) in zip(trace,trace[1:]):
        if t<start or t>=end or stop<=t:
            continue
        a,b=[round((x-start)*rate/7372800) for x in (t,stop)]
        x=np.arange(b-a)
        gain=128 if any(v[4:]) else 256
        for i in range(8):
            if i==3:
                if v[i]:
                    out[a:b]+=gain*v[i]*noise.choice([-1,1],size=len(x)//7+1)[x//7]
            elif p[i]:
                step=126000000/(1126*p[i]*rate)
                pos=((phase[i]+x*step)%1*16).astype(int)
                phase[i]=(phase[i]+len(x)*step)%1
                sig=(2*pos-15)/16 if s[i]==16 else np.where(pos<(s[i] or 8),1,-1)
                out[a:b]+=sig*v[i]*gain
    assert 0<abs(out).max()<32767
    with wave.open(str(DEST/'BACH.wav'),'wb') as f:
        f.setparams((1,2,rate,0,'NONE','NONE'))
        f.writeframes(out.astype('<i2').tobytes())

if __name__=='__main__':
    boot('BACH',verify)
