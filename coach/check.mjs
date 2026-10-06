import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import vm from 'node:vm';

class SocketCloseEvent extends Event { constructor(type, options) { super(type); Object.assign(this, options); } }
const code = await readFile(new URL('./voice-bridge.js', import.meta.url), 'utf8');
const tick = () => new Promise(resolve => setImmediate(resolve));
function harness(fetch) {
  const sockets = [];
  class NativeSocket {
    static CONNECTING = 0; static OPEN = 1; static CLOSING = 2; static CLOSED = 3;
    readyState = 0;
    sent = [];
    constructor(url) { this.url = url; sockets.push(this); }
    send(value) { this.sent.push(value); }
    close() { this.readyState = 3; }
  }
  const context = { WebSocket: NativeSocket, EventTarget, Event, MessageEvent, CustomEvent, CloseEvent: SocketCloseEvent, URL, DOMException, AbortController, AbortSignal, queueMicrotask, fetch, location: { href: 'http://127.0.0.1:18897/coach/', protocol: 'http:' }, document: new EventTarget() };
  context.window = context;
  vm.runInNewContext(code, context);
  return { context, sockets };
}
let resolveToken;
const pending = new Promise(resolve => { resolveToken = resolve; });
const cancelled = harness(() => pending);
const early = new cancelled.context.WebSocket('ws://127.0.0.1:18897/api/coach/voice');
early.close();
resolveToken({ ok: true, json: async () => ({ token: 'auth_tokens/synthetic' }) });
await tick();
assert.equal(cancelled.sockets.length, 0, 'Cancel before token resolves must never create a socket');
assert.equal(early.readyState, 3);

const failed = harness(async () => ({ ok: false }));
const failure = new failed.context.WebSocket('ws://127.0.0.1:18897/api/coach/voice');
let errors = 0, closes = 0;
failure.onerror = () => errors++;
failure.onclose = () => closes++;
await tick();
assert.equal(errors, 1); assert.equal(closes, 1); assert.equal(failed.sockets.length, 0);

let requests = 0;
const connected = harness(async (url, options) => {
  requests++;
  assert.equal(url, '/coach-api/voice-token'); assert.equal(options.body, '{}');
  return { ok: true, json: async () => ({ token: 'auth_tokens/synthetic' }) };
});
connected.context.__WSP_GEMINI_LIVE__ = { model: 'synthetic-model', endpoint: 'wss://generativelanguage.googleapis.com/original', voice: 'Kore' };
connected.context.document.dispatchEvent(new Event('DOMContentLoaded'));
assert.equal(connected.context.__WSP_GEMINI_LIVE__.endpoint, 'ws://127.0.0.1:18897/api/coach/voice');
assert.equal('apiKey' in connected.context.__WSP_GEMINI_LIVE__, false);
const socket = new connected.context.WebSocket('ws://127.0.0.1:18897/api/coach/voice');
socket.binaryType = 'arraybuffer';
await tick();
assert.equal(requests, 1); assert.equal(connected.sockets.length, 1);
const native = connected.sockets[0];
assert.ok(native.url.endsWith('BidiGenerateContentConstrained?access_token=auth_tokens%2Fsynthetic'));
assert.equal(native.binaryType, 'arraybuffer');
native.readyState = 1; native.onopen();
socket.send('original-coach-setup');
assert.deepEqual(native.sent, ['original-coach-setup']);
socket.close(); socket.close();
assert.equal(native.readyState, 3);
assert.equal(requests, 1);
console.log('PASS: token request input boundary, single connection, original payload forwarding, cancel-before-token, token errors and idempotent close; no microphone or provider used.');
