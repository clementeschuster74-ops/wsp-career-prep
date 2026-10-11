import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App.tsx'
import { Welcome } from '@/components/Welcome'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <Welcome>
      <App />
    </Welcome>
  </StrictMode>,
)
