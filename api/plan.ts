import { checkRequest } from '../src/data/planSchema.js'
import { offersOnlyReal, planConfigured, planTurn } from '../server/plan.js'
import { endpoint, json } from '../server/request.js'

export const POST = (request: Request) =>
  endpoint(request, planConfigured, checkRequest, async (req) =>
    (await offersOnlyReal(req)) ? planTurn(req) : json(400, { error: 'bad_request' }),
  )
