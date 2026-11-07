"""Document exports and visual Coach share the small instance's browser budget."""
import docs_service
import resume_vision

with docs_service.SLOTS:
    acquired = resume_vision._RENDER_SLOTS.acquire(blocking=False)
    if acquired:
        resume_vision._RENDER_SLOTS.release()
    assert not acquired, 'Visual Coach must not start another browser during a document export'

assert resume_vision._RENDER_SLOTS.acquire(blocking=False), 'A completed export must release the browser budget'
resume_vision._RENDER_SLOTS.release()
print('Shared single-browser admission and release passed.')
