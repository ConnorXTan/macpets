import React from "react";
import { Composition, Folder } from "remotion";
import { MacPetsDemo } from "./MacPetsDemo";
import { HandPreview } from "./dev/HandPreview";
import { Friends } from "./scenes/Friends";
import { Hook } from "./scenes/Hook";
import { Outro } from "./scenes/Outro";
import { OwnPet } from "./scenes/OwnPet";
import { PetIt } from "./scenes/PetIt";
import { FPS, LANDSCAPE, PORTRAIT, SCENES, TOTAL_DURATION } from "./timings";

const scenes = [
  { id: "Hook", component: Hook, length: SCENES.hook },
  { id: "PetIt", component: PetIt, length: SCENES.pet },
  { id: "OwnPet", component: OwnPet, length: SCENES.ownPet },
  { id: "Friends", component: Friends, length: SCENES.friends },
  { id: "Outro", component: Outro, length: SCENES.outro },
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
    <Folder name="Dev">
      <Composition id="HandPreview" component={HandPreview} durationInFrames={1} fps={FPS} width={960} height={720} />
    </Folder>
  </>
);
