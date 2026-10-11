import React from "react";
import { AbsoluteFill, useVideoConfig } from "remotion";
import { TransitionSeries, linearTiming } from "@remotion/transitions";
import { pawIris } from "./pawIris";
import { Hello } from "./scenes/Hello";
import { Moods } from "./scenes/Moods";
import { Outro } from "./scenes/Outro";
import { Pet } from "./scenes/Pet";
import { Photo } from "./scenes/Photo";
import { Soundtrack } from "./Soundtrack";
import { SCENES, TURN } from "./timings";
import { door } from "./world";

/**
 * The fridge-door cut, 20 seconds: Mac Pets told as prints held up on the
 * website's sage door, with a paw print opening onto each next scene. The
 * same scenes make the landscape and the vertical cut; each lays itself out
 * for the frame it's given (see ../layout.ts). Scene lengths and beats live
 * in timings.ts, sound in Soundtrack.tsx.
 */
export const MacPetsCute: React.FC = () => {
  const { width, height } = useVideoConfig();
  return (
    <AbsoluteFill style={{ background: door.enamel }}>
      <TransitionSeries>
        <TransitionSeries.Sequence name="Hello" durationInFrames={SCENES.hello} premountFor={30}>
          <Hello />
        </TransitionSeries.Sequence>
        <TransitionSeries.Transition presentation={pawIris({ width, height })} timing={linearTiming({ durationInFrames: TURN })} />
        <TransitionSeries.Sequence name="Petting" durationInFrames={SCENES.pet} premountFor={30}>
          <Pet />
        </TransitionSeries.Sequence>
        <TransitionSeries.Transition presentation={pawIris({ width, height })} timing={linearTiming({ durationInFrames: TURN })} />
        <TransitionSeries.Sequence name="Moods" durationInFrames={SCENES.moods} premountFor={30}>
          <Moods />
        </TransitionSeries.Sequence>
        <TransitionSeries.Transition presentation={pawIris({ width, height })} timing={linearTiming({ durationInFrames: TURN })} />
        <TransitionSeries.Sequence name="Your own pet" durationInFrames={SCENES.photo} premountFor={30}>
          <Photo />
        </TransitionSeries.Sequence>
        <TransitionSeries.Transition presentation={pawIris({ width, height })} timing={linearTiming({ durationInFrames: TURN })} />
        <TransitionSeries.Sequence name="Get it" durationInFrames={SCENES.outro} premountFor={30}>
          <Outro />
        </TransitionSeries.Sequence>
      </TransitionSeries>
      <Soundtrack />
    </AbsoluteFill>
  );
};
