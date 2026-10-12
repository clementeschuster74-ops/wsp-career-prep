import { deepseekConfigured } from '../../server/deepseek.js'
import { drillTurn } from '../../server/drill.js'
import { checkDrill } from '../../server/validation.js'
import { endpoint } from '../../server/request.js'

export const POST = (request: Request) =>
  endpoint(request, deepseekConfigured, checkDrill, drillTurn)
