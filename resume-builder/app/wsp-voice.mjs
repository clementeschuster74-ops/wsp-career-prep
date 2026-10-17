import { VoiceSession as e, voiceSupported as t } from "./voice.mjs";
//#region src/lib/ownerFetch.ts
var n = /^\/(?:api\/(?:drill|session|interview|plan(?:\/next)?|voice(?:\/transcribe)?|coach|coach-run\/(?:start|step)|docs\/coach|chat-title|quality-review|tailor|proposals|intake-proposals|ai\/connection|import|job-watch)|coach-api\/(?:coach(?:\/(?:title|note-cleanup|passage-summary))?|study-playlists\/generate|live\/(?:session|delegate)))$/;
function r(e, t) {
	let r = new URL(e instanceof Request ? e.url : String(e), location.href), i = t?.method ?? (e instanceof Request ? e.method : "GET");
	if (r.origin === location.origin && i.toUpperCase() === "POST" && n.test(r.pathname)) try {
		let n = localStorage.getItem("wsp-owner-key");
		if (n) {
			let r = new Headers(t?.headers ?? (e instanceof Request ? e.headers : void 0));
			r.set("X-WSP-Owner", n), t = {
				...t,
				headers: r,
				redirect: "error"
			};
		}
	} catch {}
	return fetch(e, t);
}
//#endregion
//#region src/lib/liveVoice.ts
var i = {
	VOICE_NOT_CONFIGURED: "not-configured",
	VOICE_ACCESS: "not-configured",
	VOICE_QUOTA: "not-configured",
	VOICE_BUSY: "busy",
	VOICE_NETWORK: "network"
}, a = {
	"not-configured": "Voice isn't available right now. You can keep typing.",
	busy: "Voice is busy right now. Try again in a few minutes.",
	network: "Couldn't reach voice. Check your connection and try again.",
	provider: "Voice couldn't start. Try again, or keep typing."
}, o = 120, s = .02, c = s / 2, l = 1200, u = 3e3, d = .05, f = 3e4, p = 5e3, m = 15e3, h = "Your browser is holding back the coach’s sound. Tap anywhere to turn it on.", g = "Voice ended because you left the page.";
function _({ status: e, endReason: t }) {
	return e === "ended" ? t === "hidden" ? g : t === "idle" ? "Voice ended after 5 minutes of quiet. Start it again any time." : t === "limit" ? "Voice ended at its 75-minute limit. Start it again to keep going." : t === null ? "The voice session ended. Start it again to keep talking." : null : null;
}
var v = class extends Error {
	code;
	constructor(e, t) {
		super(t), this.code = e;
	}
}, y = null;
function b(e, t, n) {
	let r = e.at(-1);
	return r?.role === t ? [...e.slice(0, -1), {
		role: t,
		text: r.text + n
	}] : [...e, {
		role: t,
		text: n
	}];
}
function x(e, t) {
	if (!e) return 0;
	e.getFloatTimeDomainData(t);
	let n = 0;
	for (let e of t) n += e * e;
	return Math.min(1, Math.sqrt(n / t.length) * 4);
}
var S = class {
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
	requests = /* @__PURE__ */ new Set();
	closeTimer = 0;
	startedAt = 0;
	lastActivity = 0;
	speakingUntil = 0;
	awaitingUntil = 0;
	pending = 0;
	droppedTimer = 0;
	startTimer = 0;
	heardTurn = 0;
	heardChars = 0;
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
		y && y !== this && y.end("replaced"), y = this, this.opening = e.trim(), this.heardTurn = this.heardChars = 0;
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
			let e = this.options.stream ?? await navigator.mediaDevices.getUserMedia({ audio: {
				echoCancellation: !0,
				noiseSuppression: !0,
				autoGainControl: !0
			} }).catch(() => {
				throw new v("microphone", "Microphone access is needed for voice. Allow it in the browser and try again.");
			});
			if (t !== this.starts || this.getSnapshot().status !== "connecting") return e.getTracks().forEach((e) => e.stop());
			this.mic = e, e.getAudioTracks().forEach((e) => e.enabled = !this.snap.muted), this.context = new AudioContext(), this.context.resume().catch(() => void 0), this.input = this.analyse(this.mic);
			let n = this.peer = new RTCPeerConnection();
			this.audio = new Audio(), this.audio.autoplay = !0, n.addEventListener("track", ({ track: e }) => {
				if (this.peer !== n || !this.audio) return;
				let t = new MediaStream([e]);
				this.audio.srcObject = t, this.playAudio(), this.output = this.analyse(t);
			}), n.addEventListener("connectionstatechange", () => {
				if (this.peer !== n) return;
				let e = () => this.fail(new v("network", "The voice connection dropped. Try again."));
				clearTimeout(this.droppedTimer), n.connectionState === "failed" ? e() : n.connectionState === "disconnected" && (this.droppedTimer = window.setTimeout(e, p));
			});
			for (let e of this.mic.getAudioTracks()) n.addTrack(e, this.mic);
			let r = this.channel = n.createDataChannel("oai-events");
			r.addEventListener("message", ({ data: e }) => {
				if (!(this.channel !== r || typeof e != "string" || e.length > 65536)) try {
					this.onEvent(JSON.parse(e));
				} catch {}
			}), r.addEventListener("close", () => {
				this.channel === r && this.snap.status !== "ended" && (this.snap.status === "closing" ? this.finish() : this.fail(new v("network", "The voice connection dropped. Try again.")));
			}), await n.setLocalDescription(await n.createOffer());
			let o = new AbortController();
			this.requests.add(o);
			try {
				await C(n, o.signal);
			} finally {
				this.requests.delete(o);
			}
			if (t !== this.starts) return;
			let { response: s, result: c } = await this.request("/session", {
				sdp: n.localDescription?.sdp,
				mode: this.options.mode ?? "chat"
			}).catch(() => {
				throw new v("network", a.network);
			});
			if (!s.ok) {
				let e = s.status === 404 ? "not-configured" : typeof c?.error?.code == "string" && Object.hasOwn(i, c.error.code) ? i[c.error.code] : "provider";
				throw new v(e, a[e]);
			}
			if (this.peer !== n) return;
			let l = c?.transport?.sdp;
			if (typeof l != "string" || !l.trim() || l.length > 6e4) throw new v("provider", a.provider);
			await n.setRemoteDescription({
				type: "answer",
				sdp: l
			}), this.startTimer = window.setTimeout(() => {
				this.peer === n && this.snap.status === "connecting" && this.fail(new v("network", a.network));
			}, m);
		} catch (e) {
			if (t !== this.starts) return;
			this.fail(e instanceof v ? e : new v("provider", a.provider));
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
		}), this.markHeard(), this.answer(null, t));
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
		if (!e || typeof e != "object" || Array.isArray(e)) return;
		let t = e.usage?.seconds, n = typeof t == "number" && Number.isFinite(t) && t >= 0;
		switch (e.type) {
			case "session.started":
				if (this.ticker) return;
				clearTimeout(this.startTimer), this.startedAt = this.lastActivity = Date.now(), this.ticker = window.setInterval(() => this.tick(), 100), this.set({ status: "listening" }), this.opening && (this.send("session.commentary.append", {
					delegation_id: null,
					content: this.opening
				}), this.awaitingUntil = Date.now() + u);
				break;
			case "session.input_transcript.delta":
			case "session.output_transcript.delta":
				if (typeof e.delta != "string" || e.delta.length > 16e3) return;
				this.lastActivity = Date.now(), this.set({ transcript: b(this.snap.transcript, e.type.includes("input") ? "user" : "assistant", e.delta) });
				break;
			case "session.delegation.created":
				if (typeof e.delegation?.id != "string" || !e.delegation.id || e.delegation.id.length > 200) return;
				this.answer(e.delegation.id);
				break;
			case "session.usage.updated":
				n && this.set({ usageSeconds: t });
				break;
			case "session.closed": this.set({
				usageSeconds: n ? t : null,
				closeReason: typeof e.reason == "string" && e.reason.length <= 200 ? e.reason : null
			}), this.finish();
		}
	}
	answer(e, t) {
		let n = this.starts;
		this.pending++, this.lastActivity = Date.now(), this.live && this.set({ status: "thinking" });
		let r = this.delegate ? t ?? this.heard() : "", i = async () => {
			if (n !== this.starts) return;
			let t = "I couldn't reach the coach just now. Please try again.";
			try {
				t = await (this.delegate ? this.relay(r) : this.ask()) || t;
			} catch {}
			n === this.starts && (this.pending--, this.lastActivity = Date.now(), this.awaitingUntil = Date.now() + u, this.send("session.commentary.append", {
				delegation_id: e,
				content: t
			}));
		};
		return this.queue = this.queue.then(i), this.queue;
	}
	async ask() {
		let e = this.starts, t = await window.wspCoachContext?.().catch(() => void 0);
		if (e !== this.starts) return "";
		let { response: n, result: r } = await this.request("/delegate", {
			transcript: this.snap.transcript.slice(-40),
			studentContext: t
		});
		return n.ok && typeof r?.content == "string" && r.content.length <= 65536 ? r.content : "";
	}
	async request(e, t) {
		let n = new AbortController();
		this.requests.add(n);
		let i = setTimeout(() => n.abort(), 3e4);
		try {
			let i = await r(`${this.base}${e}`, {
				method: "POST",
				headers: { "Content-Type": "application/json" },
				body: JSON.stringify(t),
				signal: n.signal
			}), a = await i.json().catch(() => null);
			if (n.signal.aborted) throw new DOMException("Aborted", "AbortError");
			return {
				response: i,
				result: a
			};
		} finally {
			clearTimeout(i), this.requests.delete(n);
		}
	}
	heard() {
		let e = this.snap.transcript.flatMap((e, t) => e.role === "user" && t >= this.heardTurn ? [e.text.slice(t === this.heardTurn ? this.heardChars : 0).trim()] : []).filter(Boolean).join(" ");
		return this.markHeard(), e;
	}
	markHeard() {
		let e = this.snap.transcript;
		this.heardTurn = Math.max(0, e.length - 1), this.heardChars = e.at(-1)?.text.length ?? 0;
	}
	async relay(e) {
		if (!e) return "I didn't catch that. Could you say it again?";
		let t, n = new Promise((e, n) => {
			t = setTimeout(() => n(/* @__PURE__ */ Error("The coach took too long")), f);
		});
		try {
			return (await Promise.race([this.delegate(e), n])).slice(0, 1800);
		} finally {
			clearTimeout(t);
		}
	}
	playAudio() {
		let e = this.audio;
		e && (this.context?.resume().catch(() => void 0), e.play().then(() => {
			this.audio === e && this.snap.error?.code === "audio" && this.set({ error: null });
		}, () => {
			this.audio === e && (this.set({ error: {
				code: "audio",
				message: h
			} }), document.addEventListener("click", () => this.playAudio(), {
				once: !0,
				capture: !0
			}));
		}));
	}
	tick() {
		let e = Date.now();
		this.inputLevel = x(this.input, this.buffer), this.outputLevel = x(this.output, this.buffer);
		let t = this.snap.status === "speaking";
		this.outputLevel > (t ? c : s) && (this.speakingUntil = e + l, this.awaitingUntil = 0);
		let n = e < this.speakingUntil;
		if ((n || this.pending || this.snap.muted || this.inputLevel > d) && (this.lastActivity = e), e - this.startedAt > this.maxMs) return this.end("limit");
		if (!this.snap.notice && e - this.startedAt > this.maxMs - o * 1e3 && this.set({ notice: "About 2 minutes left in this voice session" }), e - this.lastActivity > this.idleMs) return this.end("idle");
		let r = n ? "speaking" : this.pending || e < this.awaitingUntil ? "thinking" : "listening";
		this.live && r !== this.snap.status && this.set({ status: r });
	}
	fail(e) {
		this.snap.status !== "ended" && (e.code === "not-configured" && Date.now() + 6e4, this.release(), this.set({
			status: "error",
			error: {
				code: e.code,
				message: e.message
			}
		}));
	}
	finish() {
		this.release(), this.set({
			status: "ended",
			error: this.snap.error?.code === "audio" ? null : this.snap.error
		});
	}
	release() {
		this.starts++;
		for (let e of this.requests) e.abort();
		this.requests.clear(), this.queue = Promise.resolve(), clearInterval(this.ticker), this.ticker = 0, clearTimeout(this.closeTimer), clearTimeout(this.droppedTimer), clearTimeout(this.startTimer), this.awaitingUntil = 0, this.mic?.getTracks().forEach((e) => e.stop());
		let e = this.channel, t = this.peer;
		this.channel = null, this.peer = null, e?.close(), t?.close(), this.context?.close().catch(() => void 0), this.audio && (this.audio.srcObject = null), this.peer = this.channel = this.mic = this.audio = this.context = this.input = this.output = null, this.pending = 0, this.inputLevel = this.outputLevel = 0, y === this && (y = null);
	}
};
function C(e, t) {
	return new Promise((n, r) => {
		let i = () => {
			clearTimeout(s), e.removeEventListener("icegatheringstatechange", o), t.removeEventListener("abort", a);
		}, a = () => {
			i(), r(new v("network", "Voice could not connect. Try again."));
		}, o = () => {
			e.iceGatheringState === "complete" && (i(), n());
		}, s = setTimeout(a, 1e4);
		e.addEventListener("icegatheringstatechange", o), t.addEventListener("abort", a, { once: !0 }), t.aborted ? a() : o();
	});
}
typeof window < "u" && (window.addEventListener("pagehide", () => y?.end("hidden", !0)), document.addEventListener("visibilitychange", () => {
	document.visibilityState === "hidden" && y?.end("hidden");
}));
//#endregion
//#region src/lib/orb.ts
var w = {
	speaking: [2.9, 3],
	listening: [1, 1],
	thinking: [2, 1]
};
function T(e, t) {
	let [n, r] = w[t];
	for (let t of e.getAnimations?.({ subtree: !0 }) ?? []) t.updatePlaybackRate(t.effect.target === e ? n : r);
}
//#endregion
//#region src/components/questions/Orb.css?inline
var E = ".orb{background:radial-gradient(circle at 50% 18%, var(--orb-1,#06709e) 0%, var(--orb-2,#0a89c4) 38%, var(--orb-3,#5cc0ee) 70%, var(--orb-4,#e3f1f8) 100%);border-radius:9999px;width:100%;height:100%;position:relative;overflow:hidden;box-shadow:inset 0 -18px 40px #ffffff59}.orb-cloud{filter:blur(6px);background:radial-gradient(closest-side,#ffffffe6,#fff0);border-radius:9999px;position:absolute}.orb-cloud-a{width:75%;height:45%;animation:9s ease-in-out infinite orb-drift-a;top:50%;left:-10%}.orb-cloud-b{width:60%;height:55%;animation:11s ease-in-out infinite orb-drift-b;top:35%;right:-12%}.orb-cloud-c{width:55%;height:30%;animation:13s ease-in-out infinite reverse orb-drift-a;bottom:-8%;left:25%}@property --orb-t{syntax:\"<number>\";inherits:false;initial-value:0}@property --orb-base{syntax:\"<number>\";inherits:false;initial-value:.98}@property --orb-swell{syntax:\"<number>\";inherits:false;initial-value:.03}.orb{scale:calc(var(--orb-base) + var(--orb-t) * var(--orb-swell));transition:--orb-base .3s ease-out,--orb-swell .3s ease-out,opacity .3s ease-out;animation:3.2s ease-in-out infinite orb-breathe}.orb-speaking{--orb-base:1;--orb-swell:.05}.orb-thinking{opacity:.85}@keyframes orb-drift-a{0%,to{transform:translate(0)rotate(0)}50%{transform:translate(14%,-12%)rotate(12deg)}}@keyframes orb-drift-b{0%,to{transform:translate(0)rotate(0)}50%{transform:translate(-16%,10%)rotate(-10deg)}}@keyframes orb-breathe{50%{--orb-t:1}}.orb-level{transform:scale(calc(1 + var(--orb-level,0) * .07));border-radius:9999px}@media (prefers-reduced-motion:reduce){.orb,.orb-cloud{animation:none!important}.orb-level{outline:0 solid color-mix(in srgb, currentColor 35%, transparent);outline-offset:3px;transform:none}.orb-level[data-state=speaking]{outline-width:2px}.orb-level[data-state=thinking]{outline-width:2px;outline-style:dotted}}", D = {
	connecting: "connecting",
	listening: "listening",
	speaking: "speaking",
	thinking: "thinking",
	ended: "idle",
	error: "idle"
}, O = class extends e {
	start(e, t) {
		if (e !== "live") return super.start(e, t);
		if (this.voice || this.controller.signal.aborted) return;
		this.mode = e;
		let n = this.voice = new S({ mode: "resume" }), { signal: r } = this.controller;
		n.setDelegate((e) => (this.onTranscript("user", e), this.onToolCall("edit_resume", {
			signal: r,
			userText: e
		}).then(({ reply: e }) => e || "", (e) => e.message).then((e) => e.replace(/[*_#`>|]+/g, ""))));
		let i = null;
		n.subscribe(() => {
			let e = n.getSnapshot(), t = D[e.status], r = e.error?.message ?? _(e);
			t && t !== this.phase && (t === "idle" && (clearInterval(this.meter), this.controller.abort()), this.state(t)), r !== i && (i = r) && this.onError(i);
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
function k(e) {
	document.head.append(Object.assign(document.createElement("style"), { textContent: E }));
	let t = document.createElement("div");
	t.innerHTML = "<span class=\"orb-cloud orb-cloud-a\"></span><span class=\"orb-cloud orb-cloud-b\"></span><span class=\"orb-cloud orb-cloud-c\"></span>", e.replaceChildren(t);
	let n;
	return {
		update(e) {
			let r = e === "speaking" ? "speaking" : ["listening", "disabled"].includes(e) ? "listening" : "thinking";
			r !== n && (t.className = `orb orb-${n = r}`, T(t, r));
		},
		destroy() {
			t.remove();
		}
	};
}
//#endregion
export { O as VoiceSession, k as mountVoiceOrb, t as voiceSupported };
