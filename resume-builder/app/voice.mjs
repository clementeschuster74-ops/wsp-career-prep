// Shared real microphone capture for editable dictation and Gemini Live.
export const voiceSupported = () => Boolean(navigator.mediaDevices?.getUserMedia && window.AudioContext && window.AudioWorkletNode);

export function audioError(error) {
  if (["NotAllowedError", "SecurityError"].includes(error.name)) return "Allow microphone access in your browser’s site settings, then try again.";
  if (error.name === "NotFoundError") return "Connect a microphone, then retry.";
  if (error.name === "NotReadableError") return "Your microphone is in use. Close the other audio app, then retry.";
  return error.message || "The microphone disconnected. Reconnect it, then retry.";
}

function base64(bytes) {
  let text = "";
  for (let i = 0; i < bytes.length; i += 8192) text += String.fromCharCode(...bytes.subarray(i, i + 8192));
  return btoa(text);
}

function wav(chunks) {
  const length = chunks.reduce((size, chunk) => size + chunk.length, 0);
  const bytes = new Uint8Array(44 + length), view = new DataView(bytes.buffer);
  const write = (offset, text) => [...text].forEach((char, i) => view.setUint8(offset + i, char.charCodeAt(0)));
  write(0, "RIFF"); view.setUint32(4, 36 + length, true); write(8, "WAVEfmt ");
  view.setUint32(16, 16, true); view.setUint16(20, 1, true); view.setUint16(22, 1, true);
  view.setUint32(24, 16000, true); view.setUint32(28, 32000, true);
  view.setUint16(32, 2, true); view.setUint16(34, 16, true); write(36, "data"); view.setUint32(40, length, true);
  let offset = 44;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
  return base64(bytes);
}

export class VoiceSession {
  constructor({ api, onState, onLevel = () => {}, onText, onTranscript = () => {}, onToolCall, onError }) {
    Object.assign(this, { api, onState, onLevel, onText, onTranscript, onToolCall, onError });
    this.phase = "idle";
    this.sources = new Set();
    this.chunks = [];
    this.controller = new AbortController();
    this.inputText = "";
    this.outputText = "";
    this.muted = false;
    this.toolCalls = new Map();
    this.userTurn = 0;
  }

  state(phase) { this.phase = phase; this.onState(phase); }

  async start(mode = "dictation", context) {
    if (this.phase !== "idle" || this.controller.signal.aborted) return;
    this.mode = mode;
    this.state("starting");
    this.startupTimer = setTimeout(() => this.fail(new Error("Voice couldn’t start. Check microphone access and your connection, then try again.")), 60000);
    try {
      // Create on the initiating gesture, before permission/network awaits.
      this.audio = new AudioContext();
      await this.audio.resume();
      if (this.controller.signal.aborted) return;
      const stream = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
      if (this.controller.signal.aborted) { stream.getTracks().forEach(track => track.stop()); return; }
      this.stream = stream;
      stream.getAudioTracks().forEach(track => { track.enabled = !this.muted; });
      stream.getAudioTracks().forEach(track => track.addEventListener("ended", () => this.fail(new Error("The microphone disconnected. Reconnect it, then retry.")), { once: true }));
      await this.audio.audioWorklet.addModule(new URL("./voice-capture.worklet.js", import.meta.url));
      if (this.controller.signal.aborted) return;
      this.source = this.audio.createMediaStreamSource(stream);
      this.processor = new AudioWorkletNode(this.audio, "gemini-live-pcm16-capture");
      this.silent = this.audio.createGain(); this.silent.gain.value = 0;
      if (mode === "live") {
        this.inputMeter = this.createVoiceMeter();
        this.source.connect(this.inputMeter); this.inputMeter.connect(this.processor);
      } else this.source.connect(this.processor);
      this.processor.connect(this.silent); this.silent.connect(this.audio.destination);
      this.processor.port.onmessage = event => this.capture(event.data);
      if (mode === "live") {
        this.state("connecting");
        const credentials = await this.api("/api/voice/live", context, { signal: this.controller.signal });
        if (this.controller.signal.aborted) return;
        this.connect(credentials);
      } else { clearTimeout(this.startupTimer); this.state("listening"); }
      this.started = performance.now();
      this.timer = setTimeout(() => mode === "live" ? this.end() : this.finish(), mode === "live" ? 9 * 60 * 1000 : 120000);
    } catch (error) { this.fail(error); }
  }

  capture(buffer) {
    if (this.controller.signal.aborted || !(buffer instanceof ArrayBuffer) || !["listening", "speaking"].includes(this.phase)) return;
    const bytes = new Uint8Array(buffer);
    if (!bytes.length || bytes.length > 32000 || bytes.length % 2) return;
    const view = new DataView(buffer);
    let square = 0;
    for (let i = 0; i < bytes.length; i += 2) square += (view.getInt16(i, true) / 32768) ** 2;
    const level = Math.min(1, Math.sqrt(square / (bytes.length / 2)) * 4);
    // Playback owns the live meter while Coach speaks; microphone input must not overwrite it.
    if (this.phase !== "speaking" && performance.now() - (this.lastMeter || 0) > 70) {
      this.lastMeter = performance.now();
      const inputLevel = this.muted ? 0 : level;
      this.onLevel(inputLevel, Math.floor((performance.now() - this.started) / 1000), this.inputMeter ? this.voiceBands(this.inputMeter, inputLevel) : undefined);
    }
    if (this.mode === "live") {
      if (!this.muted) this.send({ realtimeInput: { audio: { mimeType: "audio/pcm;rate=16000", data: base64(bytes) } } });
    } else {
      this.chunks.push(bytes); this.sampleBytes = (this.sampleBytes || 0) + bytes.length;
      if (this.sampleBytes >= 16000 * 2 * 120) this.finish();
    }
  }

  releaseMicrophone() {
    clearTimeout(this.timer);
    if (this.processor) this.processor.port.onmessage = null;
    this.source?.disconnect(); this.inputMeter?.disconnect(); this.processor?.disconnect(); this.silent?.disconnect();
    this.stream?.getTracks().forEach(track => track.stop());
    this.stream = null;
    this.onLevel(0, 0);
  }

  async finish() {
    if (this.mode === "live") { this.end(); return; }
    if (this.phase !== "listening") { if (this.phase !== "transcribing") this.cancel(); return; }
    this.releaseMicrophone();
    this.audio?.close().catch(() => {});
    this.state("transcribing");
    try {
      if ((this.sampleBytes || 0) < 3200) throw new Error("The recording was too short. Record a few words, then stop.");
      const { text } = await this.api("/api/voice/transcribe", { audio: wav(this.chunks) }, { signal: this.controller.signal });
      this.chunks = [];
      if (this.controller.signal.aborted) return;
      if (typeof text !== "string" || !text.trim()) throw new Error("No speech was heard. Check your microphone, then retry.");
      this.onText(text.trim());
      this.end();
    } catch (error) { this.fail(error); }
  }

  connect({ token, setup }) {
    if (typeof token !== "string" || !token.startsWith("auth_tokens/") || token.length > 8192 || !setup || typeof setup !== "object") throw new Error("Voice couldn’t connect. Please try again.");
    this.socket = new WebSocket("wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained?access_token=" + encodeURIComponent(token));
    this.socket.binaryType = "arraybuffer";
    this.connectionTimer = setTimeout(() => this.fail(new Error("Voice took too long to connect. Please retry.")), 15000);
    this.socket.onopen = () => this.send({ setup });
    this.socket.onmessage = event => {
      if (this.controller.signal.aborted) return;
      try {
        const raw = typeof event.data === "string" ? event.data : new TextDecoder().decode(event.data);
        if (raw.length > 2 * 1024 * 1024) throw new Error("Voice returned too much data. Start a new call.");
        const message = JSON.parse(raw);
        if (message.error) throw new Error("Gemini ended the connection. Check Voice setup, then retry.");
        if (message.setupComplete) {
          clearTimeout(this.connectionTimer); clearTimeout(this.startupTimer); this.state("listening");
          if (this.muted) this.send({ realtimeInput: { audioStreamEnd: true } });
        }
        for (const id of message.toolCallCancellation?.ids || []) this.toolCalls.get(id)?.controller.abort();
        const content = message.serverContent;
        if (content?.interrupted) {
          this.interruptedTurn = true;
          for (const call of this.toolCalls.values()) if (!call.complete) call.controller.abort();
          this.interrupt(); this.flushTranscripts(false);
        }
        if (typeof content?.inputTranscription?.text === "string") {
          this.inputText += content.inputTranscription.text;
          for (const task of this.toolCalls.values()) task.onInput?.();
        }
        if (typeof content?.outputTranscription?.text === "string") this.outputText += content.outputTranscription.text;
        if (this.inputText.length > 10000 || this.outputText.length > 10000) throw new Error("Voice turn is too long. Start a new call.");
        for (const part of content?.modelTurn?.parts || []) {
          if (part.inlineData?.mimeType?.startsWith("audio/pcm")) this.play(part.inlineData.data);
        }
        if (message.toolCall) this.handleTools(message.toolCall.functionCalls);
        if (content?.turnComplete) {
          this.flushTranscripts(!this.interruptedTurn);
          // A later tool call must not reuse a request from a completed turn.
          if (!this.interruptedTurn) this.lastUserText = "";
          this.interruptedTurn = false;
        }
      } catch (error) { this.fail(error); }
    };
    this.socket.onerror = () => this.fail(new Error("Voice connection failed. Check your connection and Voice setup, then retry."));
    this.socket.onclose = event => {
      if (this.controller.signal.aborted) return;
      // Provider reasons can contain sensitive details; expose only fixed recovery copy.
      const reason = typeof event.reason === "string" ? event.reason.slice(0, 512) : "";
      const message = /prepayment credits are depleted|insufficient (?:credits|balance)/i.test(reason)
        ? "Voice’s service credits are depleted. Add credits in Google AI Studio, then try again."
        : /billing|payment required/i.test(reason)
          ? "Voice billing needs attention. Check Gemini billing in Google AI Studio, then try again."
          : /quota|resource.exhausted|rate.limit|too many requests/i.test(reason)
            ? "Voice has reached its usage limit. Try again later."
            : "Voice disconnected. Your conversation is saved; start Live again to continue.";
      this.fail(new Error(message));
    };
  }

  send(message) {
    if (this.socket?.readyState !== WebSocket.OPEN) return false;
    if (this.socket.bufferedAmount > 1024 * 1024) { this.fail(new Error("Connection is too slow for Live. Try again on a stronger connection.")); return; }
    this.socket.send(JSON.stringify(message));
    return true;
  }

  sendText(text) {
    if (!text.trim() || text.length > 8000 || !["listening", "speaking"].includes(this.phase)) return false;
    this.flushTranscripts();
    if (!this.send({ realtimeInput: { text } })) return false;
    this.lastUserText = text;
    this.userTurn++;
    this.onTranscript("user", text);
    return true;
  }

  handleTools(calls) {
    if (!Array.isArray(calls) || calls.length > 4) throw new Error("Voice returned an invalid tool request. Please retry.");
    for (const call of calls) {
      if (!call || typeof call.id !== "string" || !call.id || call.id.length > 128) throw new Error("Voice returned an invalid tool request. Please retry.");
      // A replayed provider frame must never apply the same edit twice.
      if (this.toolCalls.has(call.id)) continue;
      if (this.toolCalls.size >= 100) throw new Error("Start a new call to continue editing.");
      const task = { controller: new AbortController(), complete: false };
      this.toolCalls.set(call.id, task);
      const valid = ["get_resume", "edit_resume"].includes(call.name) && (!call.args || (typeof call.args === "object" && !Array.isArray(call.args) && !Object.keys(call.args).length));
      Promise.resolve().then(async () => {
        if (task.controller.signal.aborted) return;
        if (!valid || !this.onToolCall) throw new Error("That voice action is unavailable.");
        if (call.name === "edit_resume") {
          await this.waitForTranscript(task);
          if (task.controller.signal.aborted) return;
          this.flushTranscripts();
          if (!this.lastUserText || this.editedTurn === this.userTurn) throw new Error("Please repeat the request you want me to carry out.");
          this.editedTurn = this.userTurn;
        }
        // Only the actual spoken/typed user turn supplies edit instructions, never tool arguments.
        return this.onToolCall(call.name, { signal: task.controller.signal, userText: this.lastUserText });
      }).catch(error => ({ status: "error", message: error.message })).then(response => {
        task.complete = true;
        if (!this.controller.signal.aborted && !task.controller.signal.aborted) {
          this.send({ toolResponse: { functionResponses: [{ id: call.id, name: call.name, response }] } });
        }
      });
    }
  }

  waitForTranscript(task) {
    // Gemini sends input transcription independently of tool calls, with no final
    // marker. Let late chunks settle, but fail closed if no request arrives.
    return new Promise((resolve, reject) => {
      let quietTimer;
      const done = error => {
        clearTimeout(quietTimer); clearTimeout(deadline);
        task.controller.signal.removeEventListener("abort", cancel);
        delete task.onInput;
        if (error) reject(error); else resolve();
      };
      const cancel = () => done();
      const deadline = setTimeout(() => done(new Error("I couldn’t finish hearing that request. Please repeat it.")), 2500);
      task.onInput = () => {
        clearTimeout(quietTimer);
        if (this.inputText.trim() || this.lastUserText) quietTimer = setTimeout(done, 350);
      };
      task.controller.signal.addEventListener("abort", cancel, { once: true });
      task.onInput();
    });
  }

  play(encoded) {
    if (typeof encoded !== "string" || encoded.length > 512000) return;
    const bytes = Uint8Array.from(atob(encoded), char => char.charCodeAt(0));
    if (!bytes.length || bytes.length % 2) return;
    const buffer = this.audio.createBuffer(1, bytes.length / 2, 24000), view = new DataView(bytes.buffer);
    const channel = buffer.getChannelData(0);
    for (let i = 0; i < channel.length; i++) channel[i] = view.getInt16(i * 2, true) / 32768;
    if ((this.playAt || 0) - this.audio.currentTime > 30) throw new Error("Voice playback fell behind. Start a new call to continue.");
    if (!this.outputMeter) {
      this.outputMeter = this.createVoiceMeter();
      this.outputSamples = new Float32Array(this.outputMeter.fftSize);
      this.outputMeter.connect(this.audio.destination);
    }
    const source = this.audio.createBufferSource(); source.buffer = buffer; source.connect(this.outputMeter);
    const at = Math.max(this.audio.currentTime, this.playAt || 0); this.playAt = at + buffer.duration;
    this.sources.add(source);
    if (this.phase !== "speaking") this.state("speaking");
    source.onended = () => {
      source.disconnect(); this.sources.delete(source);
      if (!this.sources.size && !this.controller.signal.aborted) {
        this.stopPlaybackMeter(); this.state("listening");
      }
    };
    source.start(at);
    if (!this.meterFrame) this.measurePlayback();
  }

  createVoiceMeter() {
    const meter = this.audio.createAnalyser();
    meter.fftSize = 2048;
    meter.smoothingTimeConstant = .15;
    meter.minDecibels = -80;
    meter.maxDecibels = -10;
    return meter;
  }

  voiceBands(meter, level) {
    const bars = Array(7).fill(0);
    if (level < .005) return bars;
    this.frequencyData ??= new Uint8Array(meter.frequencyBinCount);
    meter.getByteFrequencyData(this.frequencyData);
    // Each line follows a distinct speech frequency range. Short slices of overall
    // loudness carry nearly identical energy and make every line pulse together.
    const edges = [70, 170, 320, 580, 1000, 1800, 3000, 6000];
    const binWidth = this.audio.sampleRate / meter.fftSize;
    for (let bar = 0; bar < bars.length; bar++) {
      const from = Math.max(1, Math.ceil(edges[bar] / binWidth));
      const to = Math.min(this.frequencyData.length, Math.ceil(edges[bar + 1] / binWidth));
      let peak = 0;
      for (let bin = from; bin < to; bin++) peak = Math.max(peak, this.frequencyData[bin]);
      // Expand speech dynamics instead of letting compressed decibel values make
      // adjacent lines look almost identical. Silence still resets every line.
      bars[bar] = Math.max(0, Math.min(1, (peak / 255 - .25) / .55));
    }
    return bars;
  }

  measurePlayback(now = performance.now()) {
    if (this.controller.signal.aborted || !this.sources.size) return;
    if (now - (this.lastPlaybackMeter || 0) >= 32) {
      this.lastPlaybackMeter = now;
      // Read the playing signal, not arriving network chunks or a synthetic animation.
      this.outputMeter.getFloatTimeDomainData(this.outputSamples);
      let total = 0;
      for (const sample of this.outputSamples) total += sample ** 2;
      const level = Math.min(1, Math.max(0, Math.sqrt(total / this.outputSamples.length) - .005) * 4);
      this.onLevel(level, Math.floor((performance.now() - this.started) / 1000), this.voiceBands(this.outputMeter, level));
    }
    this.meterFrame = requestAnimationFrame(time => this.measurePlayback(time));
  }

  stopPlaybackMeter() {
    cancelAnimationFrame(this.meterFrame);
    this.meterFrame = null;
    this.onLevel(0, 0);
  }

  interrupt() {
    for (const source of this.sources) { source.onended = null; source.stop(); source.disconnect(); }
    this.sources.clear(); this.playAt = 0;
    this.stopPlaybackMeter();
    if (!this.controller.signal.aborted) this.state("listening");
  }

  mute() {
    this.muted = !this.muted;
    this.stream?.getAudioTracks().forEach(track => { track.enabled = !this.muted; });
    if (this.muted && ["listening", "speaking"].includes(this.phase)) this.send({ realtimeInput: { audioStreamEnd: true } });
    if (this.phase !== "speaking") this.onLevel(0, 0);
    return this.muted;
  }

  flushTranscripts(includeInput = true) {
    // Interrupted assistant turns can finish while the next user is still speaking.
    const input = includeInput ? this.inputText.trim() : "", output = this.outputText.trim();
    if (includeInput) this.inputText = "";
    this.outputText = "";
    if (input) { this.lastUserText = input; this.userTurn++; this.onTranscript("user", input); }
    if (output) this.onTranscript("assistant", output);
  }

  end() { if (this.mode === "live") this.flushTranscripts(); this.cancel(); }

  cancel() {
    this.controller.abort(); clearTimeout(this.connectionTimer); clearTimeout(this.startupTimer);
    for (const call of this.toolCalls.values()) if (!call.complete) call.controller.abort();
    this.releaseMicrophone(); this.interrupt();
    this.outputMeter?.disconnect();
    if (this.socket) { this.socket.onclose = null; this.socket.onerror = null; this.socket.onmessage = null; this.socket.close(); }
    this.audio?.close().catch(() => {});
    this.chunks = []; this.state("idle");
  }

  fail(error) {
    if (this.controller.signal.aborted) return;
    this.end(); this.onError(audioError(error));
  }
}
