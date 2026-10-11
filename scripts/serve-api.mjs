// Serve the existing interview handlers; provider credentials stay behind the gateway.
import http from 'node:http';
import { Readable } from 'node:stream';
import { POST as drill } from '../api/drill/index.ts';
import { GET as drillStatus } from '../api/drill/status.ts';
import { POST as session } from '../api/session.ts';
import { POST as interview } from '../api/interview.ts';
import { POST as plan } from '../api/plan.ts';
import { POST as planNext } from '../api/plan/next.ts';
import { POST as voice } from '../api/voice/index.ts';
import { GET as voiceStatus } from '../api/voice/status.ts';

const routes = new Map([
  ['/api/drill', ['POST', drill]], ['/api/drill/status', ['GET', drillStatus]],
  ['/api/session', ['POST', session]], ['/api/interview', ['POST', interview]],
  ['/api/plan', ['POST', plan]], ['/api/plan/next', ['POST', planNext]],
  ['/api/voice', ['POST', voice]], ['/api/voice/status', ['GET', voiceStatus]],
]);
const port = Number(process.env.PORT ?? 18896);
const server = http.createServer(async (request, response) => {
  const reply = (status, value) => {
    response.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
    response.end(JSON.stringify(value));
  };
  const host = request.headers.host;
  const allowedHosts = new Set([`127.0.0.1:${server.address().port}`, `localhost:${server.address().port}`]);
  if (!allowedHosts.has(host) || (request.headers.origin && request.headers.origin !== `http://${host}`)
      || request.headers['sec-fetch-site'] === 'cross-site') return reply(403, { error: 'Origin rejected.' });
  if (request.url === '/healthz' && request.method === 'GET') return reply(200, { ok: true, service: 'wsp-interview-api' });
  const route = routes.get(request.url);
  if (!route) return reply(404, { error: 'Unknown endpoint.' });
  if (request.method !== route[0]) return reply(405, { error: `Use ${route[0]}.` });
  try {
    let body;
    if (request.method === 'POST') {
      if (request.headers['content-type']?.split(';')[0] !== 'application/json') return reply(415, { error: 'Use JSON.' });
      const chunks = [];
      let size = 0;
      for await (const chunk of request) {
        size += chunk.length;
        if (size > 1024 * 1024) return reply(413, { error: 'Request is too large.' });
        chunks.push(chunk);
      }
      body = Buffer.concat(chunks).toString('utf8');
      let parsed;
      try { parsed = JSON.parse(body); } catch { return reply(400, { error: 'Invalid JSON.' }); }
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return reply(400, { error: 'Use a JSON object.' });
    }
    const result = await route[1](new Request(`http://${host}${request.url}`, { method: request.method, headers: request.headers, body }));
    response.writeHead(result.status, { ...Object.fromEntries(result.headers), 'Cache-Control': 'no-store' });
    if (result.body) Readable.fromWeb(result.body).pipe(response);
    else response.end();
  } catch {
    if (!response.headersSent) reply(502, { error: 'Interview service unavailable.' });
    else response.end();
  }
});
server.listen(port, '127.0.0.1', () => console.log(`Interview API: http://127.0.0.1:${server.address().port}`));
