import React from "react";
import { AbsoluteFill } from "remotion";
import { TransitionSeries, linearTiming } from "@remotion/transitions";
import { flip } from "@remotion/transitions/flip";
import { Soundtrack } from "./components/Soundtrack";
import { Back } from "./scenes/Back";
import { Chart } from "./scenes/Chart";
import { Front } from "./scenes/Front";
import { Guide } from "./scenes/Guide";
import { Moods } from "./scenes/Moods";
import { SCENES, TRANSITION } from "./timings";
import { ink } from "./world";

/** The bag turning in the hand to its next panel. */
const turn = (
  <TransitionSeries.Transition
    presentation={flip({ direction: "from-right", perspective: 2400 })}
    timing={linearTiming({ durationInFrames: TRANSITION })}
  />
);

/**
 * The whole demo, about 26 seconds: one bag of Mac Pets read panel by
 * panel. The same scenes make both cuts; each lays itself out for the frame
 * it's given (see layout.ts). Scene lengths and the turns live in
 * timings.ts, sound cues in audio.ts.
 */
export const MacPetsDemo: React.FC = () => (
  <AbsoluteFill style={{ background: ink.navy }}>
    <TransitionSeries>
      <TransitionSeries.Sequence name="Front" durationInFrames={SCENES.front} premountFor={30}>
        <Front />
      </TransitionSeries.Sequence>
      {turn}
      <TransitionSeries.Sequence name="Petting guide" durationInFrames={SCENES.guide} premountFor={30}>
        <Guide />
      </TransitionSeries.Sequence>
      {turn}
      <TransitionSeries.Sequence name="Moods" durationInFrames={SCENES.moods} premountFor={30}>
        <Moods />
      </TransitionSeries.Sequence>
      {turn}
      <TransitionSeries.Sequence name="Friends chart" durationInFrames={SCENES.chart} premountFor={30}>
        <Chart />
      </TransitionSeries.Sequence>
      {turn}
      <TransitionSeries.Sequence name="Back" durationInFrames={SCENES.back} premountFor={30}>
        <Back />
      </TransitionSeries.Sequence>
    </TransitionSeries>
    <Soundtrack />
  </AbsoluteFill>
);
