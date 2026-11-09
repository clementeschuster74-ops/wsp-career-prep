import {
  askNotice,
  COACH_WRAPPER,
  MAX_COACH_MESSAGE,
  TOO_LARGE,
  TOO_LONG,
  tooLarge,
  type CoachFile,
} from './coachBridge'

const file = (length: number): CoachFile[] => [
  { name: 'notes.txt', type: 'text/plain', size: length, content: 'x'.repeat(length) },
]
const MESSAGE = 'Summarize this'

// The Coach's server refuses a request over 8,000 characters, wrapped files and all (its
// MAX_USER_CODE_UNITS), and the Coach frame drops an Ask whose text is over 8,000 without a word:
// the app stops both before they happen, and says why.
test('files with a message are accepted up to 8,000 characters in all, and refused at 8,001', () => {
  expect(MAX_COACH_MESSAGE).toBe(8000)
  const total = (length: number) =>
    JSON.stringify(file(length)).length + MESSAGE.length + COACH_WRAPPER
  // The longest file that still fits beside the message
  let longest = 0
  while (!tooLarge(MESSAGE, file(longest + 1))) longest++
  expect(total(longest)).toBe(8000)
  expect(total(longest + 1)).toBe(8001)
  expect(askNotice(MESSAGE, file(longest))).toBeUndefined()
  expect(askNotice(MESSAGE, file(longest + 1))).toBe(TOO_LARGE)
  // Padding around the message doesn't count
  expect(askNotice(`  ${MESSAGE}  `, file(longest))).toBeUndefined()
})

test('a message alone is accepted up to 8,000 characters and refused at 8,001', () => {
  expect(askNotice('x'.repeat(8000), [])).toBeUndefined()
  expect(askNotice('x'.repeat(8001), [])).toBe(TOO_LONG)
  expect(TOO_LONG).toBe('Your message is too long for one Coach request. Shorten it.')
  // The Coach sends the message trimmed
  expect(askNotice(`${'x'.repeat(8000)}   \n`, [])).toBeUndefined()
})

test('a long message is the Coach’s limit only when it goes to the Coach', () => {
  // A study session's tutor takes far more, so tooLarge, which that path uses, looks at files only
  expect(tooLarge('x'.repeat(20_000), [])).toBe(false)
})
