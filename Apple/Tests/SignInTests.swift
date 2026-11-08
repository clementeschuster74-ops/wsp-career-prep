import Testing
@testable import WSPPrep

struct SignInTests {
    @Test func acceptsValidCredentials() {
        #expect(SignIn.validEmail("student@example.com"))
        #expect(SignIn.validEmail(" student+prep@example.co.uk "))
        #expect(SignIn.validPassword("123456"))
    }

    @Test func rejectsInvalidEmail() {
        for email in ["", "student", "@example.com", "student@", "student@example", "student@@example.com", "student name@example.com", "student@example..com"] {
            #expect(!SignIn.validEmail(email))
        }
    }

    @Test func rejectsShortPasswords() {
        #expect(!SignIn.validPassword(""))
        #expect(!SignIn.validPassword("12345"))
    }
}
