import { VoiceSession as e, voiceSupported as t } from "./voice.mjs";
//#region src/lib/liveVoice.ts
var n = {
	VOICE_NOT_CONFIGURED: "not-configured",
	VOICE_BUSY: "busy",
	VOICE_NETWORK: "network"
}, r = 120, i = .02, a = .05, o = class extends Error {
	code;
	constructor(e, t) {
		super(t), this.code = e;
	}
}, s = null;
function c(e, t, n) {
	let r = e.at(-1);
	return r?.role === t ? [...e.slice(0, -1), {
		role: t,
		text: r.text + n
	}] : [...e, {
		role: t,
		text: n
	}];
}
function l(e, t) {
	if (!e) return 0;
	e.getFloatTimeDomainData(t);
	let n = 0;
	for (let e of t) n += e * e;
	return Math.min(1, Math.sqrt(n / t.length) * 4);
}
var u = class {
	snap = {
		status: "idle",
		muted: !1,
		transcript: [],
		error: null,
		notice: null,
		endReason: null,
		usageSeconds: null,
		closeReason: null
	};
	listeners = /* @__PURE__ */ new Set();
	peer = null;
	channel = null;
	mic = null;
	audio = null;
	context = null;
	input = null;
	output = null;
	buffer = /* @__PURE__ */ new Float32Array(512);
	ticker = 0;
	starts = 0;
	closeTimer = 0;
	startedAt = 0;
	lastActivity = 0;
	speakingUntil = 0;
	pending = 0;
	heardUpTo = 0;
	queue = Promise.resolve();
	opening = "";
	inputLevel = 0;
	outputLevel = 0;
	options;
	delegate;
	base;
	maxMs;
	idleMs;
	constructor(e = {}) {
		this.options = e, this.base = e.base ?? "/coach-api/live", this.maxMs = (e.maxSeconds ?? 4500) * 1e3, this.idleMs = (e.idleSeconds ?? 300) * 1e3;
	}
	setDelegate(e) {
		this.delegate = e;
	}
	subscribe = (e) => (this.listeners.add(e), () => this.listeners.delete(e));
	getSnapshot = () => this.snap;
	level() {
		return this.snap.status === "speaking" ? this.outputLevel : this.snap.status === "listening" && !this.snap.muted ? this.inputLevel : 0;
	}
	set(e) {
		this.snap = {
			...this.snap,
			...e
		}, this.listeners.forEach((e) => e());
	}
	get live() {
		return [
			"listening",
			"speaking",
			"thinking"
		].includes(this.snap.status);
	}
	async start(e = "") {
		if (this.live || this.snap.status === "connecting" || this.snap.status === "closing") return;
		s && s !== this && s.end("replaced"), s = this, this.opening = e.trim(), this.heardUpTo = 0;
		let t = ++this.starts;
		this.set({
			status: "connecting",
			muted: !1,
			transcript: [],
			error: null,
			notice: null,
			endReason: null,
			usageSeconds: null,
			closeReason: null
		});
		try {
			let e = this.options.stream ?? await navigator.mediaDevices.getUserMedia({ audio: !0 }).catch(() => {
				throw new o("microphone", "Microphone access is needed for voice. Allow it in the browser and try again.");
			});
			if (t !== this.starts || this.getSnapshot().status !== "connecting") return e.getTracks().forEach((e) => e.stop());
			this.mic = e, e.getAudioTracks().forEach((e) => e.enabled = !this.snap.muted), this.context = new AudioContext(), this.input = this.analyse(this.mic);
			let r = this.peer = new RTCPeerConnection();
			this.audio = new Audio(), this.audio.autoplay = !0, r.addEventListener("track", ({ track: e }) => {
				let t = new MediaStream([e]);
				this.audio.srcObject = t, this.audio.play().catch(() => void 0), this.output = this.analyse(t);
			}), r.addEventListener("connectionstatechange", () => {
				r.connectionState === "failed" && this.peer === r && this.fail(new o("network", "The voice connection dropped. Try again."));
			});
			for (let e of this.mic.getAudioTracks()) r.addTrack(e, this.mic);
			let i = this.channel = r.createDataChannel("oai-events");
			i.addEventListener("message", ({ data: e }) => this.onEvent(JSON.parse(e))), i.addEventListener("close", () => {
				this.channel === i && this.snap.status !== "ended" && this.finish();
			}), await r.setLocalDescription(await r.createOffer()), await d(r);
			let a = await fetch(`${this.base}/session`, {
				method: "POST",
				headers: { "Content-Type": "application/json" },
				body: JSON.stringify({
					sdp: r.localDescription?.sdp,
					mode: this.options.mode ?? "chat"
				})
			}).catch(() => {
				throw new o("network", "Could not reach the voice service. Check the connection.");
			}), s = await a.json().catch(() => ({}));
			if (!a.ok) {
				let e = s?.error ?? {};
				throw a.status === 404 ? new o("not-configured", "Voice needs the WSP workspace server.") : new o(n[e.code] ?? "provider", e.message ?? "Voice could not start.");
			}
			if (this.peer !== r) return;
			await r.setRemoteDescription({
				type: "answer",
				sdp: s.transport.sdp
			});
		} catch (e) {
			this.fail(e instanceof o ? e : new o("provider", "Voice could not start. Try again."));
		}
	}
	setMuted(e) {
		this.mic?.getAudioTracks().forEach((t) => t.enabled = !e), this.set({ muted: e });
	}
	sendText(e) {
		let t = e.trim().slice(0, 1500);
		t && this.live && (this.set({ transcript: [...this.snap.transcript, {
			role: "user",
			text: t
		}] }), this.send("session.thinking.append", {
			delegation_id: null,
			content: `The candidate typed: ${t}`
		}), this.heardUpTo = this.snap.transcript.length, this.answer(null, t));
	}
	end(e = "user", t = !1) {
		if (this.snap.status !== "ended" && this.snap.status !== "error" && this.snap.status !== "idle") {
			if (this.set({ endReason: e }), !this.live || (this.set({ status: "closing" }), this.send("session.close"), t)) return this.finish();
			this.closeTimer = window.setTimeout(() => this.finish(), 15e3);
		}
	}
	analyse(e) {
		let t = this.context.createAnalyser();
		return t.fftSize = 512, this.context.createMediaStreamSource(e).connect(t), t;
	}
	send(e, t = {}) {
		this.channel?.readyState === "open" && this.channel.send(JSON.stringify({
			type: e,
			event_id: `wsp_${crypto.randomUUID()}`,
			...t
		}));
	}
	onEvent(e) {
		switch (e.type) {
			case "session.started":
				this.startedAt = this.lastActivity = Date.now(), this.ticker = window.setInterval(() => this.tick(), 100), this.set({ status: "listening" }), this.opening && this.send("session.commentary.append", {
					delegation_id: null,
					content: this.opening
				});
				break;
			case "session.input_transcript.delta":
			case "session.output_transcript.delta":
				this.lastActivity = Date.now(), this.set({ transcript: c(this.snap.transcript, e.type.includes("input") ? "user" : "assistant", String(e.delta ?? "")) });
				break;
			case "session.delegation.created":
				this.answer(String(e.delegation.id));
				break;
			case "session.usage.updated":
				this.set({ usageSeconds: e.usage?.seconds ?? this.snap.usageSeconds });
				break;
			case "session.closed":
				this.set({
					usageSeconds: e.usage?.seconds ?? null,
					closeReason: e.reason ?? null
				}), this.finish();
				break;
			case "error": console.warn("GPT-Live error", e.error?.code ?? e.error?.type);
		}
	}
	answer(e, t) {
		this.pending++, this.lastActivity = Date.now(), this.live && this.set({ status: "thinking" });
		let n = this.delegate ? t ?? this.heard() : "", r = async () => {
			let t = "I couldn't reach the coach just now. Please try again.";
			try {
				t = await (this.delegate ? this.relay(n) : this.ask()) || t;
			} catch {}
			this.pending--, this.lastActivity = Date.now(), this.send("session.commentary.append", {
				delegation_id: e,
				content: t
			});
		};
		return this.queue = this.queue.then(r), this.queue;
	}
	async ask() {
		let e = await (await fetch(`${this.base}/delegate`, {
			method: "POST",
			headers: { "Content-Type": "application/json" },
			body: JSON.stringify({ transcript: this.snap.transcript.slice(-40) })
		})).json();
		return typeof e.content == "string" ? e.content : "";
	}
	heard() {
		let e = this.snap.transcript, t = e.slice(this.heardUpTo).filter((e) => e.role === "user").map((e) => e.text.trim()).join(" ").trim();
		return this.heardUpTo = e.length, t;
	}
	async relay(e) {
		return e ? (await this.delegate(e)).slice(0, 1800) : "I didn't catch that. Could you say it again?";
	}
	tick() {
		let e = Date.now();
		this.inputLevel = l(this.input, this.buffer), this.outputLevel = l(this.output, this.buffer), this.outputLevel > i && (this.speakingUntil = e + 400);
		let t = e < this.speakingUntil;
		if ((t || this.pending || !this.snap.muted && this.inputLevel > a) && (this.lastActivity = e), e - this.startedAt > this.maxMs) return this.end("limit");
		if (!this.snap.notice && e - this.startedAt > this.maxMs - r * 1e3 && this.set({ notice: "About 2 minutes left in this voice session" }), e - this.lastActivity > this.idleMs) return this.end("idle");
		let n = t ? "speaking" : this.pending ? "thinking" : "listening";
		this.live && n !== this.snap.status && this.set({ status: n });
	}
	fail(e) {
		this.snap.status !== "ended" && (this.release(), this.set({
			status: "error",
			error: {
				code: e.code,
				message: e.message
			}
		}));
	}
	finish() {
		this.release(), this.set({ status: "ended" });
	}
	release() {
		clearInterval(this.ticker), clearTimeout(this.closeTimer), this.mic?.getTracks().forEach((e) => e.stop()), this.channel?.close(), this.peer?.close(), this.context?.close().catch(() => void 0), this.audio && (this.audio.srcObject = null), this.peer = this.channel = this.mic = this.audio = this.context = this.input = this.output = null, this.pending = 0, this.inputLevel = this.outputLevel = 0, s === this && (s = null);
	}
};
function d(e) {
	return new Promise((t, n) => {
		let r = setTimeout(() => n(new o("network", "Voice could not connect. Try again.")), 1e4), i = () => {
			e.iceGatheringState === "complete" && (clearTimeout(r), e.removeEventListener("icegatheringstatechange", i), t());
		};
		e.addEventListener("icegatheringstatechange", i), i();
	});
}
typeof window < "u" && (window.addEventListener("pagehide", () => s?.end("hidden", !0)), document.addEventListener("visibilitychange", () => {
	document.visibilityState === "hidden" && s?.end("hidden");
}));
//#endregion
//#region src/lib/orb.ts
var f = {
	speaking: [2.9, 3],
	listening: [1, 1],
	thinking: [2, 1]
};
function p(e, t) {
	let [n, r] = f[t];
	for (let t of e.getAnimations?.({ subtree: !0 }) ?? []) t.updatePlaybackRate(t.effect.target === e ? n : r);
}
//#endregion
//#region src/components/questions/Orb.css?inline
var m = ".orb{background:radial-gradient(circle at 50% 18%,#2a55e0 0%,#3b6cf2 38%,#7ea2f7 70%,#cfdcfd 100%);border-radius:9999px;width:100%;height:100%;position:relative;overflow:hidden;box-shadow:inset 0 -18px 40px #ffffff59}.orb-cloud{filter:blur(6px);background:radial-gradient(closest-side,#ffffffe6,#fff0);border-radius:9999px;position:absolute}.orb-cloud-a{width:75%;height:45%;animation:9s ease-in-out infinite orb-drift-a;top:50%;left:-10%}.orb-cloud-b{width:60%;height:55%;animation:11s ease-in-out infinite orb-drift-b;top:35%;right:-12%}.orb-cloud-c{width:55%;height:30%;animation:13s ease-in-out infinite reverse orb-drift-a;bottom:-8%;left:25%}@property --orb-t{syntax:\"<number>\";inherits:false;initial-value:0}@property --orb-base{syntax:\"<number>\";inherits:false;initial-value:.98}@property --orb-swell{syntax:\"<number>\";inherits:false;initial-value:.03}.orb{scale:calc(var(--orb-base) + var(--orb-t) * var(--orb-swell));transition:--orb-base .3s ease-out,--orb-swell .3s ease-out,opacity .3s ease-out;animation:3.2s ease-in-out infinite orb-breathe}.orb-speaking{--orb-base:1;--orb-swell:.05}.orb-thinking{opacity:.85}@keyframes orb-drift-a{0%,to{transform:translate(0)rotate(0)}50%{transform:translate(14%,-12%)rotate(12deg)}}@keyframes orb-drift-b{0%,to{transform:translate(0)rotate(0)}50%{transform:translate(-16%,10%)rotate(-10deg)}}@keyframes orb-breathe{50%{--orb-t:1}}@media (prefers-reduced-motion:reduce){.orb,.orb-cloud{animation:none!important}}", h = {
	connecting: "connecting",
	listening: "listening",
	speaking: "speaking",
	thinking: "thinking",
	ended: "idle",
	error: "idle"
}, g = class extends e {
	start(e, t) {
		if (e !== "live") return super.start(e, t);
		if (this.voice || this.controller.signal.aborted) return;
		this.mode = e;
		let n = this.voice = new u({ mode: "resume" }), { signal: r } = this.controller;
		n.setDelegate((e) => (this.onTranscript("user", e), this.onToolCall("edit_resume", {
			signal: r,
			userText: e
		}).then(({ reply: e }) => e || "", (e) => e.message).then((e) => e.replace(/[*_#`>|]+/g, "")))), n.subscribe(() => {
			let { status: e, error: t } = n.getSnapshot(), r = h[e];
			r && r !== this.phase && (r === "idle" && (clearInterval(this.meter), this.controller.abort()), this.state(r), t && this.onError(t.message));
		}), this.meter = setInterval(() => this.onLevel(this.phase === "listening" ? n.level() : 0, 0), 100), n.start();
	}
	mute() {
		return this.voice ? (this.voice.setMuted(this.muted = !this.muted), this.muted) : super.mute();
	}
	sendText(e) {
		return this.voice ? !e || ["idle", "connecting"].includes(this.phase) ? !1 : (this.voice.sendText(e), !0) : super.sendText(e);
	}
	end() {
		this.voice ? this.voice.end() : super.end();
	}
	cancel() {
		this.voice ? this.voice.end("user", !0) : super.cancel();
	}
};
function _(e) {
	document.head.append(Object.assign(document.createElement("style"), { textContent: m }));
	let t = document.createElement("div");
	t.innerHTML = "<span class=\"orb-cloud orb-cloud-a\"></span><span class=\"orb-cloud orb-cloud-b\"></span><span class=\"orb-cloud orb-cloud-c\"></span>", e.replaceChildren(t);
	let n;
	return {
		update(e) {
			let r = e === "speaking" ? "speaking" : ["listening", "disabled"].includes(e) ? "listening" : "thinking";
			r !== n && (t.className = `orb orb-${n = r}`, p(t, r));
		},
		destroy() {
			t.remove();
		}
	};
}
//#endregion
export { g as VoiceSession, _ as mountVoiceOrb, t as voiceSupported };
