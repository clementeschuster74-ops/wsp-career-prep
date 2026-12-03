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
      // Each session's concept ids, in teaching order.
      syllabus?: Record<string, string[]>
    }
  >
  export default value
}
// What to understand by the end of each of a session's concepts, in the same order.
declare module 'virtual:wsp-data/goals' {
  const value: Record<string, string[]>
  export default value
}
// Each section's key points, question by question in the questions' order (null: none).
declare module 'virtual:wsp-data/rubrics' {
  const value: Record<string, (string[] | null)[]>
  export default value
}
declare module 'virtual:wsp-data/tags' {
  const value: Record<string, string[]>
  export default value
}
declare module 'virtual:wsp-data/tiers' {
  const value: Record<
    string,
    Record<string, { tiers: Record<import('./curriculum').Role, import('./relevance').AskTier> }>
  >
  export default value
}
declare module 'virtual:wsp-data/placement' {
  const value: string[]
  export default value
}
