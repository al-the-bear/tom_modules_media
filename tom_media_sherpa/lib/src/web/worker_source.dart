/// The Web Worker the engine runs in, as JavaScript. Started from a Blob
/// URL, so it needs no file of its own on the server.
library;

/// The worker. Its first message brings the Emscripten glue, the JS
/// wrappers and the WebAssembly bytes of `sherpa_onnx_web`; every later
/// message is a request of `protocol.dart`.
///
/// Three repairs of `sherpa_onnx` 2.0.3's web half live here, until upstream
/// makes them:
///
/// 1. The wrappers declare `class OfflineRecognizer`, `class Vad`, …; a
///    class declared in an indirect `eval` stays in that evaluation's
///    scope. Each top-level `class X` is evaluated as
///    `globalThis.X = class X`.
/// 2. Samples are always passed as their own `Float32Array`, never as a
///    view's whole buffer.
/// 3. Speaker separation, which its Dart layer refuses on the web though the
///    WebAssembly build holds it, runs over the JS wrapper's
///    `OfflineSpeakerDiarization` class.
///
/// A model file is read from the origin-private file system (`opfs:` paths
/// of `tom_media_model_store`) or fetched (any other path, as a URL), written
/// into the engine's in-memory file system, and removed from it once the
/// model is loaded, so it is held in memory once.
const String sherpaWorkerSource = r'''
'use strict';
const evaluate = eval;
let Module = null;
const recognizers = new Map();
const diarizers = new Map();
const detectors = new Map();
const WINDOW = 512;
let fileCount = 0;
// The engine's last lines on stderr: sherpa-onnx says there why a model
// does not load, then exits; they go with the error.
const said = [];
function note(text) {
  said.push(String(text));
  if (said.length > 12) said.shift();
}

function publishClasses(source) {
  return source.replace(/^class (\w+) /gm, 'globalThis.$1 = class $1 ');
}

async function init(message) {
  evaluate(message.glue);
  evaluate('if (typeof module === "undefined") { var module = {}; }');
  for (const wrapper of message.wrappers) {
    evaluate(publishClasses(wrapper));
  }
  let result = globalThis.SherpaOnnx({
    wasmBinary: new Uint8Array(message.wasm),
    print: note,
    printErr: note,
  });
  while (result && typeof result.then === 'function') {
    result = await result;
  }
  Module = result;
}

async function bytesOf(path) {
  if (path.startsWith('opfs:')) {
    const parts = path.substring(5).split('/').filter((p) => p.length > 0);
    let folder = await navigator.storage.getDirectory();
    for (const part of parts.slice(0, -1)) {
      folder = await folder.getDirectoryHandle(part);
    }
    const handle = await folder.getFileHandle(parts[parts.length - 1]);
    const file = await handle.getFile();
    return new Uint8Array(await file.arrayBuffer());
  }
  const response = await fetch(path);
  if (!response.ok) {
    throw new Error(path + ': HTTP ' + response.status);
  }
  return new Uint8Array(await response.arrayBuffer());
}

// Writes each model file into the engine's file system; answers the paths
// there and the function that removes them again.
async function place(paths) {
  const folder = '/m' + (fileCount++);
  Module.FS.mkdir(folder);
  const placed = {};
  for (const [key, path] of Object.entries(paths)) {
    if (!path) {
      placed[key] = '';
      continue;
    }
    const name = folder + '/' + key + '-' + path.split('/').pop();
    Module.FS.writeFile(name, await bytesOf(path));
    placed[key] = name;
  }
  const remove = () => {
    for (const name of Object.values(placed)) {
      if (name) {
        try { Module.FS.unlink(name); } catch (e) {}
      }
    }
    try { Module.FS.rmdir(folder); } catch (e) {}
  };
  return [placed, remove];
}

function recognizerConfig(model, files, threads) {
  const whisper = model.kind === 'whisper';
  return {
    featConfig: {sampleRate: 16000, featureDim: 80},
    modelConfig: whisper
        ? {
            whisper: {
              encoder: files.encoder,
              decoder: files.decoder,
              language: model.language,
              task: 'transcribe',
              tailPaddings: -1,
              enableTokenTimestamps: 1,
            },
            tokens: files.tokens,
            numThreads: threads,
            debug: 0,
          }
        : {
            transducer: {
              encoder: files.encoder,
              decoder: files.decoder,
              joiner: files.joiner,
            },
            tokens: files.tokens,
            modelType: 'nemo_transducer',
            numThreads: threads,
            debug: 0,
          },
    decodingMethod: 'greedy_search',
  };
}

const handlers = {
  async openRecognizer(args) {
    const model = args.model;
    const [files, remove] = await place({
      encoder: model.encoder,
      decoder: model.decoder,
      joiner: model.joiner,
      tokens: model.tokens,
    });
    try {
      const recognizer = new OfflineRecognizer(
          recognizerConfig(model, files, args.threads), Module);
      if (!recognizer.handle) {
        throw new Error('the files do not make a model');
      }
      recognizers.set(args.handle, {recognizer, model, files});
    } finally {
      remove();
    }
    return null;
  },

  async setLanguage(args) {
    const entry = recognizers.get(args.handle);
    if (!entry) throw new Error('no recognizer ' + args.handle);
    // A language is a setting of the decoder: the model's files were read
    // when it was loaded and are gone from the file system; their names
    // keep the configuration whole.
    const config = recognizerConfig(args.model, entry.files, args.threads);
    entry.recognizer.setConfig(config);
    entry.model = args.model;
    return null;
  },

  async recognize(args) {
    const entry = recognizers.get(args.handle);
    if (!entry) throw new Error('no recognizer ' + args.handle);
    const stream = entry.recognizer.createStream();
    try {
      stream.acceptWaveform(16000, new Float32Array(args.samples));
      entry.recognizer.decode(stream);
      const r = entry.recognizer.getResult(stream);
      return {
        text: r.text || '',
        tokens: r.tokens || [],
        times: r.timestamps || [],
        language: (r.lang || '').replace(/[<|>]/g, ''),
      };
    } finally {
      stream.free();
    }
  },

  async openDetector(args) {
    const [files, remove] = await place({vad: args.model});
    try {
      const vad = new Vad({
        sileroVad: {
          model: files.vad,
          threshold: args.threshold,
          minSilenceDuration: args.minSilence,
          minSpeechDuration: args.minSpeech,
          maxSpeechDuration: args.maxSpeech,
          windowSize: WINDOW,
        },
        sampleRate: 16000,
        numThreads: 1,
        debug: 0,
        bufferSizeInSeconds: args.maxSpeech + 30,
      }, Module);
      if (!vad.handle) throw new Error('the file is not a Silero VAD model');
      detectors.set(args.handle, {vad, rest: new Float32Array(0)});
    } finally {
      remove();
    }
    return null;
  },

  async accept(args) {
    const d = detectors.get(args.handle);
    if (!d) throw new Error('no detector ' + args.handle);
    const samples = new Float32Array(args.samples);
    const all = new Float32Array(d.rest.length + samples.length);
    all.set(d.rest, 0);
    all.set(samples, d.rest.length);
    const found = [];
    let at = 0;
    for (; at + WINDOW <= all.length; at += WINDOW) {
      d.vad.acceptWaveform(all.slice(at, at + WINDOW));
      drain(d.vad, found);
    }
    d.rest = all.slice(at);
    return found;
  },

  async flush(args) {
    const d = detectors.get(args.handle);
    if (!d) throw new Error('no detector ' + args.handle);
    const found = [];
    if (d.rest.length > 0) {
      const last = new Float32Array(WINDOW);
      last.set(d.rest, 0);
      d.vad.acceptWaveform(last);
      d.rest = new Float32Array(0);
      drain(d.vad, found);
    }
    d.vad.flush();
    drain(d.vad, found);
    return found;
  },

  async openDiarizer(args) {
    const [files, remove] = await place({
      segmentation: args.segmentation,
      embedding: args.embedding,
    });
    try {
      const d = new OfflineSpeakerDiarization({
        segmentation: {
          pyannote: {model: files.segmentation},
          numThreads: args.threads,
          debug: 0,
        },
        embedding: {model: files.embedding, numThreads: args.threads, debug: 0},
        clustering: {numClusters: args.speakers, threshold: args.threshold},
        minDurationOn: args.minSpeech,
        minDurationOff: args.minSilence,
      }, Module);
      if (!d.handle) throw new Error('the files do not make a speaker model');
      diarizers.set(args.handle, d);
    } finally {
      remove();
    }
    return null;
  },

  async diarize(args) {
    const d = diarizers.get(args.handle);
    if (!d) throw new Error('no diarizer ' + args.handle);
    const turns = d.process(new Float32Array(args.samples));
    const flat = [];
    for (const t of turns) flat.push(t.start, t.end, t.speaker);
    return flat;
  },

  async close(args) {
    const r = recognizers.get(args.handle);
    if (r) {
      r.recognizer.free();
      recognizers.delete(args.handle);
    }
    const d = detectors.get(args.handle);
    if (d) {
      d.vad.free();
      detectors.delete(args.handle);
    }
    const s = diarizers.get(args.handle);
    if (s) {
      s.free();
      diarizers.delete(args.handle);
    }
    return null;
  },
};

function drain(vad, found) {
  while (!vad.isEmpty()) {
    const s = vad.front();
    found.push(s.start, s.samples.length);
    vad.pop();
  }
}

// One request at a time, in order: the engine is not re-entrant.
let queue = Promise.resolve();

self.onmessage = (event) => {
  const message = event.data;
  queue = queue.then(async () => {
    if (message.op === 'init') {
      try {
        await init(message);
        self.postMessage({id: message.id, ok: true, result: null});
      } catch (e) {
        self.postMessage({id: message.id, ok: false, error: String(e && e.message || e)});
      }
      return;
    }
    said.length = 0;
    try {
      const handler = handlers[message.op];
      if (!handler) throw new Error('unknown request ' + message.op);
      const result = await handler(message.args);
      self.postMessage({id: message.id, ok: true, result: result});
    } catch (e) {
      const error = String(e && e.message || e);
      self.postMessage({
        id: message.id,
        ok: false,
        error: said.length === 0 ? error : error + ' — ' + said.join(' | '),
      });
    }
  });
};
''';
