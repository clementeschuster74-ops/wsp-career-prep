// The student's name: a placeholder until sign-in carries their own (Progress's greeting, the
// sidebar's profile).
export const STUDENT_NAME = 'John Doe'
export const STUDENT_INITIALS = STUDENT_NAME.split(' ')
  .map((w) => w[0])
  .join('')
