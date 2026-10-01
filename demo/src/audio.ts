/**
 * The soundtrack's cue sheet and mix. Every cue is derived from timings.ts, in
 * frames of the full video, so moving a scene or a beat moves its sound too.
 * The sound files live in public/audio/ (see CREDITS.md); the SFX come from
 * audio/make_sfx.py.
 */
import { getStaticFiles } from "remotion";
import { BEATS, FPS, SCENE_START, TOTAL_DURATION } from "./timings";

/**
 * Background music, from public/audio/music.mp3. It plays only when this is
 * true *and* the file is in public/ (checked with getStaticFiles()), so the
 * video renders without it until the track lands.
 */
export const MUSIC = {
  enabled: true,
  file: "audio/music.mp3",
  /** "Rainbows" (110 BPM): first downbeat and beat length, in seconds. */
  firstDownbeat: 1.15,
  beat: 60 / 110,
  credit: 'Music: "Rainbows" by Kevin MacLeod (incompetech.com), CC BY 4.0',
};

/** True when the music is switched on and the file is in public/. */
export const hasMusic = () =>
  MUSIC.enabled && getStaticFiles().some((f) => f.name.replace(/\\/g, "/") === MUSIC.file);

/** The music beat nearest to a frame, so a sting lands in time with the track. */
const onBeat = (frame: number) => {
  const beats = Math.round((frame / FPS - MUSIC.firstDownbeat) / MUSIC.beat);
  return Math.round((MUSIC.firstDownbeat + beats * MUSIC.beat) * FPS);
};

export const FILES = {
  purr: "audio/purr.m4a",
  dog: "audio/dog-thump.m4a",
  pops: ["audio/sfx/pop1.wav", "audio/sfx/pop2.wav", "audio/sfx/pop3.wav"],
  whoosh: "audio/sfx/whoosh.wav",
  shimmer: "audio/sfx/shimmer.wav",
  chime: "audio/sfx/chime.wav",
  dim: "audio/sfx/dim.wav",
  click: "audio/sfx/click.wav",
};

/** Linear gains (1 = the file as is). `master` scales everything. */
export const MIX = {
  master: 2.5,
  music: 0.35,
  /** Music under the purr and the dog. */
  musicDucked: 0.18,
  purr: 0.3,
  dog: 0.26,
  /** Each heart's pop is this times a random 0.5–0.8. */
  pops: 0.22,
  whoosh: 0.22,
  shimmer: 0.3,
  chime: 0.18,
  dim: 0.55,
  badge: 0.35,
};

/** Ramps, in frames. */
export const RAMP = {
  duck: Math.round(0.4 * FPS),
  purrIn: Math.round(0.5 * FPS),
  purrOut: Math.round(0.6 * FPS),
  musicOut: Math.round(2 * FPS),
};

/**
 * Hearts spawn on the first petted frame and then every 0.32 s (Floaters.swift,
 * `interval(.heart)`), checked once per rendered frame, so every 20 frames.
 */
export const HEART_EVERY = Math.ceil(0.32 * FPS - 1e-6);

/**
 * The petted stretches: the hand goes dark over the pet until it crossfades
 * to its happy bounce. The purr (or the dog) plays over each and the hearts
 * pop; the end is clamped to the clip's petted segment from the manifest.
 */
export const PETTING = {
  mochi: {
    clip: "petted",
    sound: "purr",
    from: SCENE_START.hand + BEATS.hand.dark,
    glow: SCENE_START.hand + BEATS.hand.glow,
  },
  dog: {
    clip: "dog",
    sound: "dog",
    from: SCENE_START.ownPet + BEATS.ownPet.toNotch + BEATS.ownPet.dog.dark,
    glow: SCENE_START.ownPet + BEATS.ownPet.toNotch + BEATS.ownPet.dog.glow,
  },
} as const;

/** How far ahead of a crossfade the whoosh starts, so it swells across it. */
const WHOOSH_LEAD = 8;

/** One-shot cues, in frames of the full video. */
export const CUES = {
  hookPush: SCENE_START.hook + 4,
  /** Snapped to the nearest beat (frame 102, beat 2 of the first bar). */
  title: onBeat(SCENE_START.hook + BEATS.hook.title),
  toHand: SCENE_START.hand - WHOOSH_LEAD,
  handDim: SCENE_START.hand + BEATS.hand.dark - 6,
  toOwnHand: SCENE_START.ownHand - WHOOSH_LEAD,
  shutter: SCENE_START.ownHand + BEATS.ownHand.shutter,
  painted: SCENE_START.ownHand + BEATS.ownHand.painted + 4,
  fan: SCENE_START.ownHand + BEATS.ownHand.fan + 4,
  toMoods: SCENE_START.moods - WHOOSH_LEAD,
  toOwnPet: SCENE_START.ownPet - WHOOSH_LEAD,
  scan: SCENE_START.ownPet + BEATS.ownPet.scan,
  badge: SCENE_START.ownPet + BEATS.ownPet.badge + 2,
  toNotch: SCENE_START.ownPet + BEATS.ownPet.toNotch - 6,
  dogDim: SCENE_START.ownPet + BEATS.ownPet.toNotch + BEATS.ownPet.dog.dark - 6,
  toOutro: SCENE_START.outro - WHOOSH_LEAD,
  outroLogo: SCENE_START.outro + BEATS.outro.icon + 14,
  musicFadeOut: TOTAL_DURATION - RAMP.musicOut,
};
