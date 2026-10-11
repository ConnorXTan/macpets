import React from "react";
import { Composition, Folder } from "remotion";
import { MacPetsDemo } from "./MacPetsDemo";
import { Back } from "./scenes/Back";
import { Chart } from "./scenes/Chart";
import { Front } from "./scenes/Front";
import { Guide } from "./scenes/Guide";
import { Moods } from "./scenes/Moods";
import { FPS, LANDSCAPE, PORTRAIT, SCENES, TOTAL_DURATION } from "./timings";
import { MacPetsCute } from "./cute/MacPetsCute";
import { Hello } from "./cute/scenes/Hello";
import { Moods as CuteMoods } from "./cute/scenes/Moods";
import { Outro } from "./cute/scenes/Outro";
import { Pet } from "./cute/scenes/Pet";
import { Photo } from "./cute/scenes/Photo";
import { SCENES as CUTE_SCENES, TOTAL_DURATION as CUTE_DURATION } from "./cute/timings";

const scenes = [
  { id: "Front", component: Front, length: SCENES.front },
  { id: "Guide", component: Guide, length: SCENES.guide },
  { id: "Moods", component: Moods, length: SCENES.moods },
  { id: "Chart", component: Chart, length: SCENES.chart },
  { id: "Back", component: Back, length: SCENES.back },
];

const cuteScenes = [
  { id: "CuteHello", component: Hello, length: CUTE_SCENES.hello },
  { id: "CutePet", component: Pet, length: CUTE_SCENES.pet },
  { id: "CuteMoods", component: CuteMoods, length: CUTE_SCENES.moods },
  { id: "CutePhoto", component: Photo, length: CUTE_SCENES.photo },
  { id: "CuteOutro", component: Outro, length: CUTE_SCENES.outro },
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

    {/* The fridge-door cut: the website's world, 20 seconds. */}
    <Composition id="MacPetsCute" component={MacPetsCute} durationInFrames={CUTE_DURATION} fps={FPS} {...LANDSCAPE} />
    <Composition id="MacPetsCuteVertical" component={MacPetsCute} durationInFrames={CUTE_DURATION} fps={FPS} {...PORTRAIT} />
    <Folder name="CuteScenes">
      {cuteScenes.map((s) => (
        <Composition key={s.id} id={s.id} component={s.component} durationInFrames={s.length} fps={FPS} {...LANDSCAPE} />
      ))}
    </Folder>
    <Folder name="CuteScenesVertical">
      {cuteScenes.map((s) => (
        <Composition key={s.id} id={`${s.id}Vertical`} component={s.component} durationInFrames={s.length} fps={FPS} {...PORTRAIT} />
      ))}
    </Folder>
  </>
);
