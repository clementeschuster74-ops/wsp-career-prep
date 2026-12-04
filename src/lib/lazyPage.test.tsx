import { act, render, screen } from '@testing-library/react'
import { Component, type ReactNode } from 'react'
import { renderToString } from 'react-dom/server'
import { expect, test, vi } from 'vitest'
import { lazyPage } from './lazyPage'

const Hello = ({ name }: { name: string }) => <p>Hello {name}</p>

test('a page shows once its file arrives, and without a second request when it was preloaded', async () => {
  let arrive!: (page: typeof Hello) => void
  const load = vi.fn(() => new Promise<typeof Hello>((resolve) => (arrive = resolve)))
  const Page = lazyPage(load)
  const first = render(<Page name="Ada" />)
  expect(first.container).toBeEmptyDOMElement()
  await act(async () => arrive(Hello))
  expect(screen.getByText('Hello Ada')).toBeInTheDocument()
  first.unmount()
  // Shown once: a later mount renders the page at once, without asking for the file again.
  expect(renderToString(<Page name="Grace" />)).toContain('Grace')
  expect(load).toHaveBeenCalledTimes(1)
})

test('a file that fails to load throws from the render, and can be asked for again', async () => {
  const failure = new TypeError('Failed to fetch dynamically imported module')
  const load = vi.fn<() => Promise<typeof Hello>>().mockRejectedValueOnce(failure)
  const Page = lazyPage(load)
  await expect(Page.preload()).rejects.toBe(failure)
  load.mockResolvedValueOnce(Hello)
  await expect(Page.preload()).resolves.toBe(Hello)

  // In a render it reaches the nearest error handler (main.tsx's, for the app).
  const Broken = lazyPage<{ name: string }>(() => Promise.reject(failure))
  const caught = vi.fn()
  class Catch extends Component<{ children: ReactNode }, { failed: boolean }> {
    state = { failed: false }
    static getDerivedStateFromError = () => ({ failed: true })
    componentDidCatch = caught
    render = () => (this.state.failed ? 'failed' : this.props.children)
  }
  vi.spyOn(console, 'error').mockImplementation(() => {})
  await act(async () => {
    render(
      <Catch>
        <Broken name="x" />
      </Catch>,
    )
  })
  expect(caught.mock.calls[0][0]).toBe(failure)
})

test('a visit that goes straight in shows a page already here in one step; after it, or after the log-in, a page opens in two', async () => {
  const fresh = async () => {
    vi.resetModules()
    const { lazyPage } = await import('./lazyPage')
    const pages = [lazyPage(() => Promise.resolve(Hello)), lazyPage(() => Promise.resolve(Hello))]
    await Promise.all(pages.map((page) => page.preload()))
    return pages
  }
  // No act(): only what the first render itself draws. This tab opens on the log-in.
  const [Behind] = await fresh()
  expect(renderToString(<Behind name="Ada" />)).toBe('')
  sessionStorage.setItem('welcomed', '1')
  const [Inner, Later] = await fresh()
  sessionStorage.clear()
  expect(renderToString(<Inner name="Ada" />)).toContain('Ada')
  const first = render(<Inner name="Ada" />)
  expect(screen.getByText('Hello Ada')).toBeInTheDocument()
  first.unmount()
  // Something has shown: the next page's first render is empty, so a tap paints at once.
  expect(renderToString(<Later name="Grace" />)).toBe('')
  await act(async () => void render(<Later name="Grace" />))
  expect(screen.getByText('Hello Grace')).toBeInTheDocument()
})
