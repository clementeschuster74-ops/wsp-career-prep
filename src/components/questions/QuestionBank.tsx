import {
  ArrowDownUp,
  ChartNoAxesColumnIncreasing,
  ChevronLeft,
  Flame,
  Gauge,
  ChevronRight,
  Goal,
  LibraryBig,
  Plus,
} from 'lucide-react'
import { useId, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from 'react'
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
import { primaryButton } from '@/components/shared/buttons'
import { FilterButtons, FilterMenu, type Facet } from '@/components/questions/FilterControls'
import { ListSearch } from '@/components/shared/ListSearch'
import { chaptersFor, type Chapter } from '@/data/curriculum'
import { CONCEPTS, conceptsOf } from '@/data/focus'
import { isOwn, ownQuestions, scoreBandOf, useProgress } from '@/data/progress'
import { LIST_TIERS, SCORE_BANDS, SORTS, TAGS, type SortId } from '@/data/questionMeta'
import {
  listQuestions,
  tierOf,
  topicQuestionsFor,
  yourList,
  type ListTopic as InfoListTopic,
} from '@/data/relevance'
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
import { PAGE_PATH, questionsUrl, readQuestionView, subpath, type QuestionView } from '@/lib/routes'
import { useIndicator } from '@/lib/motion'
import { cn, normalize, rovingTabs, viewTab } from '@/lib/utils'

type ListTopic = InfoListTopic<Question>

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
  // A bare /questions opens on your list (the questions that matter most for the role), and so
  // does list=yours, with its filters; a question opened from it keeps stepping through it.
  // Otherwise it's All questions.
  const yours =
    !lbo && !mineView && (open ? view.yours : view.yours || [...params.keys()].length === 0)
  const yoursUrl = questionsUrl({ ...EMPTY_VIEW, yours: true })
  // All questions shows one topic at a time (an old link's topic=all falls back to the default);
  // on your list a topic is a filter, null for every topic.
  const urlTopic = view.topic === 'all' ? null : view.topic
  const chapter: Chapter = urlTopic ?? (open && topicOf(open)) ?? 'Accounting'
  // Your list opens on the role's first topic; topic=all shows every topic.
  const fullList = useMemo(
    () =>
      yourList(role).map((t) => ({
        topic: t.topic,
        always: t.always.map((x) => questionById(x.id)),
        usually: t.usually.map((x) => questionById(x.id)),
      })),
    [role],
  )
  const listTopic: Chapter | null = !yours
    ? null
    : view.topic === 'all'
      ? null
      : (urlTopic ?? fullList[0]?.topic ?? null)
  // How your list's topic filter goes in the URL.
  const listTopicParam: Chapter | 'all' = listTopic ?? 'all'
  const query = view.q
  const tiers = view.tiers
  const difficulties = view.difficulties
  const scores = view.scores
  const tags = view.tags
  const starredOnly = view.starred
  const sort: SortId = view.sort ?? 'number'
  // The view tabs' underline slides to what's selected.
  const viewTabs = useIndicator<HTMLDivElement>(
    lbo ? 'lbo' : (view.set ?? (mineView ? 'mine' : yours)),
  )
  // Filter changes replace the history entry and go back to page 1.
  const update = (patch: Partial<QuestionView>) =>
    navigate(
      questionsUrl({ ...view, yours, topic: yours ? listTopicParam : chapter, page: 1, ...patch }),
      {
        replace: true,
      },
    )
  // Search looks through what you're on: your list (every topic of it, since people search when
  // they don't know where something lives), or on All questions the whole bank. Clearing it goes
  // back to the topic you were on, unless you picked another while searching.
  const searchedFrom = useRef<Chapter | 'all' | null>(null)
  const setQuery = (q: string) => {
    if (!yours) return update({ q })
    if (q && !query) searchedFrom.current = listTopicParam
    update({ q, topic: q ? 'all' : (searchedFrom.current ?? listTopicParam) })
    if (!q) searchedFrom.current = null
  }
  const setChapter = (topic: Chapter) => {
    searchedFrom.current = null
    update({ topic })
  }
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

  const chapters = [chapter]
  // A search looks in every topic (people often search because they don't know where something
  // lives): the current topic first, then the rest in their usual order. Otherwise, just this one.
  // Other topics follow in order of how much they matter for the role.
  const listChapters = q ? [chapter, ...byRole.filter((c) => c !== chapter)] : chapters
  // One list per topic, sorted across the whole topic rather than by section. Each view builds
  // only its own list (an open question builds its own below), so a keystroke filters just that.
  const groups =
    yours || open
      ? []
      : listChapters
          .map((c) => ({
            chapter: c,
            questions: order(topicQuestions(c).filter((x) => matches(x) && visible(x))),
          }))
          .filter((g) => g.questions.length > 0)
  const shown = groups.reduce((n, g) => n + g.questions.length, 0)
  // What these filters and this search would show if the questions outside the role weren't hidden.
  const hidden =
    yours || open || showOutside
      ? 0
      : listChapters.reduce(
          (n, c) => n + topicQuestions(c).filter((x) => matches(x) && !visible(x)).length,
          0,
        )

  // Your list: its topics (or the one picked), each always, then usually, filtered.
  const narrowList = (list: ListTopic[], keep: (x: Question) => boolean) =>
    list
      .map((t) => ({
        topic: t.topic,
        always: t.always.filter(keep),
        usually: t.usually.filter(keep),
      }))
      .filter((t) => listQuestions(t).length > 0)
  const inScope = fullList.filter((t) => !listTopic || t.topic === listTopic)
  const scopeQuestions = (keep: (x: Question) => boolean) => narrowList(inScope, keep)
  const shownList = yours && !open ? scopeQuestions(matches) : []
  // Your list as one list in the chosen sort.
  const sorted = (list: ListTopic[]) => order(list.flatMap(listQuestions))

  const yourQuestions = sorted(shownList)

  // Both views page through their list (your list as one list; All questions in order, then
  // regrouped, so a topic can run across two pages).
  const [pageSize, setPageSize] = useState(loadPageSize)
  const topRef = useRef<HTMLDivElement>(null)
  const total = yours ? yourQuestions.length : shown
  const pageCount = Math.max(1, Math.ceil(total / pageSize))
  const page = Math.min(view.page, pageCount)
  const goTo = (next: number) => {
    navigate(
      questionsUrl({
        ...view,
        ...(yours ? { yours: true, topic: listTopicParam } : { topic: chapter }),
        page: next,
      }),
      { replace: true },
    )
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
    // Opened from another topic's search results, it browses that topic (same search and filters).
    navigate(
      questionsUrl(
        mineView
          ? { ...EMPTY_VIEW, mine: true }
          : yours
            ? { ...view, yours: true, topic: listTopicParam }
            : { ...view, topic: topicOf(x) ?? null },
        x.number,
      ),
      { state: { fromList: true } },
    )
    window.scrollTo(0, 0)
  }

  // The filters as facets (Frequency, Difficulty, Score), each a set of buttons with
  // icons. `set` applies a change: on the list it narrows the list, on a question it narrows the
  // list being stepped through without leaving it.
  const tierFacet: Facet & { icon: ReactNode } = {
    key: 'tiers',
    multi: true,
    label: 'Frequency',
    icon: <Flame className="size-4" strokeWidth={1.75} />,
    selected: tiers,
    // Your list has no rarely asked rows, so the option is only offered on All questions.
    options: LIST_TIERS.filter((t) => !yours || t.id !== 'sometimes').map((t) => ({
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
  // The tags are the list's toolbar; the question page's Filters panel offers them as a facet.
  const tagFacet: Facet = {
    key: 'tags',
    multi: true,
    label: 'Your tags',
    selected: tags,
    options: TAGS.map((t) => ({
      id: t.id,
      label: t.label,
      icon: <TagIcon tag={t.id} on={tags.includes(t.id)} />,
    })),
  }
  const on =
    tiers.length + difficulties.length + scores.length + tags.length + (starredOnly ? 1 : 0)
  // Options within a filter add up (Hard or Medium; Mastered and Weak), and filters narrow together.
  const toggleIn = (set: (patch: Partial<QuestionView>) => void, key: string, id: string) =>
    set({
      [key]: toggled([...facets, tagFacet].find((f) => f.key === key)!.selected, id),
    } as Partial<QuestionView>)
  const clearButtons = (set: (patch: Partial<QuestionView>) => void) =>
    set({ tiers: [], difficulties: [], scores: [], tags: [], starred: false })
  const filterButtons = (set: (patch: Partial<QuestionView>) => void) => (
    <FilterButtons
      facets={[...facets, tagFacet]}
      starred={starredOnly}
      onToggle={(key, id) => toggleIn(set, key, id)}
      onStarred={() => set({ starred: !starredOnly })}
    />
  )
  // The question page's Filters menu: the same buttons, and Clear all.
  const allFilters = (set: (patch: Partial<QuestionView>) => void) => (
    <div className="space-y-3">
      {filterButtons(set)}
      {on > 0 && (
        <button
          type="button"
          onClick={() => clearButtons(set)}
          className="text-[12px] text-muted underline-offset-2 hover:text-ink-strong hover:underline"
        >
          Clear all
        </button>
      )}
    </div>
  )

  // The filters behind the open question's list, for its "Browsing" line, each removable there.
  const scope = yours ? (listTopic ? `Your list: ${listTopic}` : 'Your list') : chapter
  const browsingFor = (set: (patch: Partial<QuestionView>) => void): Browsing => ({
    scope,
    filters: [
      ...(view.concept && CONCEPTS[view.concept]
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
              icon: <StarIcon className="size-3.5 shrink-0 text-star" strokeWidth={2} />,
              remove: () => set({ starred: false }),
            },
          ]
        : []),
    ],
    controls: allFilters(set),
  })

  const listFor = (t: Chapter) => topicQuestions(t).filter((x) => matches(x) && visible(x))

  if (open) {
    // From your list, Previous and Next walk your list as filtered (unless the question has left
    // it, say after a role change). Either way the open question stays in its own list, even if it
    // no longer matches (say it was unstarred while browsing starred ones), so they keep their
    // place.
    // From a study set, they walk the set in its order (unless the question has left it).
    const set = view.set ? progress.sets[view.set] : undefined
    const inSet = set ? questionsByIds(set.items) : []
    const fromSet = inSet.some((x) => x.id === open.id)
    const keep = (x: Question) => x.id === open.id || (matches(x) && visible(x))
    const mine = sorted(scopeQuestions(keep))
    const fromYours = yours && mine.some((x) => x.id === open.id)
    const fromMine = !fromSet && mineView
    const list = fromSet
      ? inSet
      : fromMine
        ? own
        : fromYours
          ? mine
          : chapters.flatMap((c) => order(topicQuestions(c).filter(keep)))
    const go = (x: Question, patch: Partial<QuestionView> = {}, keepState = true) => {
      const where = fromSet
        ? { set: view.set }
        : fromMine
          ? { mine: true, set: null }
          : fromYours
            ? { yours: true, topic: listTopicParam, set: null }
            : { yours: false, topic: chapter, set: null }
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
        browsing={
          set && fromSet
            ? { scope: `Set: ${set.name}`, filters: [] }
            : fromMine
              ? { scope: MINE, filters: [] }
              : browsingFor((patch) => go(open, patch, false))
        }
        topic={fromMine ? MINE : chapter}
        listFor={listFor}
        // Switching topic or showing all changes the list, so Back goes to that list, not the old one.
        onSwitch={(t, x) => go(x, { topic: t, yours: false, mine: false, set: null }, false)}
        onShowAll={narrowed && !fromSet && !fromMine ? () => go(open, cleared, false) : undefined}
        chapterOf={(x) => (fromMine ? MINE : (topicOf(x) ?? MINE))}
        onGo={(index) => go(list[index])}
        onBack={() =>
          historyState()?.fromList
            ? window.history.back()
            : navigate(
                fromMine
                  ? mineUrl
                  : questionsUrl({
                      ...view,
                      ...(fromSet
                        ? {}
                        : fromYours
                          ? { topic: listTopicParam }
                          : { topic: chapter }),
                      set: fromSet ? view.set : null,
                    }),
              )
        }
        onTopic={() => {
          const topic = topicOf(open)
          navigate(topic ? questionsUrl({ ...EMPTY_VIEW, topic }) : mineUrl)
        }}
        onOpenLesson={onOpenLesson}
      />
    )
  }

  // An empty starred or tagged view explains how to fill it when nothing is starred or tagged
  // yet; otherwise it's the filters (topic, search, the rest) that emptied it.
  const emptyHint =
    starredOnly && Object.keys(progress.starred).length === 0
      ? 'No starred questions yet. Star a question to save it here.'
      : tags.length > 0 && !Object.values(progress.tags).some((t) => tags.includes(t))
        ? `No questions marked ${TAGS.filter((t) => tags.includes(t.id))
            .map((t) => t.label)
            .join(' or ')} yet. Mark one from its row in the list.`
        : null
  // Otherwise it names what emptied it: the list, the search and every filter on. A search of
  // all questions looks in every topic.
  const filterLabels = browsingFor(update)
    .filters.filter((f) => f.key !== 'q')
    .map((f) => f.label)
  const where = yours
    ? listTopic
      ? ` on your list in ${listTopic}`
      : ' on your list'
    : q
      ? ''
      : ` in ${chapter}`
  const matched = [
    q && `“${query.trim()}”`,
    filterLabels.length > 0 && `these filters: ${filterLabels.join(', ')}`,
  ]
    .filter(Boolean)
    .join(' with ')
  const linkButton = 'font-medium text-ink-strong underline underline-offset-2'
  const empty = (
    <p className="mx-auto mt-12 max-w-md text-center text-[13.5px] leading-normal text-card-body">
      {emptyHint ?? `No questions${where} match ${matched || 'these filters'}.`}{' '}
      {yours && q && (
        <button
          type="button"
          onClick={() =>
            navigate(questionsUrl({ ...EMPTY_VIEW, q: query, topic: chapter }), { replace: true })
          }
          className={linkButton}
        >
          Search all questions
        </button>
      )}
      {yours && q && filterLabels.length > 0 && ' · '}
      {(filterLabels.length > 0 || !(yours && q)) && (
        <button
          type="button"
          // Clearing the filters keeps the search, as the list's own Clear does
          onClick={filterLabels.length > 0 ? () => update({ ...cleared, q: query }) : clear}
          className={linkButton}
        >
          Clear filters
        </button>
      )}
    </p>
  )
  // A study-state toggle: `active` colors it when on; off, it's muted ink with a row hover.
  const stateButton = (on: boolean, active: string) =>
    cn(
      'touch-target flex min-h-[30px] items-center gap-1.5 rounded-md px-2.5 text-[12.5px] font-medium whitespace-nowrap transition-colors max-[700px]:px-2',
      on ? active : 'text-ink hover:bg-row hover:text-ink-strong',
    )
  const stateGroup =
    'flex items-stretch gap-0.5 rounded-lg border border-control-border bg-surface p-[3px] max-[700px]:p-0'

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
      {/* Your list first; everything, with topics and filters, behind it; then their own
          questions, their sets, and the Paper LBO practice tool. On phones All questions and My
          questions go by short names so the five fit on one line. */}
      <div className="mt-8 border-b border-card-border max-[700px]:mt-4">
        <div
          ref={viewTabs}
          role="tablist"
          aria-label="Questions"
          {...rovingTabs}
          className="slide-indicator slide-underline flex flex-wrap gap-x-6 max-[360px]:gap-x-2 max-[360px]:[&>button]:text-[13px]"
        >
          {[
            { label: 'Your list', on: yours, url: yoursUrl },
            {
              label: 'All questions',
              short: 'All',
              on: !lbo && !yours && !mineView && view.set == null,
              url: questionsUrl({
                ...view,
                yours: false,
                mine: false,
                topic: chapter,
                page: 1,
                set: null,
              }),
            },
            { label: MINE, short: 'Mine', on: mineView, url: mineUrl },
            { label: 'Sets', on: view.set != null, url: questionsUrl({ ...EMPTY_VIEW, set: '' }) },
            { label: 'Paper LBO', on: lbo, url: PAGE_PATH['paper-lbo'] },
          ].map((t) => (
            <button
              key={t.label}
              type="button"
              role="tab"
              aria-selected={t.on}
              tabIndex={t.on ? 0 : -1}
              // On a set, Sets goes back to the list of sets
              onClick={() => (!t.on || view.set) && navigate(t.url)}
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
      <div className="question-bank mx-auto w-full max-w-[1120px] pt-[47px] pb-16">
        {top}
        <div className="mt-6">
          <PaperLbo />
        </div>
      </div>
    )

  if (view.set != null)
    return (
      <div className="question-bank mx-auto max-w-[1120px] pt-[47px] pb-16">
        {top}
        <StudySets setId={view.set} />
      </div>
    )

  // My questions: their own, with the one way to add more (and what they're for, before any).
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
      <div className="question-bank mx-auto max-w-[1120px] pt-[47px] pb-16">
        {top}
        {own.length === 0 ? (
          <EmptyList title="No questions of your own yet" action={addButton('px-5 text-[14px]')}>
            Add ones from your interviews or notes. They work like the bank’s: reveal the answer,
            drill it with the Coach, mark it and leave notes.
          </EmptyList>
        ) : (
          <>
            <div className="mt-5 flex items-center justify-between gap-4">
              <p className="text-[13px] text-card-body">
                {own.length} {own.length === 1 ? 'question' : 'questions'}, private to you
              </p>
              {addButton('px-4 text-[13.5px]')}
            </div>
            <YourList
              label={MINE}
              role={role}
              questions={own}
              quickId={quickId}
              onQuickToggle={setQuickId}
              onOpen={openQuestion}
            />
          </>
        )}
        {adding && <MyQuestionDialog onClose={() => setAdding(false)} />}
      </div>
    )

  return (
    <div className="question-bank mx-auto max-w-[1120px] pt-[47px] pb-16">
      {top}
      <div className="question-topics mt-5 max-[700px]:mt-4">
        {yours ? (
          // Your list's topics, with how many questions each has on it; the first topic by default
          <ChapterTabs
            value={listTopic}
            onChange={setChapter}
            order={fullList.map((t) => t.topic)}
            all={{
              label: 'All topics',
              count: listSize(narrowList(fullList, matches)),
              onSelect: () => update({ topic: 'all' }),
            }}
            count={(c) =>
              listSize(
                narrowList(
                  fullList.filter((t) => t.topic === c),
                  matches,
                ),
              )
            }
          />
        ) : (
          // Every topic, with how many of its questions the filters and search leave
          <ChapterTabs
            value={chapter}
            onChange={setChapter}
            order={byRole}
            count={(c) => topicQuestions(c).filter((x) => matches(x) && visible(x)).length}
          />
        )}
      </div>

      {/* Search, the study states, then one Filters menu; what's on shows after it as removable
          chips, so nothing before them moves when a filter is turned on. The menu's chips flow as
          the toolbar's own items, so Filters keeps its place on the study states' line. Search
          gives up width (to 200px) before anything wraps. On phones the menu opens from the
          toolbar's left edge, wherever Filters lands, so it stays on screen. */}
      <div className="question-toolbar mt-4 flex flex-wrap items-center gap-2 pb-4 max-[700px]:relative max-[700px]:mt-3 max-[700px]:gap-1.5 max-[700px]:pb-3 max-[700px]:[&_.relative:has(>[data-level=root])]:static [&>:last-child]:contents min-[701px]:[&>label]:max-w-[340px] min-[701px]:[&>label]:flex-[1_1_200px]">
        <ListSearch
          value={query}
          onChange={setQuery}
          label={yours ? 'Search your list' : 'Search all questions'}
        />
        <div role="group" aria-label="Your tags" className="flex gap-2 max-[700px]:gap-1.5">
          {TAGS.map(({ id, label }) => {
            const on = tags.includes(id)
            const { icon: Icon, color, filled, tint, hint } = TAG_UI[id]
            return (
              <div key={id} className={stateGroup}>
                <Tooltip label={hint} id={`${hintId}-${id}`} side="bottom-start">
                  <button
                    type="button"
                    aria-pressed={on}
                    aria-describedby={`${hintId}-${id}`}
                    onClick={() => update({ tags: toggled(tags, id) })}
                    className={stateButton(on, cn(color, tint, filled && '[&>svg]:fill-current'))}
                  >
                    <Icon aria-hidden="true" className="size-3.5" strokeWidth={1.75} />
                    {label}
                  </button>
                </Tooltip>
              </div>
            )
          })}
          <div className={stateGroup}>
            <Tooltip label="Your saved questions" id={`${hintId}-starred`} side="bottom-end">
              <button
                type="button"
                aria-pressed={starredOnly}
                aria-describedby={`${hintId}-starred`}
                onClick={() => update({ starred: !starredOnly })}
                className={stateButton(starredOnly, 'bg-star/10 text-star')}
              >
                <StarIcon className="star-fill size-3.5" />
                Starred
              </button>
            </Tooltip>
          </div>
        </div>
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
      </div>

      <div ref={topRef} className="scroll-mt-4" />
      {yours ? (
        shownList.length === 0 ? (
          empty
        ) : (
          <YourList
            role={role}
            questions={yourQuestions.slice(first, first + pageSize)}
            quickId={quickId}
            onQuickToggle={setQuickId}
            onOpen={openQuestion}
          />
        )
      ) : (
        <>
          {groups.length === 0
            ? empty
            : pageGroups.map((g, i) => (
                <section key={g.chapter} aria-label={g.chapter} className="mt-5">
                  {/* Searching: each topic labeled, with the other topics' results set apart */}
                  {q &&
                    g.chapter !== chapter &&
                    (i === 0 || pageGroups[i - 1].chapter === chapter) && (
                      <>
                        {i === 0 && page === 1 && (
                          <p className="mt-2 text-[13px] text-card-body">
                            No matches in {chapter}.
                          </p>
                        )}
                        <p className="mt-8 mb-1 text-[12px] font-medium text-muted">
                          Also in other topics
                        </p>
                      </>
                    )}
                  {q && (
                    <div className="mb-2.5 flex items-baseline justify-between gap-4">
                      <h2 className="text-[15px] font-semibold text-ink-strong">{g.chapter}</h2>
                      <span className="text-[11.5px] text-card-body">
                        {g.total} {g.total === 1 ? 'question' : 'questions'}
                      </span>
                    </div>
                  )}
                  <ul className="question-list divide-y divide-card-border border-y border-card-border">
                    {g.questions.map((x) => (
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
                        onQuickToggle={(on) => setQuickId(on ? x.id : null)}
                        onOpen={() => openQuestion(x)}
                      />
                    ))}
                  </ul>
                </section>
              ))}
        </>
      )}

      {/* Questions never asked for the role: hidden, one click from showing, tagged when shown */}
      {!yours && (hidden > 0 || showOutside) && (
        <p className="mt-6 text-[12.5px] text-card-body">
          {showOutside ? (
            <>Showing questions outside your role too, tagged “{notAsked}”. </>
          ) : (
            <>
              {q
                ? `${hidden} more ${hidden === 1 ? 'match' : 'matches'} outside your role.`
                : `${hidden} ${hidden === 1 ? 'question' : 'questions'} outside your role ${hidden === 1 ? 'is' : 'are'} hidden.`}{' '}
            </>
          )}
          <button
            type="button"
            onClick={() => update({ outside: !showOutside })}
            className={linkButton}
          >
            {showOutside ? 'Hide Them' : 'Show Them'}
          </button>
        </p>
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
  )
}

const PAGE_SIZES = [50, 100, 150, 250, 500]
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
    'flex size-8 items-center justify-center rounded-md text-ink transition-colors hover:bg-row disabled:pointer-events-none disabled:text-icon-faint'
  return (
    <nav
      aria-label="Pages"
      className="mt-6 flex flex-wrap items-center justify-between gap-3 text-[12.5px] text-card-body"
    >
      <label className="flex items-center gap-2">
        Show
        <select
          value={pageSize}
          onChange={(e) => onPageSize(Number(e.target.value))}
          className="h-8 rounded-md border border-field-border bg-surface px-2 text-ink"
        >
          {PAGE_SIZES.map((n) => (
            <option key={n} value={n}>
              {n}
            </option>
          ))}
        </select>
        per page
      </label>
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
                  'h-8 min-w-8 rounded-md px-2 transition-colors',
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

const listSize = (list: ListTopic[]) => list.reduce((n, t) => n + listQuestions(t).length, 0)

const MINE = 'My questions'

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
