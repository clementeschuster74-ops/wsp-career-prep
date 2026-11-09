import assert from 'node:assert/strict'
import { readFile, writeFile, mkdir, mkdtemp, rm } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { resolve, dirname, basename } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { tmpdir } from 'node:os'
import { bookKnowledgeAuthority } from '../runtime/coach/src/features/books/bookKnowledgeRuntime.js'
import { serializeGeneratedJson } from '../runtime/coach/scripts/question-bank-core.mjs'
import { coachQuestionData, RETRIEVER_ID_SEARCH, SERVER_FILES } from './coach-questions.mjs'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
// The pinned "WSP - HTML" release checkout (hash-checked below); no machine-specific default.
const sourceArgument = process.argv[2] || process.env.WSP_COACH_SOURCE
assert(
  sourceArgument,
  'Usage: node scripts/build-coach.mjs "<WSP - HTML checkout>" (or set WSP_COACH_SOURCE)',
)
const source = resolve(sourceArgument)
const input = await readFile(resolve(source, 'WSP Interview Prep.html'), 'utf8')
const sha256 = (value) => createHash('sha256').update(value).digest('hex')
const expected = '76f5084d189d3abb039245abb13a6d089ac3776a0389d351a49273ae8c1fbf6b'
assert.equal(
  sha256(input),
  expected,
  'Source release changed. Reconcile the 4194 provenance before packaging.',
)
const configs = [
  ...input.matchAll(
    /globalThis\.__WSP_(?:COACH__|GEMINI_LIVE__)\s*=\s*Object\.freeze\([\s\S]*?\);/g,
  ),
].map(([block]) => block)
assert.ok(
  configs.length >= 2 && configs.every((block) => !/(?:["']?apiKey["']?)\s*:/.test(block)),
  'Only the verified keyless Coach release may be packaged.',
)
// Wrap the verified release through a repeatable packaging transform. Never patch its bundle.
const publication =
  /<script>globalThis\.__WSP_EMBEDDED_BOOKS__ = Object\.freeze\([\s\S]*?<\/script>/g
assert.equal(
  [...input.matchAll(publication)].length,
  1,
  'Books publication boundary changed; review before packaging.',
)
// Rebuild the pinned source with Books optional at Coach startup. The original
// checkout stays unchanged; the bundle itself is never patched.
const hostPath = resolve(source, 'src/features/coach/CoachFeatureHost.tsx')
const host = await readFile(hostPath, 'utf8')
assert.equal(
  sha256(host),
  '75c59aaa2c60e3fa2efa79c4ea916eb9dd8fa34a0d7d0e6338c1f1301449a733',
  'Coach startup source changed; review adaptation.',
)
// Requests from the host app (coach/embedded.js relays them): Ask starts a new chat and sends its
// text as the first message, through the draft the Coach composer sends, so a failed send keeps it
// there, with any files (Add files) attached as that composer attaches them; Attach opens the
// composer's question chooser; a bank question opens its thread; a thread request (the app
// sidebar's Chats) selects that saved chat, and an unknown id is ignored; a pin request pins or
// unpins one through the Coach's own action. Ask's text takes the place of any unsent words the new
// chat held (a starter is never added to them) and is sent.
const hostRequests = `  const { ready, openQuestionThread } = coach;
  const [hostRequest, setHostRequest] = useState<{
    readonly kind: "ask" | "attach" | "question" | "thread" | "pin";
    readonly text?: string;
    readonly id?: string;
    readonly answerShown?: boolean;
    readonly pinned?: boolean;
    readonly threadId?: string | null;
    readonly files?: readonly CoachLocalFileAttachment[];
  } | null>(null);
  useEffect(() => {
    const take = (): void => {
      const request = (globalThis as { __wspCoachRequest?: typeof hostRequest }).__wspCoachRequest;
      (globalThis as { __wspCoachRequest?: unknown }).__wspCoachRequest = undefined;
      if (request) setHostRequest(request);
    };
    take();
    document.addEventListener("wsp-coach-request", take);
    return () => document.removeEventListener("wsp-coach-request", take);
  }, []);
  useEffect(() => {
    const request = hostRequest;
    if (request === null || !ready || coach.devicePersistenceConsent?.status !== "granted") return;
    if (request.kind === "question") {
      setHostRequest(null);
      // An ID the Coach doesn't know opens an empty chat beside its error, not the last thread.
      const known = coach.repository.get(request.id ?? "") !== null;
      void (known ? Promise.resolve(null) : coach.newGeneralThread())
        .then(() => openQuestionThread(request.id ?? "", "library", request.answerShown ? "revealed" : "hidden"))
        .then((threadId) => { if (threadId !== null) coach.selectThread(threadId); });
      return;
    }
    if (request.kind === "thread") {
      setHostRequest(null);
      coach.selectThread(request.id ?? "");
      return;
    }
    if (request.kind === "pin") {
      setHostRequest(null);
      void coach.setThreadPinned(request.id ?? "", request.pinned === true);
      return;
    }
    if (request.threadId === undefined) {
      setHostRequest({ ...request, threadId: null });
      void coach.newGeneralThread().then((threadId) => {
        if (threadId === null) return setHostRequest(null);
        const text = request.text ?? "";
        if (text) coach.setDraft(threadId, text);
        setHostRequest({ ...request, threadId });
      });
      return;
    }
    const threadId = request.threadId;
    if (threadId === null || coach.activeThreadId !== threadId) return;
    if (request.kind === "attach") {
      setHostRequest(null);
      requestAnimationFrame(() => document.dispatchEvent(new Event("wsp-coach-open-chooser")));
    } else if (coach.drafts[threadId] === request.text) {
      setHostRequest(null);
      void coach.send(threadId, encodeCoachAttachmentPayload((request.text ?? "").trim(), request.files ?? []));
    }
  }, [coach, hostRequest, openQuestionThread, ready]);
`
const transforms = [
  [
    '      loadEmbeddedBookAuthority(),',
    '      Promise.resolve(embeddedBookKnowledgeAuthority()),',
  ],
  ['  const { ready, openQuestionThread } = coach;\n', hostRequests],
]
// Ask's files go out with its message as the Coach composer sends them.
let adaptedHost =
  'import { encodeCoachAttachmentPayload, type CoachLocalFileAttachment } from "./coachAttachmentPayload";\n' +
  host
for (const [before, after] of transforms) {
  assert.equal(adaptedHost.split(before).length, 2, 'Coach startup adaptation boundary changed.')
  adaptedHost = adaptedHost.replace(before, after)
}
// Keep the native stop action available to touch users while a voice draft is typed.
// Adapt source during packaging; preserve the upstream checkout and its onEnd cleanup.
const voicePath = resolve(source, 'src/features/coach/CoachVoicePanel.tsx')
const voice = await readFile(voicePath, 'utf8')
assert.equal(
  sha256(voice),
  '1dc945460667c78d7ce73251a07ae3571fdedb642a39fbf4cf2544bb1e0d9e8c',
  'Coach voice source changed; review end-control adaptation.',
)
const conditionalExit =
  '{!canSubmit || lifecycle === "local" ? (\n                  <VoiceExitButton disabled={lifecycle === "ending"} onClick={onEnd} />\n                ) : null}'
assert.equal(voice.split(conditionalExit).length, 2, 'Coach voice exit boundary changed.')
const adaptedVoice = voice.replace(
  conditionalExit,
  '<VoiceExitButton disabled={lifecycle === "ending"} onClick={onEnd} />',
)
const sessionPath = resolve(source, 'src/features/coach/CoachSession.tsx')
const session = await readFile(sessionPath, 'utf8')
assert.equal(
  sha256(session),
  'd29ce1eb65e849112fa3132d3bed1efd95f60703ae9fda9440a92e404acb327e',
  'Coach session source changed; review draft handoff.',
)
const endBoundary = '  const endVoiceAndRestoreFocus = (): void => {\n'
assert.equal(session.split(endBoundary).length, 2, 'Coach draft handoff boundary changed.')
// The Coach server decides when an answer needs the web, so the manual Web search toggle is
// off for good: its saved draft positions are cleared and sends never request it.
const searchToggle =
  '  const webSearchAvailable = !bookMode && coach.textProvider?.webSearch === true;\n'
assert.equal(session.split(searchToggle).length, 2, 'Coach web search toggle boundary changed.')
const adaptedSession = session
  .replace(
    endBoundary,
    endBoundary +
      `    if (coach.voice.lifecycle !== "local" && coach.voice.draft.trim()) {
      const spokenDraft = coach.voice.draft;
      coach.setDraft(thread.id, draft.trim() && draft.trim() !== spokenDraft.trim()
        ? draft + "\\n\\n" + spokenDraft : spokenDraft);
    }
`,
  )
  .replace(searchToggle, '  const webSearchAvailable = false;\n')
// The pinned composer assumes at least 160px above it. Embedded landscape windows
// can be shorter; overlay the composer within the viewport instead of clipping actions.
// The question chooser needs room for its controls and about four results (480px).
const composerPath = resolve(source, 'src/features/coach/CoachComposer.tsx')
const composer = await readFile(composerPath, 'utf8')
assert.equal(
  sha256(composer),
  '518036d0885590c905627efaff10631f4db850374389c1b650f735acaaf2757f',
  'Coach composer source changed; review popover adaptation.',
)
// Overlaid, the chooser spans the whole composer so none of it (or the heading above) peeks out.
let adaptedComposer = composer
for (const [before, after] of [
  [
    '        const desiredWidth = popover === "questions" ? 560 : 384;',
    `        const overlay = rect.top - 26 < (popover === "questions" ? 480 : 160);
        const desiredWidth = popover === "questions" ? Math.max(560, overlay ? rect.width : 0) : 384;`,
  ],
  [
    '          bottom: Math.max(viewportPadding, window.innerHeight - rect.top + 10),\n          maxHeight: Math.max(160, rect.top - 26),',
    `          bottom: overlay ? viewportPadding : Math.max(viewportPadding, window.innerHeight - rect.top + 10),
          maxHeight: Math.max(0, overlay ? window.innerHeight - viewportPadding * 2 : rect.top - 26),`,
  ],
  // The "+" menu keeps Add files and Attach question; web search is native (see CoachSession).
  ['    const webSearchExplanationId = `${id}-web-search-explanation`;\n', ''],
  [
    `    const clearWebSearch = (): void => {
      const input = richInputRef.current;
      const offset = input === null ? resolvedWebSearchOffset : readRichComposer(input).webSearchOffset;
      pendingTextareaCaretRef.current = { offset, focus: true };
      onWebSearchChange(false);
    };

    const toggleWebSearch = (): void => {
      if (!webSearchAvailable) return;
      if (webSearch) {
        clearWebSearch();
      } else {
        const offset = boundedOffset(value, inputRef.current?.selectionStart ?? lastTextareaSelectionRef.current);
        pendingRichCaretRef.current = { offset, side: "after", focus: true };
        onWebSearchChange(true, offset);
      }
      closePopover(false);
    };

`,
    '',
  ],
  [
    `            <button
              type="button"
              role="menuitem"
              aria-disabled={webSearchAvailable ? undefined : "true"}
              aria-describedby={webSearchAvailable ? undefined : webSearchExplanationId}
              data-active={webSearch ? "true" : undefined}
              onClick={toggleWebSearch}
            >
              <span className="coach-attachment-menu-icon">{attachmentIcon("web")}</span>
              <span><strong>{t("coach.message.webSearch")}</strong><small>{webSearchAvailable ? t(webSearch ? "coach.composer.searchEnabled" : "coach.composer.findSources") : "Search service not connected"}</small></span>
            </button>
            <span id={webSearchExplanationId} className="sr-only">
              Connect a search service to the local Coach server to enable web search.
            </span>
`,
    '',
  ],
]) {
  assert.equal(
    adaptedComposer.split(before).length,
    2,
    'Coach composer adaptation boundary changed.',
  )
  adaptedComposer = adaptedComposer.replace(before, after)
}
// Money is text: a single $ never opens math, so "$100 of debt and $50 of cash" stays plain. Math is
// $$...$$ (inline or on its own line); \(...\) becomes $$...$$. The upstream $-before-a-digit
// escaping only guarded single-dollar math, and it broke $$1 + r$$, so it goes too.
const richTextPath = resolve(source, 'src/features/coach/CoachRichText.tsx')
let adaptedRichText = await readFile(richTextPath, 'utf8')
assert.equal(
  sha256(adaptedRichText),
  'f3928090cb51a5d2e03b59d75688bffd578e1bc36f9d552e71bbbb7437361199',
  'Coach rich text source changed; review currency adaptation.',
)
for (const [before, after] of [
  [
    /function hasInlineMathCloser[\s\S]*?\n}\n\nfunction normalizeMathText[\s\S]*?\n}\n/,
    'function normalizeMathText(source: string): string {\n  return source.replace(/\\\\\\((.+?)\\\\\\)/gu, (_match, formula: string) => `$$${formula}$$`);\n}\n',
  ],
  [
    'remarkPlugins={[remarkGfm, remarkMath]}',
    'remarkPlugins={[remarkGfm, [remarkMath, { singleDollarTextMath: false }]]}',
  ],
]) {
  assert.equal(adaptedRichText.split(before).length, 2, 'Coach rich text boundary changed.')
  adaptedRichText = adaptedRichText.replace(before, () => after)
}
const appPath = resolve(source, 'src/App.tsx')
let adaptedApp = await readFile(appPath, 'utf8')
assert.equal(
  sha256(adaptedApp),
  '379f6af9d2a55c59d2891d6001e424b1b3ae9fb12f27b8af2cf3f74362363c8b',
  'Coach app source changed; review direct-entry adaptation.',
)
for (const [before, after] of [
  [
    'const [view, setView] = useState<ViewName>("practice");',
    'const [view, setView] = useState<ViewName>(() => new URLSearchParams(window.location.search).get("view") === "coach" ? "coach" : "practice");',
  ],
  [
    'const [coachFeatureRequested, setCoachFeatureRequested] = useState(false);',
    'const [coachFeatureRequested, setCoachFeatureRequested] = useState(view === "coach");',
  ],
  // The workspace serves the same logo under the Resume Builder; /assets/ is not served.
  [
    'src="/assets/brand/wsp-logo-reverse.svg"',
    'src="/resume-builder/assets/brand/wsp-logo-reverse.svg"',
  ],
]) {
  assert.equal(adaptedApp.split(before).length, 2, 'Coach direct-entry boundary changed.')
  adaptedApp = adaptedApp.replace(before, after)
}
// Only revision metadata survives for the existing no-match protocol: no PDFs,
// passages, notes, retrieval index, or claims that Books are available.
const knowledgeBytes = await readFile(
  resolve(root, 'runtime/coach/src/data/bookKnowledge.generated.json'),
)
assert.equal(
  sha256(knowledgeBytes),
  'a77ae225fda8c6d8c2a06f4fac27487124d873ad17ad02b6c6f1d16084f0e3ac',
)
const authority = bookKnowledgeAuthority(JSON.parse(knowledgeBytes))
assert(authority)
const packsPath = resolve(source, 'src/features/books/embeddedBookPacks.ts')
let packs = await readFile(packsPath, 'utf8')
assert.equal(sha256(packs), '1fd2aab7c46a07969961d8c5b389a481645e3e8c332d10abdb1d274a0b2dfaf4')
packs = packs
  .replace(
    'return bookKnowledgeAuthority(readKnowledgePayload());',
    `return ${JSON.stringify(authority)} as const;`,
  )
  .replace(
    'export async function embeddedBookGrounding(queryValue: string): Promise<BookGroundingResult | null> {',
    'export async function embeddedBookGrounding(queryValue: string): Promise<BookGroundingResult | null> {\n  return validateBookGroundingResult({ schemaVersion: 1, status: "no_match", authority: embeddedBookKnowledgeAuthority(), primaryNotes: [], passages: [] });',
  )
await writeFile(
  resolve(root, 'coach/book-authority.json'),
  JSON.stringify(authority, null, 2) + '\n',
)
// The Coach uses only the main Question Bank: its own corpus files are swapped for generated ones.
const questionData = await coachQuestionData(root)
// The question chooser lists questions in the app's order (topic, then number, as questions.json
// is). Section and Difficulty narrow the list before its limit; a search shows the ranked matches,
// then every question whose number starts with, or whose prompt contains, what was typed.
const chooserBoundary = `    const sections = useMemo(() => {
      if (repository === undefined) return [];
      return [...new Set(repository.list().map(({ section }) => section))].sort((left, right) => left.localeCompare(right, "en-US"));
    }, [repository]);

    const questionResults = useMemo(() => {
      if (repository === undefined) return [];
      const query = questionSearch.trim();
      const candidates = query.length === 0
        ? repository.list()
        : repository.search({ text: query, limit: 80 }).flatMap(({ questionId }) => {
            const question = repository.get(questionId);
            return question === null ? [] : [question];
          });
      return candidates.filter((question) => (
        (sectionFilter.length === 0 || question.section === sectionFilter)
        && (difficultyFilter.length === 0 || question.difficulty === difficultyFilter)
      )).slice(0, 20);
    }, [difficultyFilter, questionSearch, repository, sectionFilter]);
`
assert.equal(
  adaptedComposer.split(chooserBoundary).length,
  2,
  'Coach question chooser boundary changed.',
)
const topics = JSON.stringify([
  ...new Set(questionData['questions.json'].map(({ section }) => section)),
])
adaptedComposer = adaptedComposer.replace(
  chooserBoundary,
  () => `    const orderedQuestions = useMemo(() => {
      const topics = ${topics};
      return repository === undefined ? [] : repository.list().sort((left, right) => (
        topics.indexOf(left.section) - topics.indexOf(right.section)
        || left.id.localeCompare(right.id, "en-US", { numeric: true })
      ));
    }, [repository]);

    const sections = useMemo(() => [...new Set(orderedQuestions.map(({ section }) => section))], [orderedQuestions]);

    const questionResults = useMemo(() => {
      const limit = 400; // a whole topic, fast to render; the chooser says when more match
      const capped = (list: readonly Question[]) => Object.assign(list.slice(0, limit), { total: list.length });
      const filter = {
        ...(sectionFilter === "" ? {} : { section: sectionFilter }),
        ...(difficultyFilter === "" ? {} : { difficulty: difficultyFilter }),
      };
      const pool = orderedQuestions.filter((question) => (
        (filter.section === undefined || question.section === filter.section)
        && (filter.difficulty === undefined || question.difficulty === filter.difficulty)
      ));
      const query = questionSearch.trim().toLowerCase();
      if (repository === undefined || query.length === 0) return capped(pool);
      const ids = new Set(pool.map(({ id }) => id));
      const number = query.replace(/[^a-z0-9]/g, "");
      const words = query.split(/\\s+/);
      const ranked = repository.search({ text: query, ...filter }).flatMap(({ questionId }) => {
        const question = repository.get(questionId);
        return question !== null && ids.has(question.id) ? [question] : [];
      });
      const plain = pool.filter(({ id, question, concept, subtopic }) => (
        (number.length > 0 && id.toLowerCase().replace(/[^a-z0-9]/g, "").startsWith(number))
        || words.every((word) => \`\${question} \${concept} \${subtopic}\`.toLowerCase().includes(word))
      ));
      return capped([...new Map([...ranked, ...plain].map((question) => [question.id, question])).values()]);
    }, [difficultyFilter, orderedQuestions, questionSearch, repository, sectionFilter]);

    // The host app's Attach request opens this chooser in the Coach view's composer.
    useEffect(() => {
      if (!attachmentsEnabled || !composerRef.current?.closest(".coach-view")) return;
      const open = (): void => setPopover("questions");
      document.addEventListener("wsp-coach-open-chooser", open);
      return () => document.removeEventListener("wsp-coach-open-chooser", open);
    }, [attachmentsEnabled]);
`,
)
for (const [before, after] of [
  // Fits the search field at 320px.
  [
    'placeholder={t("coach.composer.searchPlaceholder")}',
    'placeholder="ID, concept, topic or question"',
  ],
  [
    '{questionResults.length === 0 ? <p role="status">{t("coach.composer.noQuestions")}</p> : (',
    `{questionResults.total > questionResults.length ? <p className="coach-question-chooser-cap">Showing {questionResults.length.toLocaleString("en-US")} of {questionResults.total.toLocaleString("en-US")}. Pick a section or search to narrow it.</p> : null}
              {questionResults.length === 0 ? <p role="status">{t("coach.composer.noQuestions")}</p> : (`,
  ],
]) {
  assert.equal(adaptedComposer.split(before).length, 2, 'Coach question chooser boundary changed.')
  adaptedComposer = adaptedComposer.replace(before, () => after)
}
const { catalogVersion } = questionData['questionBankManifest.generated.json']
const [first] = questionData['questions.json']
const total = questionData['questions.json'].length.toLocaleString('en-US')
const oldFirstQuestion = 'Describe the three financial statements and what each one tells you?'
// The render-failure page quotes the first question.
const mountPath = resolve(source, 'src/mountApp.tsx')
const mount = await readFile(mountPath, 'utf8')
assert.equal(
  sha256(mount),
  '2318ff2e8d6938ba7fe1566a45eff461bc332584ec368be0da0afae5deaf006d',
  'Coach recovery source changed; review question adaptation.',
)
assert.equal(mount.split(oldFirstQuestion).length, 2, 'Coach recovery question boundary changed.')
const retrieverPath = resolve(source, 'src/services/bankQuestionRetriever.js')
const retriever = await readFile(retrieverPath, 'utf8')
assert.equal(
  retriever.split(RETRIEVER_ID_SEARCH[0]).length,
  2,
  'Coach question ID search boundary changed.',
)
// Regenerate replaces the answer in place: the new answer streams as the next version of the one
// it replaces (the old one stays behind the version arrows) instead of below it.
const transcriptPath = resolve(source, 'src/features/coach/CoachTranscript.tsx')
const transcript = await readFile(transcriptPath, 'utf8')
assert.equal(
  sha256(transcript),
  '3f3e26433aa1957cbbe69e9c8e54c0290c29ce68af61a9acca36512fe8d078a4',
  'Coach transcript source changed; review regenerate adaptation.',
)
// Each version is its own message, so copy/share feedback never carries over to the next one.
let adaptedTranscript = transcript
for (const [before, after] of [
  [
    '        && message.status === "complete"\n',
    '        && ["complete", "sending", "streaming"].includes(message.status)\n',
  ],
  [
    '                  <CoachMessage\n',
    '                  <CoachMessage\n                    key={message.id}\n',
  ],
]) {
  assert.equal(adaptedTranscript.split(before).length, 2, 'Coach regenerate boundary changed.')
  adaptedTranscript = adaptedTranscript.replace(before, after)
}
// Copy (table, response, Share's fallback) falls back to the selection copy when the browser or its
// embedder denies clipboard permission, and gives focus back to the button that copied.
const clipboardPath = resolve(source, 'src/features/coach/coachClipboard.ts')
let adaptedClipboard = await readFile(clipboardPath, 'utf8')
assert.equal(
  sha256(adaptedClipboard),
  '0395d70ee37d09720eac182a36f27bbfe1b5a0defc966082453442df4ef3265a',
  'Coach clipboard source changed; review copy fallback.',
)
for (const [before, after] of [
  [
    '    await navigator.clipboard.writeText(text);\n    return;\n',
    '    if (await navigator.clipboard.writeText(text).then(() => true, () => false)) return;\n',
  ],
  [
    '  const field = document.createElement("textarea");\n',
    '  const focused = document.activeElement as HTMLElement | null;\n  const field = document.createElement("textarea");\n',
  ],
  ['  field.remove();\n', '  field.remove();\n  focused?.focus({ preventScroll: true });\n'],
]) {
  assert.equal(adaptedClipboard.split(before).length, 2, 'Coach clipboard boundary changed.')
  adaptedClipboard = adaptedClipboard.replace(before, after)
}
// The product never shortens Wall Street Prep: every visible "WSP" in the Coach's text is spelled
// out. Book titles used as data contracts (bookContracts.ts and their checks) are not text and stay.
const fullName = (text) => text.replace(/\bWSP\b/g, 'Wall Street Prep')
const catalogPaths = ['en', 'es', 'fr', 'pt-BR'].map((locale) =>
  resolve(source, `src/i18n/catalogs/${locale}.json`),
)
const catalogs = await Promise.all(catalogPaths.map((path) => readFile(path, 'utf8')))
assert(
  catalogs.every((text) => (text.match(/\bWSP\b/g) ?? []).length === 7),
  'Coach catalog names changed; review the full name.',
)
const sourceRowPath = resolve(source, 'src/features/coach/CoachBookSourceRow.tsx')
const sourceRow = await readFile(sourceRowPath, 'utf8')
assert.equal(sourceRow.split('`WSP ${bookTitle}`').length, 2, 'Coach book source title changed.')
const named = [
  ...catalogPaths.map((path, i) => [path, fullName(catalogs[i])]),
  [sourceRowPath, sourceRow.replace('`WSP ${bookTitle}`', '`Wall Street Prep ${bookTitle}`')],
]
const replacements = new Map([
  ...named,
  [hostPath, adaptedHost],
  [voicePath, adaptedVoice],
  [sessionPath, adaptedSession],
  [transcriptPath, adaptedTranscript],
  [clipboardPath, adaptedClipboard],
  [richTextPath, adaptedRichText],
  [composerPath, adaptedComposer],
  [appPath, adaptedApp],
  [packsPath, packs],
  [mountPath, mount.replace(oldFirstQuestion, () => `{${JSON.stringify(first.question)}}`)],
  [retrieverPath, retriever.replace(...RETRIEVER_ID_SEARCH)],
  ...Object.entries(questionData).map(([name, value]) => [
    resolve(source, 'src/data', name),
    JSON.stringify(value),
  ]),
])
const replaced = new Set()
const { build } = await import(
  pathToFileURL(resolve(source, 'node_modules/vite/dist/node/index.js')).href
)
const outDir = await mkdtemp(resolve(tmpdir(), 'wsp-coach-no-books-'))
let moduleSource
try {
  // The runner config loader writes no temporary file into the upstream checkout.
  await build({
    root: source,
    configFile: resolve(source, 'vite.config.ts'),
    configLoader: 'runner',
    base: './',
    publicDir: false,
    plugins: [
      {
        name: 'coach-adaptations',
        enforce: 'pre',
        transform(code, id) {
          if (!replacements.has(id)) return null
          replaced.add(id)
          return replacements.get(id)
        },
      },
    ],
    define: { __REPORT_CATALOG_VERSION__: JSON.stringify(catalogVersion) },
    build: {
      outDir,
      emptyOutDir: true,
      cssCodeSplit: false,
      assetsInlineLimit: Number.MAX_SAFE_INTEGER,
      modulePreload: false,
      rolldownOptions: { output: { codeSplitting: false } },
    },
  })
  assert.deepEqual(
    [...replaced].sort(),
    [...replacements.keys()].sort(),
    'Every Coach adaptation and question file must be replaced.',
  )
  const built = await readFile(resolve(outDir, 'index.html'), 'utf8')
  const entry = built.match(/<script\s+type="module"[^>]*\ssrc="([^"]+)"[^>]*><\/script>/)
  assert(entry, 'Missing rebuilt Coach entry')
  moduleSource = await readFile(resolve(outDir, entry[1]), 'utf8')
} finally {
  await rm(outDir, { recursive: true, force: true })
}
let leanInput = input.replace(publication, '')
const moduleTag = /<script type="module">[\s\S]*?<\/script>/g
assert.equal([...leanInput.matchAll(moduleTag)].length, 1)
leanInput = leanInput.replace(
  moduleTag,
  () => `<script type="module">${moduleSource.replace(/<\/script/gi, '<\\/script')}</script>`,
)
// The static loading preview shows the first question and the count of the bank the Coach now uses.
for (const [before, after] of [
  ['1 of 3,721 ready', `1 of ${total} ready`],
  [
    '<span>Accounting</span><span>Easy</span><span>Preview / 3,721</span>',
    `<span>${first.section}</span><span>${first.difficulty}</span><span>Preview / ${total}</span>`,
  ],
  ['data-bootstrap-question-id="A1.1"', `data-bootstrap-question-id="${first.id}"`],
  ['<h2 data-font-role="mono">A1.1</h2>', `<h2 data-font-role="mono">${first.id}</h2>`],
  [oldFirstQuestion, first.question.replace(/&/g, '&amp;').replace(/</g, '&lt;')],
  ['Ask Coach about A1.1', `Ask Coach about ${first.id}`],
  [
    '"More actions for A1.1" title="More actions for A1.1"',
    `"More actions for ${first.id}" title="More actions for ${first.id}"`,
  ],
]) {
  assert.equal(leanInput.split(before).length, 2, 'Coach loading preview boundary changed.')
  leanInput = leanInput.replace(before, () => after)
}
const scriptHashes = [...leanInput.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/g)].map(
  ([, script]) => `'sha256-${createHash('sha256').update(script).digest('base64')}'`,
)
leanInput = leanInput.replace(
  /script-src 'self' blob:[^;]+/,
  `script-src 'self' blob: ${scriptHashes.join(' ')}`,
)
// The browser talks to this app only: providers are called by the servers, and live voice runs in the host
// app's frame, so the Coach's own policy needs no provider host.
assert.equal(
  leanInput.split(/connect-src [^;]+/).length,
  2,
  'Coach connect policy changed; review before packaging.',
)
leanInput = leanInput.replace(/connect-src [^;]+/, "connect-src 'self'")
assert(
  !/globalThis\.__WSP_(?:EMBEDDED_BOOKS|EMBEDDED_BOOK_PACKS|BOOK_KNOWLEDGE)__ =/.test(leanInput),
  'All Books payloads must be excluded.',
)
const output = leanInput
  .replace(/<script\b/, '<script src="/coach/embedded.js"></script><script')
  .replace('</head>', '<link rel="stylesheet" href="/coach/embedded.css"></head>')
assert.notEqual(output, input)
await mkdir(resolve(root, 'coach'), { recursive: true })
await writeFile(resolve(root, 'coach/index.html'), output)
for (const name of SERVER_FILES)
  await writeFile(
    resolve(root, 'runtime/coach/src/data', name),
    serializeGeneratedJson(questionData[name]),
  )
await writeFile(
  resolve(root, 'coach/provenance.json'),
  JSON.stringify(
    {
      source: basename(source),
      revision: 'e99e7d79a6f07fd5727017e08e7309968c20a5ad',
      sourceSha256: expected,
      packagedSha256: sha256(output),
      bytes: Buffer.byteLength(output),
      questionCatalogVersion: catalogVersion,
      evidence: 'output/playwright/plasma-merge-4194/HANDOFF.md',
      includes: [
        'original Coach engine and single microphone pipeline',
        `main question bank (${total})`,
      ],
      excludes: [
        "the Coach's own question corpus",
        'Books PDFs, packs and knowledge payload',
        'private credential variant',
        'browser storage',
        'server secrets',
      ],
    },
    null,
    2,
  ) + '\n',
)
console.log(
  `Packaged verified keyless Coach release (${(Buffer.byteLength(output) / 1048576).toFixed(1)} MiB).`,
)
