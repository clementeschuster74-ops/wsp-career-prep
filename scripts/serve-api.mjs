// Serve the same bounded handlers as Vite; only this entry point owns a listener and shutdown.
import http from 'node:http'
import { handleNode } from '../server/http.ts'
import { drain } from '../server/request.ts'

const port = Number(process.env.PORT ?? 18896)
const server = http.createServer((request, response) => {
  // Nothing may escape: an unhandled rejection would stop the server for every student.
  handleNode(request, response, server.address().port).catch(() => response.destroy())
})
server.requestTimeout = 30_000
server.headersTimeout = 15_000
server.listen(port, '127.0.0.1', () =>
  console.log(`Interview API: http://127.0.0.1:${server.address().port}`),
)
let closing = false
function shutdown() {
  if (closing) return
  closing = true
  drain()
  server.close(() => process.exit(0))
  server.closeIdleConnections()
  setTimeout(() => {
    server.closeAllConnections()
    process.exit(0)
  }, 9000).unref()
}
process.once('SIGTERM', shutdown)
process.once('SIGINT', shutdown)
