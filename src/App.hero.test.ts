const hero = () => document.head.querySelector('link[rel="preload"][as="image"]')
// The app's file, run as on a page load: after React's client, as main.tsx has it.
const load = () => import('react-dom/client').then(() => import('./App'))

test('Home’s picture is asked for as the app’s file runs, where Home shows next', async () => {
  // Behind the log-in it would go unused until the student is through.
  window.history.replaceState(null, '', '/home')
  await load()
  expect(hero()).toBeNull()
  // A visit that goes straight in: the picture is on its way before Home's card is drawn.
  sessionStorage.setItem('welcomed', '1')
  vi.resetModules()
  await load()
  expect(hero()).toHaveAttribute('href', expect.stringContaining('hero-character'))
  expect(hero()).toHaveAttribute('fetchpriority', 'high')
})
