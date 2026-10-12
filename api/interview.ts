import { deepseekConfigured } from '../server/deepseek.js'
import { interviewTurn } from '../server/interview.js'
import { checkInterview } from '../server/validation.js'
import { endpoint } from '../server/request.js'

export const POST = (request: Request) =>
  endpoint(request, deepseekConfigured, checkInterview, interviewTurn)
