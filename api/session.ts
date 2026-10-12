import { deepseekConfigured } from '../server/deepseek.js'
import { sessionTurn } from '../server/session.js'
import { checkSession } from '../server/validation.js'
import { endpoint } from '../server/request.js'

export const POST = (request: Request) =>
  endpoint(request, deepseekConfigured, checkSession, sessionTurn)
