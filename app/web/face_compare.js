// Сравнение лиц на устройстве через MediaPipe FaceLandmarker (бесплатно).
// Загружает модель из CDN, считает «отпечаток» лица по ключевым точкам
// и сравнивает два отпечатка. Никаких серверов и ключей.

let landmarkerPromise = null;

async function getLandmarker() {
  if (!landmarkerPromise) {
    landmarkerPromise = (async () => {
      const vision = await import(
        'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14/vision_bundle.mjs'
      );
      const fileset = await vision.FilesetResolver.forVisionTasks(
        'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14/wasm'
      );
      return vision.FaceLandmarker.createFromOptions(fileset, {
        baseOptions: {
          modelAssetPath:
            'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task',
          delegate: 'GPU',
        },
        runningMode: 'IMAGE',
        numFaces: 2,
      });
    })();
  }
  return landmarkerPromise;
}

async function imageToBitmap(dataUrl) {
  return await createImageBitmap(await (await fetch(dataUrl)).blob());
}

// Нормализованный «отпечаток» лица: набор расстояний между точками,
// приведённый к масштабу и позиции (устойчив к сдвигу и размеру).
function descriptorFromLandmarks(lm) {
  // Индексы ключевых точек: глаза, нос, рот, контур.
  const idx = [
    33, 133, 159, 145, 362, 263, 386, 374, // глаза
    1, 4, 5, 19, 94, 2, 168,               // нос
    61, 291, 13, 14, 0, 17,                // рот и центр
    234, 454, 127, 356, 152, 10,           // контур
  ];
  const pts = idx.map((i) => [lm[i].x, lm[i].y, lm[i].z || 0]);

  // Центрируем и нормализуем по масштабу.
  let cx = 0, cy = 0, cz = 0;
  for (const p of pts) { cx += p[0]; cy += p[1]; cz += p[2]; }
  cx /= pts.length; cy /= pts.length; cz /= pts.length;

  const centered = pts.map((p) => [p[0] - cx, p[1] - cy, p[2] - cz]);
  let norm = 0;
  for (const p of centered) norm += p[0] * p[0] + p[1] * p[1];
  norm = Math.sqrt(norm) || 1;
  for (const p of centered) { p[0] /= norm; p[1] /= norm; }

  // Попарные расстояния — устойчивый дескриптор.
  const desc = [];
  for (let i = 0; i < centered.length; i++) {
    for (let j = i + 1; j < centered.length; j++) {
      const dx = centered[i][0] - centered[j][0];
      const dy = centered[i][1] - centered[j][1];
      desc.push(Math.sqrt(dx * dx + dy * dy));
    }
  }
  return desc;
}

function distance(a, b) {
  let s = 0;
  const n = Math.min(a.length, b.length);
  for (let i = 0; i < n; i++) {
    const d = a[i] - b[i];
    s += d * d;
  }
  return Math.sqrt(s / n);
}

// window.faceCompare(etalonDataUrl, shotDataUrl) -> { ok, distance, match }
window.faceCompare = async function (etalonDataUrl, shotDataUrl) {
  try {
    const lm = await getLandmarker();
    const a = await imageToBitmap(etalonDataUrl);
    const b = await imageToBitmap(shotDataUrl);
    const ra = lm.detect(a);
    const rb = lm.detect(b);
    if (!ra.faceLandmarks || !ra.faceLandmarks.length ||
        !rb.faceLandmarks || !rb.faceLandmarks.length) {
      return { ok: false, error: 'no_face' };
    }
    const da = descriptorFromLandmarks(ra.faceLandmarks[0]);
    const db = descriptorFromLandmarks(rb.faceLandmarks[0]);
    const dist = distance(da, db);
    // Порог: меньше 0.09 — похожи. Значение подобрано эмпирически.
    const match = dist < 0.09;
    return { ok: true, distance: dist, match };
  } catch (e) {
    return { ok: false, error: String(e) };
  }
};

window.faceReady = async function () {
  try {
    await getLandmarker();
    return true;
  } catch (e) {
    return false;
  }
};
