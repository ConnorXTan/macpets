# HyperFrames promo

A second promo, made with [HyperFrames](https://github.com/heygen-com/hyperframes)
(HTML compositions rendered to MP4) to compare with the Remotion video in
`demo/`. A 29 s "nature documentary" about the pet, in two projects:
`macpets-promo` (1920×1080) and `macpets-promo-vertical` (1080×1920). Each
has its brief (`BRIEF.md`), plan (`STORYBOARD.md`), narration (`SCRIPT.md`)
and frames (`compositions/frames/`). The HyperFrames skills are in
`.claude/skills`, so a Claude session started in this folder loads them.

## Render

```
./app-assets.sh                     # the app's own pictures → assets/app-* (gitignored)
export PATH="$HOME/.nvm/versions/node/v24.15.0/bin:$PATH"   # needs Node 22+
export HYPERFRAMES_SKIP_SKILLS=1    # keeps the CLI from installing its skills globally
cd macpets-promo                    # or macpets-promo-vertical
npx hyperframes preview             # Studio: watch and edit
npx hyperframes render --quality high --output renders/video.mp4
```

Needs FFmpeg. Making the narration again needs Kokoro in a Python
environment: `python3.12 -m venv .venv && .venv/bin/pip install kokoro-onnx
soundfile`, then `HYPERFRAMES_PYTHON=.venv/bin/python`.

The music (`assets/bgm/track.wav`) is MusicGen medium, made outside the
skill's own script (which uses the small model): `.venv/bin/pip install
transformers torch`, the prompt and seed in `audio_meta.json`, half precision
on the GPU (full precision ran a 16 GB Mac out of memory), then trimmed to the
cut, faded and set to −16 LUFS. The bed plays at `data-volume="1"` with the
skill's voiceover carve (`hyperframes-audio/scripts/carve.mjs`). The carve
already ducks the bed under the voice, so the assembler's default 0.12 on top
of it left the music 35 dB under the narration, effectively silent.

Running the skill's `assemble-index.mjs` again: it moves each frame's clips
into `index.html` and removes them from the frame file, so restore the
frames from git first. Sounds and credits: `CREDITS.md`.
