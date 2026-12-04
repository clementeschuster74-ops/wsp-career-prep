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
