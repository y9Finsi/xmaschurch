#!/usr/bin/env python3
"""Hand-authored, deterministic sound design for the rotary telephone."""
import argparse
import array
import math
import random
from pathlib import Path
import subprocess
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/audio/dream_2'
SR = 44100
TAU = 2 * math.pi

def write(name, data, level=.8, directory=OUT):
    peak = max(abs(x) for x in data) or 1
    pcm = array.array('h', (round(x / peak * level * 32767) for x in data))
    with wave.open(str(directory / name), 'wb') as f:
        f.setparams((1, 2, SR, len(pcm), 'NONE', 'not compressed'))
        f.writeframes(pcm.tobytes())

def ring():
    data = [0.] * round(2.40 * SR)
    for start, length in ((.0, .415), (.465, .379)):
        for i in range(round(length * 28)):
            at = start + i / 28.2 + .003 * math.sin(i * 2.7)
            step = round(max(0., at) * SR)
            f0 = (1128., 1397.)[i % 2]
            for j in range(round(.155 * SR)):
                t = j / SR
                body = math.sin(TAU*f0*t)*.7 + math.sin(TAU*f0*2.574*t)*.16
                body += math.sin(TAU*f0*1.573*t)*.27 + math.sin(TAU*f0*.439*t)*.16
                pulse = math.sin(TAU*186*t)*math.exp(-141*t)*.23
                data[step+j] += ((1-math.exp(-3900*t))*math.exp(-34*t)*body+pulse) * min(1., .65+i*.15)
    write('rotary_ring.wav', data, .72)

def busy():
    data = []
    for i in range(round(.70*SR)):
        t = i / SR
        gate = min(1., t*290., max(0., (.35-t)*280.))
        data.append(gate * (math.sin(TAU*425*t) + .08*math.sin(TAU*850*t)))
    write('rotary_busy.wav', data, .64)

def line():
    prng = random.Random(521270)
    data = []
    a, b = 0., 0.
    for i in range(round(3.6*SR)):
        t = i/SR
        raw = prng.uniform(-1., 1.)
        a += .2*(raw-a)
        b += .037*(a-b)
        flutter = .75 + .20*math.sin(TAU*2.7*t+.3*math.sin(TAU*5.1*t))
        data.append((a-b)*flutter + .024*math.sin(TAU*120*t))
    # A zero crossfade joins the looping electrical noise.
    edge = round(.035*SR)
    for j in range(edge):
        ratio = j/edge
        data[j] *= ratio
        data[-1-j] *= ratio
    write('rotary_line.wav', data, .54)

def holiday(directory):
    # Traditional public-domain Jingle Bells refrain (J. L. Pierpont, 1857),
    # performed as a small music-box / TV speaker line, no third-party sample.
    melody = [(64,1),(64,1),(64,2),(64,1),(64,1),(64,2),(64,1),(67,1),(60,1.35),(62,.65),(64,4),
              (65,1),(65,1),(65,1.4),(65,.6),(65,1),(64,1),(64,1),(64,.47),(64,.53),
              (62,1),(62,1),(64,1),(62,2),(67,2)]
    beat = .325
    duration = sum(count for _, count in melody) * beat
    data = [0.] * round(duration*SR)
    clock = 0.
    for midi, steps in melody:
        f = 440*2**((midi-69)/12)
        start = round(clock*SR)
        for j in range(min(round(beat * steps * 1.15 * SR), len(data)-start)):
            t = j/SR
            w = TAU*f*t
            body = math.sin(w)*.38 + math.sin(2*w)*.36 + math.sin(3.013*w)*.20 + math.sin(4.02*w)*.08
            data[start+j] += body*math.exp(-t*6.8)*min(t*1500,1.)
        clock += steps*beat
    for j in range(round(.05*SR)):
        data[-j-1] *= j/(.05*SR)
    write('holiday_music_box.wav', data, .64, directory)

def handset(ffmpeg):
    def mix(export, opts):
        command = [ffmpeg, '-nostdin', '-hide_banner', '-loglevel', 'error', '-y']
        command += [str(arg) for arg in opts]
        command += ['-ac', '1', '-ar', '44100', '-c:a', 'libvorbis', '-q:a', '4', str(OUT / export)]
        subprocess.run(command, cwd=ROOT, check=True)

    comp = 'acompressor=threshold=-18dB:ratio=3'
    band = 'highpass=f=340,lowpass=f=2950'
    laugh = 'assets/audio/sfx/it_laughs_at_you.wav'
    mix('handset_breath.ogg', [
        '-i', 'assets/audio/story_a/intro_breath.ogg', '-t', '1.26', '-af',
        'highpass=f=320,lowpass=f=2800,acompressor=threshold=-20dB:ratio=3,volume=2.25,afade=t=out:st=1.02:d=0.24',
    ])
    mix('handset_chuckle.ogg', [
        '-i', laugh, '-ss', '0.16', '-t', '0.59', '-af',
        f'{band},{comp},afade=t=out:st=0.41:d=0.18',
    ])
    mix('handset_laugh.ogg', [
        '-i', laugh, '-ss', '0.38', '-t', '1.55', '-af',
        f'{band},{comp},afade=t=out:st=1.31:d=0.24',
    ])
    with tempfile.TemporaryDirectory(prefix='dream2_music_') as temp:
        folder = Path(temp)
        holiday(folder)
        mix('handset_apartment.ogg', [
            '-stream_loop', '-1', '-i', 'assets/audio/story_a/old_tv.wav',
            '-i', folder / 'holiday_music_box.wav',
            '-i', 'assets/audio/day1_v2/spoon.ogg',
            '-i', 'assets/audio/foley_b/step_wood_02.ogg',
            '-i', 'assets/audio/foley_b/step_wood_04.ogg',
            '-filter_complex',
            '[0:a]volume=0.085[a];[1:a]volume=.29[b];[2:a]volume=.25,adelay=830[c];'
            '[3:a]volume=.18,adelay=1740[d];[4:a]volume=.15,adelay=2370[e];'
            '[3:a]volume=.13,adelay=3910[f];[2:a]volume=.18,adelay=5840[g];'
            '[a][b][c][d][e][f][g]amix=inputs=7:normalize=0,highpass=f=340,lowpass=f=2480,'
            'acompressor=threshold=-21dB:ratio=3,afade=t=out:st=13.2:d=0.48[phone]',
            '-map', '[phone]', '-t', '13.68',
        ])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ffmpeg', help='Also rebuild handset edits with this ffmpeg executable')
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    ring()
    busy()
    line()
    if args.ffmpeg:
        handset(args.ffmpeg)
