import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
import { ROLES } from '@/data/curriculum'
import { catalogFor } from '@/data/mockCatalog'

// Real output of the web's mockCatalog.ts, every role's suggested interviews in order, for
// Apple/Tests/MockCatalogTests.swift. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/mock-catalog.vitest.config.ts
test('mockCatalog goldens', () => {
  const data = { roles: ROLES, catalog: Object.fromEntries(ROLES.map((r) => [r, catalogFor(r)])) }
  writeFileSync(
    fileURLToPath(new URL('mock-catalog.json', import.meta.url)),
    JSON.stringify(data) + '\n',
  )
})
