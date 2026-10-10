import React from "react";
import { Composition, Folder } from "remotion";
import { MacPetsDemo } from "./MacPetsDemo";
import { Back } from "./scenes/Back";
import { Chart } from "./scenes/Chart";
import { Front } from "./scenes/Front";
import { Guide } from "./scenes/Guide";
import { Moods } from "./scenes/Moods";
import { FPS, LANDSCAPE, PORTRAIT, SCENES, TOTAL_DURATION } from "./timings";

const scenes = [
  { id: "Front", component: Front, length: SCENES.front },
  { id: "Guide", component: Guide, length: SCENES.guide },
  { id: "Moods", component: Moods, length: SCENES.moods },
  { id: "Chart", component: Chart, length: SCENES.chart },
  { id: "Back", component: Back, length: SCENES.back },
];

export const RemotionRoot: React.FC = () => (
  <>
    {/* Landscape for the website and YouTube, portrait for Reels, TikTok and Shorts. */}
    <Composition id="MacPetsDemo" component={MacPetsDemo} durationInFrames={TOTAL_DURATION} fps={FPS} {...LANDSCAPE} />
    <Composition id="MacPetsDemoVertical" component={MacPetsDemo} durationInFrames={TOTAL_DURATION} fps={FPS} {...PORTRAIT} />
    <Folder name="Scenes">
      {scenes.map((s) => (
        <Composition key={s.id} id={s.id} component={s.component} durationInFrames={s.length} fps={FPS} {...LANDSCAPE} />
      ))}
    </Folder>
    <Folder name="ScenesVertical">
      {scenes.map((s) => (
        <Composition key={s.id} id={`${s.id}Vertical`} component={s.component} durationInFrames={s.length} fps={FPS} {...PORTRAIT} />
      ))}
    </Folder>
  </>
);
