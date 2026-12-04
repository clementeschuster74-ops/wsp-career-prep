import {
  ArrowDownUp,
  ChartNoAxesColumnIncreasing,
  ChevronLeft,
  Flame,
  Gauge,
  ChevronRight,
  Eye,
  EyeOff,
  FilePlus2,
  Goal,
  LibraryBig,
  Plus,
  SearchX,
} from 'lucide-react'
import {
  Fragment,
  Suspense,
  lazy,
  startTransition,
  useCallback,
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react'
import { ChapterTabs } from '@/components/home/ChapterTabs'
import { RolePicker } from '@/components/shared/RolePicker'
import { useRole } from '@/lib/role'
import {
  DifficultyIcon,
  ScoreDot,
  StarIcon,
  TAG_UI,
  TagIcon,
  TierIcon,
  Tooltip,
} from '@/components/questions/MetaIcons'
import { QuestionDetail, type Browsing } from '@/components/questions/QuestionDetail'
import { QuestionRow } from '@/components/questions/QuestionRow'
import { StudySets } from '@/components/questions/StudySets'
import { EmptyList, YourList } from '@/components/questions/YourList'
import { MyQuestionDialog } from '@/components/questions/MyQuestionDialog'
import { PaperLbo } from '@/components/questions/PaperLbo'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'
import { FilterButtons, FilterMenu, type Facet } from '@/components/questions/FilterControls'
import { ListSearch } from '@/components/shared/ListSearch'
import { chaptersFor, type Chapter } from '@/data/curriculum'
import { drillSetQuestions, drillSetUrl, setName } from '@/data/drillOrder'
import { findLesson } from '@/data/sessions'
import { CONCEPTS, conceptsOf } from '@/data/focus'
import { isOwn, ownQuestions, scoreBandOf, useProgress } from '@/data/progress'
import { LIST_TIERS, SCORE_BANDS, SORTS, TAGS, type SortId } from '@/data/questionMeta'
import { tierOf, topicQuestionsFor } from '@/data/relevance'
import {
  DIFFICULTIES,
  chapterOf,
  matchesSearch,
  questionByNumber,
  questionById,
  questionsByIds,
  type Question,
} from '@/data/questions'
import { orderQuestions } from '@/data/questionOrder'
import { historyState, navigate, useLocation } from '@/lib/router'
import {
  PAGE_PATH,
  placeLabel,
  questionsUrl,
  readQuestionView,
  subpath,
  type DrillSet,
  type QuestionView,
} from '@/lib/routes'
import { clearRun, runFor, runKey } from '@/lib/run'
import { useIndicator } from '@/lib/motion'
import { cn, normalize, rovingTabs, viewTab } from '@/lib/utils'

// Brain Teasers is a tab of its own, loaded when opened.
const BrainTeasers = lazy(() =>
  import('@/components/games/BrainTeasers').then((m) => ({ default: m.BrainTeasers })),
)

export function QuestionBank({
  onOpenLesson,
}: {
  onOpenLesson: (lessonId: string, from?: string) => void
}) {
  const progress = useProgress()
  // Everything the list shows lives in the URL (see lib/routes), so reload, Back, and shared links
  // land in the same place. /questions/ACC-12 opens that question over the same filters.
  const role = useRole()
  const { path, params } = useLocation()
  const view = readQuestionView(params)
  // The student's own questions (MY-1…): in My questions, and in their topic's list if they gave one.
  const own = useMemo(() => ownQuestions(progress.mine), [progress.mine])
  const topicOf = (x: Question): Chapter | undefined =>
    isOwn(x) ? progress.mine[x.id]?.topic : chapterOf(x)
  const number = subpath(path, 'question-bank')?.toLowerCase()
  const open = questionByNumber(number ?? '') ?? own.find((x) => x.number.toLowerCase() === number)
  // My questions (list=mine) steps through them all; one without a topic is only there.
  const mineView = open ? isOwn(open) && (!!view.mine || !topicOf(open)) : !!view.mine
  const mineUrl = questionsUrl({ ...EMPTY_VIEW, mine: true })
  const [adding, setAdding] = useState(false)
  // The Paper LBO tab (/paper-lbo): the tool under the title and tabs.
  const lbo = path === PAGE_PATH['paper-lbo']
  // Brain Teasers is list=teasers; a question opened from it belongs to All questions.
  const teasers = !!view.teasers && !open
  // All questions shows one topic, or every topic under the All tab (null, topic=all in the URL).
  const chapter: Chapter | null =
    view.topic === 'all' ? null : (view.topic ?? (open && topicOf(open)) ?? 'Accounting')
  const urlTopic: Chapter | 'all' = chapter ?? 'all'
  const query = view.q
  const tiers = view.tiers
  const difficulties = view.difficulties
  const scores = view.scores
  const tags = view.tags
  const starredOnly = view.starred
  const sort: SortId = view.sort ?? 'number'
  // The view tabs' underline slides to what's selected.
  const tab = lbo
    ? 'lbo'
    : teasers
      ? 'teasers'
      : view.set != null
        ? 'sets'
        : mineView
          ? 'mine'
          : 'all'
  const viewTabs = useIndicator<HTMLDivElement>(tab)
  // Filter changes replace the history entry and go back to page 1.
  const update = (patch: Partial<QuestionView>) =>
    navigate(questionsUrl({ ...view, topic: urlTopic, page: 1, ...patch }), { replace: true })
  const setQuery = (q: string) => update({ q })
  const setChapter = (topic: Chapter) => update({ topic })
  const [quickId, setQuickId] = useState<string | null>(null)
  const hintId = useId()
  // Coming back from a question returns to where you were in the list.
  const listScroll = useRef<number | null>(null)
  useLayoutEffect(() => {
    if (open || listScroll.current === null) return
    window.scrollTo(0, listScroll.current)
    listScroll.current = null
  })

  // Each topic's questions for the role: always, usually, sometimes, the rest, then their own.
  const topicQuestions = useMemo(() => {
    const topics = new Map(
      chaptersFor(role).map((c) => [
        c,
        [
          ...topicQuestionsFor(role, c).map((x) => questionById(x.id)),
          ...own.filter((x) => progress.mine[x.id]?.topic === c),
        ],
      ]),
    )
    return (c: Chapter) => topics.get(c) ?? []
  }, [role, own, progress.mine])

  const q = normalize(query.trim())
  // Whether a question passes a set of filters (the current ones, or them with a change).
  type Filters = Pick<QuestionView, 'tiers' | 'difficulties' | 'scores' | 'tags' | 'starred'>
  const passes = (x: Question, f: Filters) =>
    (!f.tiers.length || f.tiers.some((t) => t === tierOf(role, x))) &&
    (!f.difficulties.length || f.difficulties.includes(x.difficulty)) &&
    (!f.scores.length || f.scores.includes(scoreBandOf(progress.drills[x.id]))) &&
    (!f.tags.length || f.tags.some((t) => progress.tags[x.id] === t)) &&
    (!f.starred || !!progress.starred[x.id]) &&
    (!view.concept || conceptsOf(x).includes(view.concept)) &&
    matchesSearch(x, q)
  const current: Filters = { tiers, difficulties, scores, tags, starred: starredOnly }
  const matches = (x: Question) => passes(x, current)
  // All questions hides what's never asked for the role (the student's own questions stay), behind
  // "Show Them"; shown ones are tagged. Your list is the prep, so it has none of them.
  const showOutside = !!view.outside
  const notAsked = `Not asked for ${role}`
  const visible = (x: Question) => showOutside || isOwn(x) || tierOf(role, x) !== 'other'
  const byRole = chaptersFor(role)
  const order = (xs: Question[]) => orderQuestions(xs, sort, role, progress.drills, topicOf)

  const chapters = chapter ? [chapter] : byRole
  // A search looks in every topic (people often search because they don't know where something
  // lives): the current topic first, then the rest in their usual order. Otherwise, just this one.
  // Other topics follow in order of how much they matter for the role. All is already every topic.
  const listChapters = q && chapter ? [chapter, ...byRole.filter((c) => c !== chapter)] : chapters
  // Under All, and for other topics' search results, each group is headed by its topic.
  const headed = (c: Chapter) => c !== chapter && (chapter === null || !!q)
  // One list per topic, sorted across the whole topic rather than by section. Each view builds
  // only its own list (an open question builds its own below), so a keystroke filters just that.
  // A topic is filtered once a render, whoever asks: its list, its tab's count, what stays hidden.
  const filtered = new Map<Chapter, { listed: Question[]; hidden: number }>()
  const filter = (c: Chapter) => {
    let found = filtered.get(c)
    if (!found) {
      const all = topicQuestions(c).filter(matches)
      const listed = all.filter(visible)
      filtered.set(c, (found = { listed, hidden: all.length - listed.length }))
    }
    return found
  }
  const listFor = (c: Chapter) => filter(c).listed
  const groups = open
    ? []
    : listChapters
        .map((c) => ({ chapter: c, questions: order(listFor(c)) }))
        .filter((g) => g.questions.length > 0)
  const shown = groups.reduce((n, g) => n + g.questions.length, 0)
  // What these filters and this search would show if the questions outside the role weren't hidden.
  const hidden = open || showOutside ? 0 : listChapters.reduce((n, c) => n + filter(c).hidden, 0)

  // How many are outside the role: the hidden ones, or (once shown) those on screen, each tagged.
  const outside = showOutside
    ? groups.reduce(
        (n, g) => n + g.questions.filter((x) => !isOwn(x) && tierOf(role, x) === 'other').length,
        0,
      )
    : hidden
  const outsideLabel = showOutside
    ? `Showing questions outside your role too, tagged “${notAsked}”. Hide them`
    : q
      ? `${hidden} more ${hidden === 1 ? 'match' : 'matches'} outside your role. Show them`
      : `${hidden} ${hidden === 1 ? 'question' : 'questions'} outside your role ${hidden === 1 ? 'is' : 'are'} hidden. Show them`

  // All questions pages through its list in order, then regrouped, so a topic can run across two
  // pages.
  const [pageSize, setPageSize] = useState(loadPageSize)
  const topRef = useRef<HTMLDivElement>(null)
  const total = shown
  const pageCount = Math.max(1, Math.ceil(total / pageSize))
  const page = Math.min(view.page, pageCount)
  const goTo = (next: number) => {
    navigate(questionsUrl({ ...view, topic: urlTopic, page: next }), { replace: true })
    topRef.current?.scrollIntoView({ block: 'start' })
  }
  const first = (page - 1) * pageSize
  let offset = 0
  const pageGroups = groups
    .map((g) => {
      const start = offset
      offset += g.questions.length
      return {
        ...g,
        total: g.questions.length,
        questions: g.questions.slice(
          Math.max(0, first - start),
          Math.max(0, first + pageSize - start),
        ),
      }
    })
    .filter((g) => g.questions.length > 0)

  // A changed list keeps the rows it had and draws its new ones a screen at a time: the first
  // screen with the change, the rest right after it, so no step holds a key or a tap for long.
  // Back from a question the list is whole at once, for its place on the page.
  const pageIds = open ? null : pageGroups.flatMap((g) => g.questions.map((x) => x.id)).join(' ')
  const [drawn, setDrawn] = useState({ ids: pageIds, had: new Set<string>(), rows: Infinity })
  const isDrawn = (id: string, nth: number) => nth < drawn.rows || drawn.had.has(id)
  if (drawn.ids !== pageIds)
    setDrawn({
      ids: pageIds,
      had: new Set(drawn.ids?.split(' ').filter(isDrawn)),
      rows: drawn.ids === null || pageIds === null ? Infinity : screenRows(),
    })
  const more = drawn.ids === pageIds && drawn.rows < Math.min(pageSize, total - first)
  useEffect(() => {
    if (more) startTransition(() => setDrawn((d) => ({ ...d, rows: d.rows + screenRows() })))
  }, [more, drawn])
  let nth = 0

  const narrowed =
    !!q ||
    tiers.length > 0 ||
    difficulties.length > 0 ||
    scores.length > 0 ||
    tags.length > 0 ||
    starredOnly ||
    !!view.concept
  const cleared = {
    q: '',
    tiers: [],
    difficulties: [],
    scores: [],
    tags: [],
    starred: false,
    concept: null,
  }
  const clear = () => update(cleared)

  // Opening a question adds a history entry marked as coming from the list, so the page's own back
  // arrow can be a real Back (keeping scroll and page) rather than a fresh visit.
  const openQuestion = (x: Question) => {
    listScroll.current = window.scrollY
    // Keep the expanded answer so Back restores the same list height and scroll position.
    // Opened from another topic's search results, it browses that topic (same search and filters);
    // from All, it browses All.
    navigate(
      questionsUrl(
        mineView
          ? { ...EMPTY_VIEW, mine: true }
          : { ...view, topic: chapter ? (topicOf(x) ?? null) : 'all' },
        x.number,
      ),
      { state: { fromList: true } },
    )
    window.scrollTo(0, 0)
  }
  // One function for every row and render, so a row is drawn again only when it changes.
  const latestOpen = useRef(openQuestion)
  useLayoutEffect(() => {
    latestOpen.current = openQuestion
  })
  const onOpen = useCallback((x: Question) => latestOpen.current(x), [])

  // The filters as facets (Frequency, Difficulty, Score), each a set of buttons with
  // icons. `set` applies a change: on the list it narrows the list, on a question it narrows the
  // list being stepped through without leaving it.
  const tierFacet: Facet & { icon: ReactNode } = {
    key: 'tiers',
    multi: true,
    label: 'Frequency',
    icon: <Flame className="size-4" strokeWidth={1.75} />,
    selected: tiers,
    options: LIST_TIERS.map((t) => ({
      id: t.id,
      label: t.label,
      icon: <TierIcon tier={t.id} />,
    })),
  }
  const facets: (Facet & { icon: ReactNode })[] = [
    tierFacet,
    {
      key: 'difficulties',
      multi: true,
      label: 'Difficulty',
      icon: <ChartNoAxesColumnIncreasing className="size-4" strokeWidth={1.75} />,
      selected: difficulties,
      options: DIFFICULTIES.map((d) => ({
        id: d.id,
        label: d.label,
        icon: <DifficultyIcon level={d.id} />,
      })),
    },
    {
      key: 'scores',
      multi: true,
      label: 'Score',
      icon: <Gauge className="size-4" strokeWidth={1.75} />,
      selected: scores,
      options: SCORE_BANDS.map((b) => ({
        id: b.id,
        label: b.label,
        icon: <ScoreDot band={b.id} />,
      })),
    },
  ]
  // Options within a filter add up (Hard or Medium; Mastered and Weak), and filters narrow together.
  const toggleIn = (set: (patch: Partial<QuestionView>) => void, key: string, id: string) =>
    set({
      [key]: toggled(facets.find((f) => f.key === key)!.selected, id),
    } as Partial<QuestionView>)
  // A study-state toggle: `active` colors it when on; off, it's muted ink with a row hover.
  const stateButton = (on: boolean, active: string) =>
    cn(
      // In the group's 8px corner, 2px in from its edge: 6px (the Nesting Rule); 8px on a phone, where
      // the group has no padding
      'touch-target flex size-8 items-center justify-center rounded-md transition-colors hover:bg-row max-[700px]:rounded-lg',
      on ? active : 'text-ink hover:text-ink-strong',
    )
  const stateGroup =
    'flex items-stretch gap-0.5 rounded-lg border border-control-border bg-surface p-0.5 max-[700px]:p-0'
  // The study states as icons alone, empty until on, then filled in their color; each says what it
  // shows on hover and to screen readers. Crown, star, triangle, as on each question. `set` applies
  // a change: on the list it narrows the list, on a question the list being stepped through.
  const studyStates = (set: (patch: Partial<QuestionView>) => void) => (
    <div role="group" aria-label="Your tags" className={stateGroup}>
      {TAGS.map(({ id, label }) => {
        const on = tags.includes(id)
        const { icon: Icon, mark, hint } = TAG_UI[id]
        return (
          <Fragment key={id}>
            <Tooltip label={hint} id={`${hintId}-${id}`} side="bottom-start">
              <button
                type="button"
                aria-pressed={on}
                aria-label={label}
                aria-describedby={`${hintId}-${id}`}
                onClick={() => set({ tags: toggled(tags, id) })}
                className={stateButton(on, mark)}
              >
                <Icon aria-hidden="true" className="size-[18px]" strokeWidth={1.75} />
              </button>
            </Tooltip>
            {id === 'mastered' && (
              <Tooltip label="Your saved questions" id={`${hintId}-starred`} side="bottom-start">
                <button
                  type="button"
                  aria-pressed={starredOnly}
                  aria-label="Starred"
                  aria-describedby={`${hintId}-starred`}
                  onClick={() => set({ starred: !starredOnly })}
                  className={stateButton(starredOnly, '')}
                >
                  <StarIcon className="star-fill size-[18px]" />
                </button>
              </Tooltip>
            )}
          </Fragment>
        )
      })}
    </div>
  )
  // The question page's Filters panel: the facets, then the study states. Taking the filters off is
  // the panel's "Show all" button.
  const allFilters = (set: (patch: Partial<QuestionView>) => void) => (
    <FilterButtons facets={facets} onToggle={(key, id) => toggleIn(set, key, id)}>
      {studyStates(set)}
    </FilterButtons>
  )

  // The filters behind the open question's list, for its "Browsing" line, each removable there.
  const browsingFor = (set: (patch: Partial<QuestionView>) => void): Browsing => ({
    scope: chapter ?? ALL,
    filters: [
      ...(view.concept && Object.hasOwn(CONCEPTS, view.concept)
        ? [
            {
              key: 'concept',
              label: `Testing: ${CONCEPTS[view.concept].title}`,
              icon: <Goal className="size-3.5" strokeWidth={2} />,
              remove: () => set({ concept: null }),
            },
          ]
        : []),
      ...(q ? [{ key: 'q', label: `“${query.trim()}”`, remove: () => set({ q: '' }) }] : []),
      ...LIST_TIERS.filter((t) => tiers.includes(t.id)).map((t) => ({
        key: `tier-${t.id}`,
        label: t.label,
        icon: <TierIcon tier={t.id} />,
        remove: () => set({ tiers: tiers.filter((x) => x !== t.id) }),
      })),
      ...DIFFICULTIES.filter((d) => difficulties.includes(d.id)).map((d) => ({
        key: d.id,
        label: d.label,
        icon: <DifficultyIcon level={d.id} />,
        remove: () => set({ difficulties: difficulties.filter((x) => x !== d.id) }),
      })),
      ...SCORE_BANDS.filter((b) => scores.includes(b.id)).map((b) => ({
        key: `score-${b.id}`,
        label: b.id === 'none' ? b.label : `Score ${b.label}`,
        icon: <ScoreDot band={b.id} />,
        remove: () => set({ scores: scores.filter((x) => x !== b.id) }),
      })),
      ...TAGS.filter((t) => tags.includes(t.id)).map((t) => ({
        key: `tag-${t.id}`,
        label: t.label,
        icon: <TagIcon tag={t.id} on />,
        remove: () => set({ tags: tags.filter((x) => x !== t.id) }),
      })),
      ...(starredOnly
        ? [
            {
              key: 'starred',
              label: 'Starred',
              icon: (
                <StarIcon
                  className="size-3.5 shrink-0 fill-mark-star-fill text-mark-star"
                  strokeWidth={2}
                />
              ),
              remove: () => set({ starred: false }),
            },
          ]
        : []),
    ],
    controls: allFilters(set),
  })

  // Starred questions as a sealed drill, returning to this list.
  const starredSet = starredOnly
    ? drillSetQuestions(role, { kind: 'starred' }, progress.starred)
    : []
  const drillStarred = () =>
    navigate(
      drillSetUrl(
        { kind: 'starred' },
        starredSet[0].number,
        questionsUrl({ ...view, topic: urlTopic }),
      ),
    )

  // A sealed drill's run: its set as it was when the drill started, kept for the drill (lib/run),
  // so answering a question never rebuilds the set. drill=1 starts a drill afresh.
  const fresh = params.get('drill') === '1'
  const sealedKey = open && view.from && view.drillSet ? runKey(view) : null
  const run = useMemo(
    () =>
      open && view.drillSet && sealedKey
        ? runFor(
            sealedKey,
            drillSetQuestions(role, view.drillSet, progress.starred),
            progress.drills,
            open.number,
            fresh,
          )
        : null,
    // eslint-disable-next-line react-hooks/exhaustive-deps -- frozen: only a new drill or question rebuilds it
    [sealedKey, open?.number, fresh, role],
  )

  // From All questions, the topic as filtered when the question opened, frozen while questions are
  // open: drilling or starring under a filter (say Shaky) doesn't reshuffle Previous and Next. A new
  // filter, sort or topic rebuilds it.
  const browseParams = new URLSearchParams(params)
  browseParams.delete('drill')
  const browseKey = browseParams.toString()
  const browsed = useMemo(
    () => (open ? chapters.flatMap((c) => order(listFor(c))) : []),
    // Frozen: only a new list rebuilds it. `own`: an own question edited while open is a new
    // object, so the list takes the new one.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [!!open, browseKey, role, own],
  )

  // A sealed drill (opened from somewhere, `from`): just its set, in the order it started in,
  // whatever filters the address carries.
  const sealedList = run?.numbers
    .map((n) => questionByNumber(n) ?? own.find((x) => x.number === n))
    .filter((x) => !!x)
  if (open && run && view.from && view.drillSet && sealedList?.includes(open)) {
    const stay = historyState()
    const step = (i: number) => {
      navigate(questionsUrl(view, sealedList[i].number), { replace: true, state: stay })
      window.scrollTo(0, 0)
    }
    return (
      <QuestionDetail
        autoDrill={params.get('drill') === '1'}
        list={sealedList}
        index={sealedList.indexOf(open)}
        sealed={{
          name: sealedName(view.drillSet),
          back: placeLabel(view.from),
          run,
          onBack: () => navigate(view.from!),
          onFinish: () => {
            clearRun(runKey(view))
            navigate(view.from!)
          },
        }}
        chapterOf={(x) => topicOf(x) ?? MINE}
        onGo={step}
        onOpenLesson={onOpenLesson}
      />
    )
  }

  if (open) {
    // From All questions, Previous and Next walk the topic as filtered when the question opened
    // (`browsed`), so they keep their place even when a question stops matching.
    // From a study set, they walk the set in its order (unless the question has left it).
    const set =
      view.set && Object.hasOwn(progress.sets, view.set) ? progress.sets[view.set] : undefined
    const inSet = set ? questionsByIds(set.items) : []
    const fromSet = inSet.some((x) => x.id === open.id)
    const fromMine = !fromSet && mineView
    const listed = fromSet ? inSet : fromMine ? own : browsed
    // A link whose topic isn't the question's own (a weak spot's concept spans topics) still opens it.
    const list = listed.includes(open) ? listed : [open, ...listed]
    const go = (x: Question, patch: Partial<QuestionView> = {}, keepState = true) => {
      const where = fromSet
        ? { set: view.set }
        : fromMine
          ? { mine: true, set: null }
          : { topic: urlTopic, set: null }
      navigate(questionsUrl({ ...view, ...where, ...patch }, x.number), {
        replace: true,
        state: keepState ? historyState() : null,
      })
      window.scrollTo(0, 0)
    }
    return (
      <QuestionDetail
        autoDrill={params.get('drill') === '1'}
        list={list}
        index={list.indexOf(open)}
        bank={{
          browsing:
            set && fromSet
              ? { scope: `Set: ${set.name}`, filters: [] }
              : fromMine
                ? { scope: MINE, filters: [] }
                : browsingFor((patch) => go(open, patch, false)),
          topic: fromMine ? MINE : set && fromSet ? set.name : (chapter ?? ALL),
          listFor,
          // Switching topic or showing all changes the list, so Back goes to that list, not the old one.
          onSwitch: (t, x) => go(x, { topic: t, mine: false, set: null }, false),
          onShowAll: narrowed && !fromSet && !fromMine ? () => go(open, cleared, false) : undefined,
          onBack: () =>
            historyState()?.fromList
              ? window.history.back()
              : navigate(
                  fromMine
                    ? mineUrl
                    : questionsUrl({
                        ...view,
                        ...(fromSet ? {} : { topic: urlTopic }),
                        set: fromSet ? view.set : null,
                      }),
                ),
          onTopic: () => {
            const topic = topicOf(open)
            navigate(topic ? questionsUrl({ ...EMPTY_VIEW, topic }) : mineUrl)
          },
        }}
        chapterOf={(x) => (fromMine ? MINE : (topicOf(x) ?? MINE))}
        onGo={(index) => go(list[index])}
        onOpenLesson={onOpenLesson}
      />
    )
  }

  // An empty starred or tagged view says so when nothing is starred or tagged yet; otherwise it's
  // the filters (topic, search, the rest) that emptied it: an icon and the way out.
  const emptyHint =
    starredOnly && Object.keys(progress.starred).length === 0
      ? 'No starred questions yet.'
      : tags.length > 0 && !Object.values(progress.tags).some((t) => tags.includes(t))
        ? `No questions marked ${TAGS.filter((t) => tags.includes(t.id))
            .map((t) => t.label)
            .join(' or ')} yet.`
        : null
  const hasFilters = browsingFor(update).filters.some((f) => f.key !== 'q')
  const empty = (
    <div className="mx-auto mt-12 flex flex-col items-center gap-4 text-center">
      {emptyHint ? (
        <p className="text-[13.5px] leading-normal text-card-body">{emptyHint}</p>
      ) : (
        <>
          <SearchX aria-hidden="true" className="size-8 text-icon-muted" strokeWidth={1.5} />
          <p className="sr-only">No matching questions</p>
        </>
      )}
      <button
        type="button"
        // Clearing the filters keeps the search, as the list's own Clear does
        onClick={hasFilters ? () => update({ ...cleared, q: query }) : clear}
        className={cn(secondaryButton, 'min-h-11 px-4')}
      >
        Clear filters
      </button>
    </div>
  )

  // The title, the role, and the view tabs, over every view (the Sets tab's too).
  const top = (
    <>
      {/* The title and the role everything here is tailored to */}
      <div className="question-bank-header flex flex-wrap items-center justify-between gap-x-6 gap-y-2">
        <h1 className="flex items-center gap-3 text-[28px] leading-9 font-semibold tracking-[-0.035em] text-ink-strong">
          <LibraryBig className="size-[25px] shrink-0 text-brand" strokeWidth={1.75} />
          Questions
        </h1>
        <RolePicker />
      </div>
      {/* Every question, with topics and filters; their own questions, their sets, the Paper LBO
          practice tool and Brain Teasers. On phones the long names go by short ones so the five
          fit on one line. */}
      <div className="mt-8 border-b border-card-border max-[700px]:mt-4">
        <div
          ref={viewTabs}
          role="tablist"
          aria-label="Questions"
          {...rovingTabs}
          className="slide-indicator slide-underline flex flex-wrap gap-x-6 max-[700px]:gap-x-4 max-[360px]:gap-x-1 max-[360px]:[&>button]:text-[13px]"
        >
          {[
            {
              label: 'All questions',
              short: 'All',
              on: tab === 'all',
              url: questionsUrl({
                ...view,
                teasers: null,
                mine: false,
                topic: urlTopic,
                page: 1,
                set: null,
              }),
            },
            { label: MINE, short: 'Mine', on: tab === 'mine', url: mineUrl },
            {
              label: 'Sets',
              on: tab === 'sets',
              url: questionsUrl({ ...EMPTY_VIEW, set: '' }),
            },
            { label: 'Paper LBO', short: 'LBO', on: tab === 'lbo', url: PAGE_PATH['paper-lbo'] },
            {
              label: 'Brain Teasers',
              short: 'Teasers',
              on: tab === 'teasers',
              url: questionsUrl({ ...EMPTY_VIEW, teasers: {} }),
            },
          ].map((t) => (
            <button
              key={t.label}
              type="button"
              role="tab"
              aria-selected={t.on}
              tabIndex={t.on ? 0 : -1}
              // On a set or a game, its tab goes back to the tab's start
              onClick={() => navigate(t.url)}
              className={viewTab(t.on)}
            >
              {t.short ? (
                <>
                  <span className="max-[480px]:sr-only">{t.label}</span>
                  <span aria-hidden="true" className="min-[481px]:hidden">
                    {t.short}
                  </span>
                </>
              ) : (
                t.label
              )}
            </button>
          ))}
        </div>
      </div>
    </>
  )

  if (lbo)
    return (
      <div className="question-bank mx-auto w-full max-w-[1120px] pt-[47px] pb-4">
        {top}
        <div className="enter-fade mt-5">
          <PaperLbo />
        </div>
      </div>
    )

  if (teasers)
    return (
      <div className="question-bank mx-auto max-w-[1120px] pt-[47px] pb-16">
        {top}
        <div className="mt-6">
          <Suspense fallback={null}>
            <BrainTeasers
              role={role}
              view={view.teasers!}
              onView={(v) => navigate(questionsUrl({ ...EMPTY_VIEW, teasers: v }))}
            />
          </Suspense>
        </div>
      </div>
    )

  // An empty list (StudySets, below) fills the page under the tabs and sits in the middle of it
  const emptyFills =
    'has-[>[data-empty]]:flex has-[>[data-empty]]:min-h-[calc(100dvh-var(--app-nav-height,0px))] has-[>[data-empty]]:flex-col'
  if (view.set != null)
    return (
      <div className={cn('question-bank mx-auto max-w-[1120px] pt-[47px] pb-16', emptyFills)}>
        {top}
        <StudySets setId={view.set} />
      </div>
    )

  // My questions: their own, with the one way to add more.
  const addButton = (className: string) => (
    <button
      type="button"
      onClick={() => setAdding(true)}
      className={cn(primaryButton, 'min-h-11 shrink-0', className)}
    >
      <Plus aria-hidden="true" className="size-4 shrink-0" strokeWidth={2} />
      Add question
    </button>
  )
  if (mineView)
    return (
      <div className={cn('question-bank mx-auto max-w-[1120px] pt-[47px] pb-16', emptyFills)}>
        {top}
        {own.length === 0 ? (
          <EmptyList
            icon={FilePlus2}
            title="No questions of your own yet"
            action={addButton('px-5 text-[14px]')}
          />
        ) : (
          <div className="enter-fade">
            <div className="mt-5 flex justify-end">{addButton('px-4 text-[13.5px]')}</div>
            <YourList
              label={MINE}
              role={role}
              questions={own}
              quickId={quickId}
              onQuickToggle={setQuickId}
              onOpen={openQuestion}
            />
          </div>
        )}
        {adding && <MyQuestionDialog onClose={() => setAdding(false)} />}
      </div>
    )

  return (
    <div className="question-bank mx-auto max-w-[1120px] pt-[47px] pb-16">
      {top}
      {/* What this view holds fades in when it replaces another tab's; filtering and paging within it
          don't replay it. */}
      <div className="enter-fade">
        <div className="question-topics mt-5 max-[700px]:mt-4">
          {
            // All, then every topic, with how many of its questions the filters and search leave
            <ChapterTabs
              value={chapter}
              onChange={setChapter}
              order={byRole}
              count={(c) => listFor(c).length}
              all={{
                label: 'All',
                count: byRole.reduce((n, c) => n + listFor(c).length, 0),
                onSelect: () => update({ topic: 'all' }),
              }}
            />
          }
        </div>

        {/* Search, the study states, then one Filters menu; what's on shows after it as removable
          glyphs, so nothing before them moves when a filter is turned on. The menu's items flow as
          the toolbar's own items, so Filters keeps its place on the study states' line. Search
          gives up width (to 200px) before anything wraps. Drill Starred waits at the right end of
          the row, so the list below never jumps. On phones the menu opens from the toolbar's left
          edge, wherever Filters lands, so it stays on screen. */}
        <div className="question-toolbar mt-4 flex flex-wrap items-center gap-2 pb-4 max-[700px]:relative max-[700px]:mt-3 max-[700px]:gap-1.5 max-[700px]:pb-3 max-[700px]:[&_.relative:has(>[data-level=root])]:static [&>[data-filter-menu]]:contents min-[701px]:[&>label]:max-w-[340px] min-[701px]:[&>label]:flex-[1_1_200px]">
          <ListSearch value={query} onChange={setQuery} label="Search all questions" />
          {studyStates(update)}
          <FilterMenu
            facets={facets}
            sort={{
              options: SORTS,
              value: sort,
              onChange: (id) => update({ sort: id as SortId }),
            }}
            chips={[
              // The search box shows its own query, and the pressed study-state buttons their own.
              ...browsingFor(update).filters.filter(
                (f) => f.key !== 'q' && f.key !== 'starred' && !f.key.startsWith('tag-'),
              ),
              ...(sort !== 'number'
                ? [
                    {
                      key: 'sort',
                      label: SORTS.find((o) => o.id === sort)!.label,
                      icon: <ArrowDownUp className="size-3.5" strokeWidth={2} />,
                      remove: () => update({ sort: 'number' }),
                    },
                  ]
                : []),
            ]}
            onToggle={(key, id) => toggleIn(update, key, id)}
            onClear={() => update({ ...cleared, q: query, sort: 'number' })}
          />
          {starredSet.length > 0 && (
            <button
              type="button"
              onClick={drillStarred}
              className={cn(secondaryButton, 'ml-auto min-h-[38px]')}
            >
              Drill Starred
            </button>
          )}
        </div>

        <div ref={topRef} className="scroll-mt-4" />
        {
          <>
            {groups.length === 0
              ? empty
              : pageGroups.map((g) => (
                  <section
                    key={g.chapter}
                    aria-label={g.chapter}
                    className={cn('mt-5', headed(g.chapter) && 'mt-8')}
                  >
                    {headed(g.chapter) && (
                      <div className="mb-2.5 flex items-baseline justify-between gap-4">
                        <h2 className="text-[15px] font-semibold text-ink-strong">{g.chapter}</h2>
                        <span className="text-[13px] text-card-body tabular-nums">
                          {g.total}
                          <span className="sr-only">
                            {' '}
                            {g.total === 1 ? 'question' : 'questions'}
                          </span>
                        </span>
                      </div>
                    )}
                    <ul className="question-list">
                      {g.questions.map(
                        (x) =>
                          isDrawn(x.id, nth++) && (
                            <QuestionRow
                              key={x.id}
                              question={x}
                              tier={tierOf(role, x)}
                              notAsked={
                                showOutside && !isOwn(x) && tierOf(role, x) === 'other'
                                  ? notAsked
                                  : undefined
                              }
                              starred={!!progress.starred[x.id]}
                              tag={progress.tags[x.id]}
                              drill={progress.drills[x.id]}
                              note={progress.notes[x.id]}
                              quickOpen={quickId === x.id}
                              onQuickToggle={setQuickId}
                              onOpen={onOpen}
                            />
                          ),
                      )}
                    </ul>
                  </section>
                ))}
          </>
        }

        {/* Questions never asked for the role: hidden, one click from showing, tagged when shown. The
          eye and how many; the whole sentence is its tooltip and name. */}
        {(hidden > 0 || showOutside) && (
          <div className="mt-6">
            <Tooltip label={outsideLabel} side="top-start" wrap>
              <button
                type="button"
                aria-label={outsideLabel}
                onClick={() => update({ outside: !showOutside })}
                className="touch-target flex min-h-11 items-center gap-1.5 rounded-lg px-2 text-[13px] text-muted tabular-nums transition-colors hover:text-ink-strong"
              >
                {showOutside ? (
                  <Eye aria-hidden="true" className="size-4" strokeWidth={2} />
                ) : (
                  <EyeOff aria-hidden="true" className="size-4" strokeWidth={2} />
                )}
                {outside > 0 && outside}
              </button>
            </Tooltip>
          </div>
        )}

        {total > 0 && (
          <Pager
            page={page}
            pageCount={pageCount}
            pageSize={pageSize}
            total={total}
            onPage={goTo}
            onPageSize={(size) => {
              setPageSize(size)
              savePageSize(size)
              update({})
            }}
          />
        )}
      </div>
    </div>
  )
}

const PAGE_SIZES = [50, 100, 150, 250, 500]
// More rows than a window shows: a row is at least 97px tall, and no window is taller than its
// screen (asking for the window's own height would lay the page out again at every step).
const screenRows = () => Math.ceil(window.screen.height / 100) || 10
const PAGE_SIZE_KEY = 'question-page-size'

// The chosen page size is a per-browser convenience, so it's remembered across visits.
function loadPageSize() {
  try {
    const saved = Number(localStorage.getItem(PAGE_SIZE_KEY))
    return PAGE_SIZES.includes(saved) ? saved : PAGE_SIZES[0]
  } catch {
    return PAGE_SIZES[0]
  }
}

function savePageSize(size: number) {
  try {
    localStorage.setItem(PAGE_SIZE_KEY, String(size))
  } catch {
    // Storage can be blocked; the size still applies for this visit.
  }
}

// Page numbers near the current page, plus the first and last, with gaps between.
function pageNumbers(page: number, count: number): (number | 'gap')[] {
  const near = new Set([1, count, page - 1, page, page + 1].filter((n) => n >= 1 && n <= count))
  const sorted = [...near].sort((a, b) => a - b)
  return sorted.flatMap((n, i) => (i > 0 && n - sorted[i - 1] > 1 ? ['gap' as const, n] : [n]))
}

function Pager({
  page,
  pageCount,
  pageSize,
  total,
  onPage,
  onPageSize,
}: {
  page: number
  pageCount: number
  pageSize: number
  total: number
  onPage: (page: number) => void
  onPageSize: (size: number) => void
}) {
  const from = (page - 1) * pageSize + 1
  const to = Math.min(page * pageSize, total)
  const arrow =
    'touch-target flex size-8 items-center justify-center rounded-md text-ink transition-colors hover:bg-row disabled:pointer-events-none disabled:text-icon-faint'
  return (
    <nav
      aria-label="Pages"
      className="mt-6 flex flex-wrap items-center justify-between gap-3 text-[13px] text-card-body"
    >
      <select
        aria-label="Questions per page"
        value={pageSize}
        onChange={(e) => onPageSize(Number(e.target.value))}
        className="h-8 rounded-lg border border-control-border bg-surface px-2 text-ink max-[900px]:h-11"
      >
        {PAGE_SIZES.map((n) => (
          <option key={n} value={n}>
            {n}
          </option>
        ))}
      </select>
      <span>
        {from.toLocaleString()}–{to.toLocaleString()} of {total.toLocaleString()}
      </span>
      {pageCount > 1 && (
        <div className="flex items-center gap-0.5">
          <button
            type="button"
            aria-label="Previous page"
            disabled={page === 1}
            onClick={() => onPage(page - 1)}
            className={arrow}
          >
            <ChevronLeft className="size-4" strokeWidth={2} />
          </button>
          {pageNumbers(page, pageCount).map((n, i) =>
            n === 'gap' ? (
              <span key={`gap${i}`} className="px-1 text-muted">
                …
              </span>
            ) : (
              <button
                key={n}
                type="button"
                aria-label={`Page ${n}`}
                aria-current={n === page ? 'page' : undefined}
                onClick={() => onPage(n)}
                className={cn(
                  'touch-target h-8 min-w-8 rounded-md px-2 transition-colors',
                  n === page ? 'bg-tab font-medium text-ink-strong' : 'text-ink hover:bg-row',
                )}
              >
                {n}
              </button>
            ),
          )}
          <button
            type="button"
            aria-label="Next page"
            disabled={page === pageCount}
            onClick={() => onPage(page + 1)}
            className={arrow}
          >
            <ChevronRight className="size-4" strokeWidth={2} />
          </button>
        </div>
      )}
    </nav>
  )
}

const MINE = 'My questions'
const ALL = 'All topics'

// What a sealed drill's set is called, for its header and summary.
function sealedName(set: DrillSet) {
  switch (set.kind) {
    case 'core':
    case 'depth':
      return setName(set.topic, set.kind === 'core' ? 'always' : 'usually')
    case 'lesson':
      return findLesson(set.lesson)?.lesson.title ?? set.topic
    case 'starred':
      return 'Starred Questions'
    case 'story':
      return 'Your Story'
    case 'stories':
      return 'Behavioral Stories'
  }
}

// A list with nothing narrowed, for links that start fresh.
const EMPTY_VIEW: QuestionView = {
  yours: false,
  topic: null,
  tiers: [],
  q: '',
  difficulties: [],
  scores: [],
  tags: [],
  starred: false,
  concept: null,
  page: 1,
}

// A filter's options with one added or taken away.
const toggled = <T extends string>(options: T[], id: T) =>
  options.includes(id) ? options.filter((x) => x !== id) : [...options, id]
