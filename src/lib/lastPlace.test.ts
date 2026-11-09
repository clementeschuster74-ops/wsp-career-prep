import { forgetPlaces, goToPage, rememberPlace } from './lastPlace'

beforeEach(forgetPlaces)

test('an address that is no page is not remembered as Home’s place', () => {
  rememberPlace('/home', 'x=1')
  rememberPlace('/no-such-page', '')
  goToPage('report-card', 'question-bank')
  expect(location.pathname + location.search).toBe('/home?x=1')
})
