// SightLines people tracking, running in the background so the visuals never wait for it.
// Loads the MediaPipe pose model from the lib folder. Nothing goes online.
const WORKER_BUILD = '2026-11-26';   // must match BUILD in index.html

self.exports = {};
self.module = { exports: self.exports };
importScripts('mediapipe/vision_bundle.js');
const { PoseLandmarker, FilesetResolver } = self.module.exports;

let landmarker = null;
let GW = 160, GH = 120;

const url = p => new URL(p, self.location.href).href;
// problems are sent to the page once each, so they can go into the report from the panel
const noted = new Set();
function note(text) { text = String(text).slice(0, 300); if (noted.has(text)) return; noted.add(text); self.postMessage({ type: 'log', message: text }); }

async function makePose(delegate, opts) {
  return PoseLandmarker.createFromOptions(await FilesetResolver.forVisionTasks(url('mediapipe/wasm')), {
    baseOptions: { modelAssetPath: url('models/pose_landmarker_lite.task'), delegate },
    runningMode: 'VIDEO',
    numPoses: opts.maxPeople,
    outputSegmentationMasks: true,
    minPoseDetectionConfidence: opts.confidence,
    minPosePresenceConfidence: opts.confidence,
    minTrackingConfidence: 0.5
  });
}

self.onmessage = async (e) => {
  const msg = e.data;

  if (msg.type === 'init') {
    GW = msg.gw; GH = msg.gh;
    let used = null;
    for (const delegate of (msg.cpuOnly ? ['CPU'] : ['GPU', 'CPU'])) {
      try { landmarker = await makePose(delegate, msg.opts); used = delegate; break; }
      catch (err) { console.warn(`pose model failed on ${delegate}`, err); note(`pose model failed on ${delegate}: ${err && err.message || err}`); }
    }
    if (!landmarker) { self.postMessage({ type: 'error', message: 'pose model could not start' }); return; }
    self.postMessage({ type: 'ready', build: WORKER_BUILD, delegate: used });
    return;
  }

  if (msg.type === 'options' && landmarker) {
    try {
      landmarker.setOptions({ numPoses: msg.opts.maxPeople, minPoseDetectionConfidence: msg.opts.confidence, minPosePresenceConfidence: msg.opts.confidence });
    } catch (err) { console.warn(err); }
    return;
  }

  if (msg.type !== 'frame') return;
  const bitmap = msg.bitmap;
  const ar = bitmap.width / bitmap.height;
  const people = [];
  const mask = new Float32Array(GW * GH);
  const t0 = performance.now();
  let failed = false;
  if (!landmarker) { bitmap.close(); self.postMessage({ type: 'result', people, mask: null, ar, ms: 0 }); return; }
  try {
    landmarker.detectForVideo(bitmap, msg.ts, (result) => {
      for (const lm of (result.landmarks || [])) {
        let x0 = 1, y0 = 1, x1 = 0, y1 = 0, vis = 0, n = 0;
        for (const p of lm) {
          const v = p.visibility ?? 1;
          if (v < 0.4) continue;
          if (p.x < x0) x0 = p.x; if (p.x > x1) x1 = p.x;
          if (p.y < y0) y0 = p.y; if (p.y > y1) y1 = p.y;
          vis += v; n++;
        }
        if (n < 4) continue;
        // the 33 body points: across, down, depth, and how visible each one is
        const pts = new Float32Array(lm.length * 4);
        lm.forEach((p, i) => { pts[i * 4] = p.x; pts[i * 4 + 1] = p.y; pts[i * 4 + 2] = p.z || 0; pts[i * 4 + 3] = p.visibility ?? 1; });
        people.push({ x0, y0, x1, y1, conf: vis / n, lm: pts });
      }
      // shrink each body outline onto the small grid the visuals read from
      for (const m of (result.segmentationMasks || [])) {
        const data = m.getAsFloat32Array(), mw = m.width, mh = m.height;
        for (let gy = 0; gy < GH; gy++) {
          const row = Math.floor((gy + 0.5) / GH * mh) * mw;
          for (let gx = 0; gx < GW; gx++) {
            const v = data[row + Math.floor((gx + 0.5) / GW * mw)];
            const k = gy * GW + gx;
            if (v > mask[k]) mask[k] = v;
          }
        }
      }
    });
  } catch (err) {
    console.warn('pose failed', err); note('pose model: ' + (err && err.message || err));
    failed = true;
    // a model that has aborted cannot recover; tell the page so it can restart the worker
    if (/abort/i.test(String(err))) { bitmap.close(); self.postMessage({ type: 'crashed', message: String(err) }); return; }
  }
  bitmap.close();
  self.postMessage({ type: 'result', people, mask, ar, ms: performance.now() - t0, failed }, [mask.buffer]);
};
