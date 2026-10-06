"""The private renderer keeps hosted safeguards and only changes its listener."""
from unittest.mock import patch
from deployment import bind_address, public_origin

with patch.dict('os.environ', {'PORT': '18895', 'RENDER_EXTERNAL_URL': 'https://example.onrender.com', 'RESUME_BIND_HOST': '127.0.0.1'}, clear=True):
    assert bind_address() == ('127.0.0.1', 18895)
    assert public_origin() == 'https://example.onrender.com'
with patch.dict('os.environ', {'PORT': '18895'}, clear=True):
    assert bind_address() == ('0.0.0.0', 18895)
for invalid in ['', 'localhost', '::', '192.168.1.1']:
    with patch.dict('os.environ', {'RESUME_BIND_HOST': invalid}, clear=True):
        try:
            bind_address()
            raise AssertionError('Invalid listener accepted')
        except ValueError:
            pass
print('Private listener and hosted-origin safeguards passed.')
