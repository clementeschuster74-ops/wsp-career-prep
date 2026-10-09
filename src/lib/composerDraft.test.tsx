import { renderHook, act } from '@testing-library/react'
import { useComposerDraft } from './composerDraft'

test('drafts survive remounts, isolate identities, and clear only their own key', () => {
  const first = renderHook(({ id }) => useComposerDraft(id), { initialProps: { id: 'test:a' } })
  act(() => first.result.current[1]('Unsent answer'))
  first.rerender({ id: 'test:b' })
  expect(first.result.current[0]).toBe('')
  act(() => first.result.current[1]('Different answer'))
  first.unmount()
  const reopened = renderHook(() => useComposerDraft('test:a'))
  expect(reopened.result.current[0]).toBe('Unsent answer')
  act(() => reopened.result.current[1](''))
  reopened.unmount()
  expect(renderHook(() => useComposerDraft('test:a')).result.current[0]).toBe('')
  expect(renderHook(() => useComposerDraft('test:b')).result.current[0]).toBe('Different answer')
})

test('blocked browser storage still retains a draft across navigation in this page', () => {
  const blocked = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('Storage blocked', 'SecurityError')
  })
  const first = renderHook(() => useComposerDraft('test:blocked'))
  act(() => first.result.current[1]('Keep this locally'))
  first.unmount()
  expect(renderHook(() => useComposerDraft('test:blocked')).result.current[0]).toBe(
    'Keep this locally',
  )
  blocked.mockRestore()
})
