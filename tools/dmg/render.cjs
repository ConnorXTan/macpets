// Renders background.html to background.png and background@2x.png, the disk
// image window's background for normal and Retina screens. Only needed when
// the design changes; the PNGs are committed.
//
//   npm install --prefix /tmp/pw playwright@1.58.2
//   NODE_PATH=/tmp/pw/node_modules node tools/dmg/render.cjs
const path = require("path");
const { chromium } = require("playwright");

(async () => {
  const browser = await chromium.launch();
  for (const scale of [1, 2]) {
    const page = await browser.newPage({ viewport: { width: 640, height: 420 }, deviceScaleFactor: scale });
    await page.goto("file://" + path.join(__dirname, "background.html"));
    await page.evaluate(() => document.fonts.ready);
    const out = path.join(__dirname, scale === 1 ? "background.png" : "background@2x.png");
    await page.screenshot({ path: out });
    console.log("wrote", out);
  }
  await browser.close();
})();
