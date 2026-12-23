#!/usr/bin/env python3
"""Builds the web version's audio: one MP3 per voice and mode, plus web/data.json.

Usage: python3 tools/web_build.py web   (then publish web/ with index.html)
Each MP3 holds that mode's recorded lines back to back with short silences; data.json
gives each line's start and length in it, and the scripts the page paces.
"""
import json, os, struct, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
RES = os.path.join(HERE, '..', 'Stillwave', 'Resources')
OUT = sys.argv[1]
SR = 24000
GAP = int(0.5 * SR)

def fnv(text):
    h = 0x811C9DC5
    for b in text.encode('utf-8'):
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return '%08x' % h

scripts = json.load(open(os.path.join(RES, 'Scripts.json')))['modes']
manifest = json.load(open(os.path.join(RES, 'VoiceManifest.json')))
os.makedirs(os.path.join(OUT, 'v'), exist_ok=True)

data = {'modes': {}, 'voices': []}
for mode, ms in scripts.items():
    data['modes'][mode] = [
        {'section': s['section'], 'priority': s['priority'],
         'lines': [{'id': l['id'], 'text': l['text'], 'pause': l['pause']} for l in s['lines']]}
        for s in ms['segments']]

for voice in manifest['voices']:
    entry = {'key': voice['key'], 'name': voice['name'], 'detail': voice['detail'], 'modes': {}}
    for mode, ms in scripts.items():
        pcm = bytearray()
        clips = {}
        for seg in ms['segments']:
            for line in seg['lines']:
                rec = voice['lines'].get(line['id'])
                if not rec or rec['hash'] != fnv(line['text']):
                    continue
                path = os.path.join(RES, 'Voices', rec['file'] + '.m4a')
                raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-f', 's16le', '-ac', '1',
                                      '-ar', str(SR), '-'], capture_output=True, check=True).stdout
                start = len(pcm) // 2
                pcm += raw
                clips[line['id']] = [round(start / SR, 3), round(len(raw) / 2 / SR, 3)]
                pcm += b'\0' * (GAP * 2)
        if not clips:
            continue
        name = f"v/{voice['key']}_{mode}.mp3"
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '1', '-i', '-',
                        '-codec:a', 'libmp3lame', '-b:a', '48k', os.path.join(OUT, name)],
                       input=bytes(pcm), check=True)
        entry['modes'][mode] = {'file': name, 'clips': clips}
    data['voices'].append(entry)
    print(voice['key'], len(entry['modes']), 'modes', flush=True)

json.dump(data, open(os.path.join(OUT, 'data.json'), 'w'), separators=(',', ':'))
