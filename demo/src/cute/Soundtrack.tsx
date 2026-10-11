import React from "react";
import { Audio } from "@remotion/media";
import { interpolate, random, staticFile } from "remotion";
import { FILES, HEART_EVERY, MIX, MUSIC, RAMP, hasMusic } from "../audio";
import { useLayout } from "../layout";
import { stampFrames } from "./components/PawTrail";
import { helloTrail } from "./scenes/Hello";
import { outroTrail } from "./scenes/Outro";
import { BEATS, FPS, SCENES, SCENE_START, TOTAL_DURATION, TURN } from "./timings";
import { clamp } from "./world";

/**
 * The fridge-door cut's sound, on the same files and mix as the kibble-bag
 * cut (see ../audio.ts and CREDITS.md). Every cue is derived from
 * timings.ts, so moving a beat moves its sound.
 */

/** The music beat nearest to a frame, so a sting lands in time with the track. */
const onBeat = (frame: number) => {
  const beats = Math.round((frame / FPS - MUSIC.firstDownbeat) / MUSIC.beat);
  return Math.round((MUSIC.firstDownbeat + beats * MUSIC.beat) * FPS);
};

/** The last frame of a scene before the next one starts showing through the paw. */
const sceneEnd = (name: keyof typeof SCENES) => SCENE_START[name] + SCENES[name] - TURN;

/** Where something is purring: Mochi under the hand, then Louie once he's developed. */
const PURRS = [
  { from: SCENE_START.pet + BEATS.pet.dark, to: sceneEnd("pet"), gain: 1 },
  { from: SCENE_START.photo + BEATS.photo.hearts, to: sceneEnd("photo"), gain: 0.6 },
];

/** A print lands about halfway through being pressed on. */
const LAND = 12;
const PRINTS = [
  SCENE_START.hello + BEATS.hello.print,
  SCENE_START.pet + BEATS.pet.print,
  ...[0, 1, 2].map((i) => SCENE_START.moods + BEATS.moods.prints + i * BEATS.moods.stagger),
  SCENE_START.photo + BEATS.photo.photo,
  SCENE_START.photo + BEATS.photo.mac,
  SCENE_START.outro + BEATS.outro.card,
].map((f) => f + LAND);

const TURNS = (["pet", "moods", "photo", "outro"] as const).map((s) => SCENE_START[s]);

/** One heart pop for each heart Mochi's clip spawns while he's petted (from the first petted frame, every HEART_EVERY). */
const PET_HEARTS = Array.from(
  { length: Math.ceil((sceneEnd("pet") - (SCENE_START.pet + BEATS.pet.dark)) / HEART_EVERY) },
  (_, i) => SCENE_START.pet + BEATS.pet.dark + i * HEART_EVERY,
);

const Purr: React.FC<{ from: number; to: number; gain: number }> = ({ from, to, gain }) => {
  const length = to - from;
  return (
    <Audio
      name="Purr"
      src={staticFile(FILES.purr)}
      from={from}
      durationInFrames={length + RAMP.purrOut}
      loop
      loopVolumeCurveBehavior="extend"
      volume={(f) => MIX.master * MIX.purr * gain * interpolate(f, [0, RAMP.purrIn, length, length + RAMP.purrOut], [0, 1, 1, 0], clamp)}
    />
  );
};

export const Soundtrack: React.FC = () => {
  const { portrait } = useLayout();
  const sfx = (gain: number) => MIX.master * gain;
  const hello = helloTrail(portrait);
  const outro = outroTrail(portrait);
  const steps = [
    ...stampFrames(SCENE_START.hello + BEATS.hello.trail, hello.steps, BEATS.hello.every),
    ...stampFrames(SCENE_START.outro + BEATS.outro.trail, outro.steps, BEATS.outro.every),
  ];

  return (
    <>
      {hasMusic() ? (
        <Audio
          name="Music"
          src={staticFile(MUSIC.file)}
          volume={(f) => {
            // Dips under the purrs, then fades out at the end.
            const duck = Math.max(
              ...PURRS.map((p) => interpolate(f, [p.from - RAMP.duck, p.from, p.to, p.to + RAMP.duck], [0, p.gain, p.gain, 0], clamp)),
            );
            return (
              MIX.master *
              interpolate(duck, [0, 1], [MIX.music, MIX.musicDucked]) *
              interpolate(f, [TOTAL_DURATION - RAMP.musicOut, TOTAL_DURATION], [1, 0], clamp)
            );
          }}
        />
      ) : null}

      {PURRS.map((p) => (
        <Purr key={p.from} {...p} />
      ))}
      {PET_HEARTS.map((at, i) => (
        <Audio key={at} name="Heart pop" src={staticFile(FILES.pops[i % FILES.pops.length])} from={at} volume={sfx(MIX.pops * (0.5 + 0.3 * random(`pop-${at}`)))} />
      ))}

      {/* Footprints: the softest pitter-patter. */}
      {steps.map((at, i) => (
        <Audio key={at} name="Paw step" src={staticFile(FILES.pops[i % FILES.pops.length])} from={at} volume={sfx(0.07 + 0.04 * random(`step-${at}`))} />
      ))}
      {PRINTS.map((at, i) => (
        <Audio key={at} name="Print pressed on" src={staticFile(FILES.pops[(i + 2) % FILES.pops.length])} from={at} volume={sfx(MIX.slap * 0.75)} />
      ))}
      {TURNS.map((at) => (
        <React.Fragment key={at}>
          <Audio name="Paw stamps" src={staticFile(FILES.pops[0])} from={at + 8} volume={sfx(MIX.slap)} />
          <Audio name="Paw opens" src={staticFile(FILES.whoosh)} from={at + 12} volume={sfx(MIX.whoosh)} />
        </React.Fragment>
      ))}

      <Audio name="Chime: name" src={staticFile(FILES.chime)} from={onBeat(SCENE_START.hello + BEATS.hello.title)} volume={sfx(MIX.chime)} />
      <Audio name="Dim: hand over the sensor" src={staticFile(FILES.dim)} from={SCENE_START.pet + BEATS.pet.dark - 6} volume={sfx(MIX.dim * 0.8)} />
      <Audio name="Click: XP tape" src={staticFile(FILES.click)} from={SCENE_START.pet + BEATS.pet.xp} volume={sfx(0.4)} />
      <Audio name="Shimmer: Louie develops" src={staticFile(FILES.shimmer)} from={SCENE_START.photo + BEATS.photo.develop} volume={sfx(MIX.shimmer)} />
      <Audio name="Chime: outro" src={staticFile(FILES.chime)} from={SCENE_START.outro + BEATS.outro.title} volume={sfx(MIX.chime)} />
    </>
  );
};
