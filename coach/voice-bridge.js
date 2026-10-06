(() => {
  const NativeWebSocket = window.WebSocket;
  const endpoint = new URL('/api/coach/voice', location.href);
  endpoint.protocol = location.protocol === 'https:' ? 'wss:' : 'ws:';
  const remote = 'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained';

  // Adapt authentication only. The original Coach owns microphone, PCM, playback,
  // setup/tools, consent, reconnect policy, transcript and cancellation lifecycle.
  class EphemeralSocket extends EventTarget {
    readyState = NativeWebSocket.CONNECTING;
    bufferedAmount = 0;
    extensions = '';
    protocol = '';
    url = endpoint.href;
    onopen = null;
    onmessage = null;
    onerror = null;
    onclose = null;
    controller = new AbortController();
    socket = null;
    closed = false;
    mode = 'blob';

    constructor() {
      super();
      void this.connect();
    }

    emit(event) {
      this.dispatchEvent(event);
      this[`on${event.type}`]?.call(this, event);
    }

    async connect() {
      document.dispatchEvent(new CustomEvent('wsp-coach-voice-error', { detail: null }));
      try {
        const response = await fetch('/coach-api/voice-token', {
          method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}',
          signal: AbortSignal.any([this.controller.signal, AbortSignal.timeout(45000)]),
        });
        if (!response.ok) throw new Error('Voice service is unavailable.');
        const { token } = await response.json();
        if (typeof token !== 'string' || !token.startsWith('auth_tokens/') || token.length > 8192) throw new Error('Invalid voice session.');
        if (this.closed) return;
        // The one-use token is held only in this connection, never persisted or logged.
        const socket = this.socket = new NativeWebSocket(`${remote}?access_token=${encodeURIComponent(token)}`);
        socket.binaryType = this.mode;
        socket.onopen = () => { if (!this.closed) { this.readyState = NativeWebSocket.OPEN; this.emit(new Event('open')); } };
        socket.onmessage = event => { if (!this.closed) this.emit(new MessageEvent('message', { data: event.data, origin: event.origin })); };
        socket.onerror = () => { if (!this.closed) this.emit(new Event('error')); };
        socket.onclose = event => {
          if (this.closed) return;
          if (/credit|prepay|billing|quota/i.test(event.reason)) document.dispatchEvent(new CustomEvent('wsp-coach-voice-error', { detail: 'billing' }));
          this.closed = true;
          this.readyState = NativeWebSocket.CLOSED;
          this.emit(new CloseEvent('close', { code: event.code, reason: event.reason, wasClean: event.wasClean }));
        };
      } catch {
        if (this.closed) return;
        document.dispatchEvent(new CustomEvent('wsp-coach-voice-error', { detail: 'connection' }));
        this.readyState = NativeWebSocket.CLOSED;
        this.closed = true;
        this.emit(new Event('error'));
        this.emit(new CloseEvent('close', { code: 1006, reason: 'Voice service could not connect. Try again.', wasClean: false }));
      }
    }

    get binaryType() { return this.mode; }
    set binaryType(value) { this.mode = value; if (this.socket) this.socket.binaryType = value; }
    send(data) {
      if (this.readyState !== NativeWebSocket.OPEN) throw new DOMException('Socket is not open.', 'InvalidStateError');
      this.socket.send(data);
    }
    close(code = 1000, reason = '') {
      if (this.closed) return;
      this.closed = true;
      this.controller.abort();
      this.socket?.close(code, reason);
      this.readyState = NativeWebSocket.CLOSED;
      queueMicrotask(() => this.emit(new CloseEvent('close', { code, reason, wasClean: true })));
    }
  }

  function CoachWebSocket(url, protocols) {
    return new URL(url, location.href).href === endpoint.href
      ? new EphemeralSocket()
      : protocols === undefined ? new NativeWebSocket(url) : new NativeWebSocket(url, protocols);
  }
  Object.setPrototypeOf(CoachWebSocket, NativeWebSocket);
  CoachWebSocket.prototype = NativeWebSocket.prototype;
  window.WebSocket = CoachWebSocket;
  document.addEventListener('DOMContentLoaded', () => {
    const runtime = globalThis.__WSP_GEMINI_LIVE__;
    if (runtime) globalThis.__WSP_GEMINI_LIVE__ = Object.freeze({ ...runtime, endpoint: endpoint.href });
  });
})();
