// Сравнение лиц на устройстве через MediaPipe FaceLandmarker (бесплатно).
// Считает геометрический «отпечаток» лица по ключевым точкам (468 landmarks):
// отношения расстояний между устойчивыми опорными точками. Такой дескриптор
// не зависит от масштаба/сдвига/поворота, но хорошо различает разных людей.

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

// Опорные точки лица: углы глаз, зрачковые центры, крылья/кончик носа,
// углы и центр рта, подбородок, брови. Индексы MediaPipe Face Mesh.
const P = {
  eyeLOuter: 33, eyeLInner: 133,
  eyeROuter: 263, eyeRInner: 362,
  noseBridge: 168, noseTip: 1,
  noseBottom: 2, noseL: 98, noseR: 327,
  mouthL: 61, mouthR: 291, mouthTop: 13, mouthBottom: 14,
  chin: 152, browL: 105, browR: 334,
  cheekL: 234, cheekR: 454, forehead: 10,
};

function d(a, b) {
  const dx = a.x - b.x, dy = a.y - b.y;
  return Math.sqrt(dx * dx + dy * dy);
}

// Симметрия и пропорции: набор отношений расстояний, нормированных на
// межглазное / общую высоту лица. Устойчив к масштабу и повороту камеры,
// но чувствителен к форме лица (то, что отличает людей).
function descriptorFromLandmarks(lm) {
  const p = {};
  for (const [k, i] of Object.entries(P)) p[k] = lm[i];

  // Базовые величины для нормировки.
  const interEye = d(p.eyeLOuter, p.eyeROuter) || 1e-6;
  const faceH = d(p.forehead, p.chin) || 1e-6;
  const eyeToChin = d(p.noseBridge, p.chin) || 1e-6;
  const eyeToMouth = d(p.noseBridge, p.mouthTop) || 1e-6;

  // Наборы отношений: устойчивые к повороту (берём длины, не углы экрана).
  const ratios = [
    // глазной аппарат
    d(p.eyeLInner, p.eyeRInner) / interEye,
    d(p.eyeLOuter, p.eyeLInner) / interEye,
    d(p.eyeROuter, p.eyeRInner) / interEye,
    // нос
    d(p.noseBridge, p.noseTip) / faceH,
    d(p.noseTip, p.noseBottom) / faceH,
    d(p.noseL, p.noseR) / interEye,
    d(p.noseTip, p.noseL) / interEye,
    d(p.noseTip, p.noseR) / interEye,
    // рот
    d(p.mouthL, p.mouthR) / interEye,
    d(p.mouthTop, p.mouthBottom) / interEye,
    d(p.mouthTop, p.mouthBottom) / d(p.mouthL, p.mouthR),
    // вертикальные пропорции
    d(p.browL, p.browR) / interEye,
    d(p.eyeLInner, p.mouthTop) / eyeToChin,
    d(p.noseTip, p.mouthTop) / eyeToMouth,
    d(p.mouthBottom, p.chin) / eyeToChin,
    // ширина/высота лица
    d(p.cheekL, p.cheekR) / faceH,
    d(p.cheekL, p.cheekR) / interEye,
    d(p.mouthL, p.mouthR) / d(p.cheekL, p.cheekR),
  ];
  return ratios;
}

function distance(a, b) {
  let s = 0;
  const n = Math.min(a.length, b.length);
  for (let i = 0; i < n; i++) {
    const x = a[i] - b[i];
    s += x * x;
  }
  return Math.sqrt(s / n);
}

// window.faceCompare(etalonDataUrl, shotDataUrl[, threshold])
// Возвращает { ok, distance, match, percent, threshold }.
// percent — «процент совпадения лица» 0..100. Порог совпадения по умолчанию 20%.
window.faceCompare = async function (etalonDataUrl, shotDataUrl, threshold) {
  const THRESH = (typeof threshold === 'number') ? threshold : 0.06;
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
    // Процент совпадения: distance=0 -> 100%, distance>=THRESH -> 0%.
    const percent = Math.max(0, Math.min(100, (1 - dist / THRESH) * 100));
    const match = percent >= 20;
    return { ok: true, distance: dist, match, percent, threshold: THRESH };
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
