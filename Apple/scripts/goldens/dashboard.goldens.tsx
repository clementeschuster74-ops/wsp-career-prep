import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { renderToStaticMarkup } from 'react-dom/server'
import { test } from 'vitest'
import { Bar } from '@/components/report/Dashboard'

// Real output of src/components/report/Dashboard.tsx's Bar (the meter every Home card uses) for
// the native parity test (Apple/Tests/DashboardTests.swift): the fill width for values in and out
// of range. MockSummary is gone (Home's Mock interviews card replaced it). Never edit the JSON by
// hand:
//   npx vitest run --config Apple/scripts/goldens/dashboard.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data, null, 1) + '\n')

test('dashboard goldens', () => {
  const bars = [0, 0.05, 0.333, 0.5, 0.995, 1, 1.4, -0.2, 7 / 20, 13 / 30].map((value) => {
    const div = document.createElement('div')
    div.innerHTML = renderToStaticMarkup(<Bar value={value} />)
    return { value, width: (div.querySelector('span > span') as HTMLElement).style.width }
  })
  out('dashboard.json', { bars })
})
