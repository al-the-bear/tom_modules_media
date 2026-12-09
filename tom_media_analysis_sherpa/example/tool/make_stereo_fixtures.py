#!/usr/bin/env python3
"""Writes the example's two stereo fixtures and their loudness references.

The other fixtures are the media probe's (retired; archived in `tom_archived`,
`code/261207_tom-media-probe/tom_modules/tom_media_probe/assets`), mono, with
references FFmpeg measured on their mono mix. EBU R128
measures each channel of a stereo file before summing them, so the analyzer
is held to stereo references as well:

- `stereo_tone.flac`: EBU Tech 3341 case 1, a 1 kHz sine at -23 dBFS in both
  channels for 20 s, which reads -23.0 LUFS.
- `stereo_split.flac`: 30 s of `en_two` (speech) in the left channel and
  `m120_c_major` (music, repeated) 6 dB lower in the right. Its mono mix
  (the mean of the channels) averages two unrelated signals and reads 6 LU
  lower (-30.4 against -24.3 LUFS): a meter that mixes down first misses
  the reference by far.

Each reference is what FFmpeg's `ebur128` filter measures for the file at
48 kHz with both channels. Needs ffmpeg; run from the example's folder:

    python3 tool/make_stereo_fixtures.py
"""
import json
import os
import re
import subprocess

# The analysis fixtures are tom_media_demo_kit's, shared with the demo app.
HERE = os.path.join(os.path.dirname(__file__), '..', '..', '..',
                    'tom_media_demo_kit', 'assets', 'analysis')


def run(*args):
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
                    *args], check=True)


def ebur128(path):
    """FFmpeg's EBU R128 meter over the file in stereo at 48 kHz."""
    out = subprocess.run(
        ['ffmpeg', '-hide_banner', '-nostats', '-i', path, '-ar', '48000',
         '-af', 'ebur128=peak=sample', '-f', 'null', '-'],
        capture_output=True, text=True).stderr
    shorts = [float(m) for m in re.findall(r' S:\s*(-?[\d.]+)', out)
              if float(m) > -70]
    summary = out[out.rindex('Summary:'):]

    def value(name):
        return float(re.search(name + r':\s*(-?[\d.]+)', summary).group(1))
    return {'integratedLufs': value(r'\bI'),
            'rangeLu': value('LRA'),
            'shortTermMaxLufs': max(shorts) if shorts else None,
            'samplePeakDbfs': value('Peak'),
            'meter': 'FFmpeg ebur128, stereo, 48 kHz'}


def write(name, source, seconds):
    path = os.path.join(HERE, name + '.flac')
    with open(os.path.join(HERE, name + '.json'), 'w') as f:
        json.dump({'source': source, 'seconds': seconds,
                   'loudness': ebur128(path)}, f, indent=2)
        f.write('\n')


def main():
    tone = os.path.join(HERE, 'stereo_tone.flac')
    run('-f', 'lavfi', '-i',
        'sine=frequency=1000:sample_rate=48000:duration=20',
        '-af', 'volume=-23dB:precision=double,'
        # lavfi's sine is at 1/8 of full scale: lift it to full first.
        'volume=18.0618dB:precision=double,pan=stereo|c0=c0|c1=c0',
        '-c:a', 'flac', tone)
    write('stereo_tone',
          'EBU Tech 3341 case 1: 1 kHz sine at -23 dBFS in both channels, '
          'generated', 20.0)

    split = os.path.join(HERE, 'stereo_split.flac')
    run('-i', os.path.join(HERE, 'en_two.flac'),
        '-stream_loop', '-1', '-i', os.path.join(HERE, 'm120_c_major.flac'),
        '-filter_complex',
        '[0:a]aresample=48000,atrim=0:30,asetpts=N/SR/TB[l];'
        '[1:a]aresample=48000,atrim=0:30,asetpts=N/SR/TB,volume=-6dB[r];'
        '[l][r]join=inputs=2:channel_layout=stereo[out]',
        '-map', '[out]', '-c:a', 'flac', split)
    write('stereo_split',
          'en_two (FLEURS, CC-BY-4.0) in the left channel, m120_c_major '
          '(generated) 6 dB lower in the right, 30 s', 30.0)


if __name__ == '__main__':
    main()
