declare module 'virtual:wsp-data/questions' {
  const value: Record<string, import('./questionMeta').QuestionInfo[]>
  export default value
}
declare module 'virtual:wsp-data/answers' {
  const value: Record<
    string,
    Pick<import('./questionMeta').Question, 'a' | 'framework' | 'coachTip'>[]
  >
  export default value
}
declare module 'virtual:wsp-data/concepts' {
  const value: Record<
    string,
    {
      concepts: { id: string; title: string; lessons: string[] }[]
      syllabus?: Record<string, { concept: string; goal: string }[]>
    }
  >
  export default value
}
declare module 'virtual:wsp-data/tags' {
  const value: Record<string, string[]>
  export default value
}
declare module 'virtual:wsp-data/tiers' {
  const value: Record<
    string,
    Record<
      string,
      { tiers: Partial<Record<import('./curriculum').Role, 'must-know' | 'essential'>> }
    >
  >
  export default value
}
declare module 'virtual:wsp-data/placement' {
  const value: string[]
  export default value
}
