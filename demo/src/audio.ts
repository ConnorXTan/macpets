/**
 * The soundtrack's cue sheet and mix. Every cue is derived from timings.ts, in
 * frames of the full video, so moving a scene or a beat moves its sound too.
 * The sound files live in public/audio/ (see CREDITS.md); the SFX come from
 * audio/make_sfx.py.
 */
import { getStaticFiles } from "remotion";
import { BEATS, FPS, SCENES, SCENE_START, TOTAL_DURATION, TRANSITION } from "./timings";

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
  /** Music under the purr. */
  musicDucked: 0.18,
  purr: 0.3,
  /** Each heart's pop is this times a random 0.5–0.8. */
  pops: 0.22,
  whoosh: 0.2,
  shimmer: 0.3,
  chime: 0.18,
  dim: 0.55,
  /** A sticker slapping on, or a bag landing on the shelf. */
  slap: 0.35,
};

/** Ramps, in frames. */
export const RAMP = {
  duck: Math.round(0.4 * FPS),
  purrIn: Math.round(0.4 * FPS),
  purrOut: Math.round(0.5 * FPS),
  musicOut: Math.round(2 * FPS),
};

/**
 * Hearts spawn on the first petted frame and then every 0.32 s (Floaters.swift,
 * `interval(.heart)`), checked once per rendered frame, so every 20 frames.
 */
export const HEART_EVERY = Math.ceil(0.32 * FPS - 1e-6);

/** The last frame of a scene before the next one starts turning in. */
const sceneEnd = (name: keyof typeof SCENES) => SCENE_START[name] + SCENES[name] - TRANSITION;

/**
 * The two stretches where Mochi is being petted: the front, which opens with
 * the hand already down, and the guide from the moment the light drops. The
 * purr plays over each and the hearts pop; each end is clamped to the clip's
 * petted segment (see Soundtrack).
 */
export const PETTING = [
  { name: "front", from: SCENE_START.front, petted: -BEATS.front.dark, to: sceneEnd("front") },
  { name: "guide", from: SCENE_START.guide + BEATS.guide.dark, petted: 0, to: sceneEnd("guide") },
] as const;

/** How far ahead of a turn the whoosh starts, so it swells across it. */
const WHOOSH_LEAD = 6;

/** One-shot cues, in frames of the full video. */
export const CUES = {
  /** Snapped to the nearest beat of the track. */
  title: onBeat(SCENE_START.front + BEATS.front.title),
  turns: (["guide", "moods", "chart", "back"] as const).map((s) => SCENE_START[s] - WHOOSH_LEAD),
  handDim: SCENE_START.guide + BEATS.guide.dark - 6,
  /** Each bag lands on the shelf (the drop is 22 frames). */
  bagsLand: [0, 1, 2].map((i) => SCENE_START.moods + BEATS.moods.bags + i * BEATS.moods.stagger + 22),
  /** You pass maya on the board. */
  overtake: SCENE_START.chart + BEATS.chart.swap + 4,
  stickers: [
    SCENE_START.front + BEATS.front.burst,
    SCENE_START.chart + BEATS.chart.burst,
    SCENE_START.back + BEATS.back.burst,
  ],
  backTitle: SCENE_START.back + BEATS.back.title + 6,
  musicFadeOut: TOTAL_DURATION - RAMP.musicOut,
};
