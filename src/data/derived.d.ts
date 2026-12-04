declare module 'virtual:wsp-data/index' {
  const value: Record<string, import('./questionMeta').QuestionEntry[]>
  export default value
}
// Each section's wordings, question by question in the questions' order.
declare module 'virtual:wsp-data/wording' {
  const value: Record<string, Pick<import('./questionMeta').Question, 'q' | 'variants'>[]>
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
// The concept each of a question's scored key points tests, as places among every concept of
// 'virtual:wsp-data/concepts' (file by file), question by question in the questions' order.
declare module 'virtual:wsp-data/tags' {
  const value: Record<string, number[][]>
  export default value
}
// How often each question is asked: a letter per role (always, usually, sometimes, never) in
// `roles`' order, question by question in the questions' order. None: not rated.
declare module 'virtual:wsp-data/tiers' {
  const value: { roles: import('./curriculum').Role[]; tiers: Record<string, string[]> }
  export default value
}
declare module 'virtual:wsp-data/placement' {
  const value: string[]
  export default value
}
// Whether each question is a quick placement item: a 1 or a 0, in the questions' order.
declare module 'virtual:wsp-data/quick' {
  const value: Record<string, string>
  export default value
}
