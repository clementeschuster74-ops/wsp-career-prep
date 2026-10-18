// What can be wrong, for Report a problem (a question) and Send feedback (anything else); the
// gateway checks the same ids (resume-builder/reports.py), and the command center shows the labels.
export const REASONS = {
  question: [
    ['incorrect', 'Incorrect answer'],
    ['unclear', 'Unclear wording or explanation'],
    ['typo', 'Typo or broken formatting'],
    ['classification', 'Wrong topic or difficulty'],
    ['other', 'Something else'],
  ],
  app: [
    ['bug', 'Something’s broken'],
    ['confusing', 'Something’s confusing'],
    ['suggestion', 'A suggestion'],
    ['other', 'Something else'],
  ],
} as const
