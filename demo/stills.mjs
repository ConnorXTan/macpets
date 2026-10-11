// Review stills: bundles once, then renders the given frames of both cuts.
// node stills.mjs <outDir> <frame> [frame...]
// IDS=MacPetsCute,MacPetsCuteVertical picks other compositions.
import path from "node:path";
import { bundle } from "@remotion/bundler";
import { renderStill, selectComposition } from "@remotion/renderer";

const [outDir, ...frames] = process.argv.slice(2);
const serveUrl = await bundle({ entryPoint: path.resolve("src/index.ts") });
const ids = (process.env.IDS ?? "MacPetsDemo,MacPetsDemoVertical").split(",");
for (const id of ids) {
  const composition = await selectComposition({ serveUrl, id });
  for (const f of frames.map(Number)) {
    const output = path.join(outDir, `${id.endsWith("Vertical") ? "port" : "land"}-${String(f).padStart(4, "0")}.png`);
    await renderStill({ serveUrl, composition, frame: f, output, scale: 0.5 });
    console.log(output);
  }
}
