import { deepseekConfigured } from '../../server/deepseek.js'
import { checkNextRequest, nextStepTurn } from '../../server/nextStep.js'
import { endpoint } from '../../server/request.js'

export const POST = (request: Request) =>
  endpoint(request, deepseekConfigured, checkNextRequest, nextStepTurn)
