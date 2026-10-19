import Testing

@testable import WSPPrep

// The web sets only `$$…$$` and `\(…\)` as math (scripts/build-coach.mjs); a single `$` is text.
@MainActor
struct CoachMathTests {
    @Test func moneyIsNeverMath() {
        #expect(CoachMath.inline("$100 and $200") == "$100 and $200")
        #expect(CoachMath.inline("Debt of $100 and cash of $1.5 billion") == "Debt of $100 and cash of $1.5 billion")
        // A single-dollar pair holding TeX is still plain text.
        #expect(CoachMath.inline(#"Margin is $\frac{a}{b}$."#) == #"Margin is $\frac{a}{b}$."#)
        #expect(CoachMath.inline(#"It costs \$5 and \$10."#) == "It costs $5 and $10.")
    }

    @Test func doubleDollarsRenderInlineAndOnTheirOwnLine() {
        #expect(CoachMath.inline("So $$EV = E + D$$ today") == "So EV = E + D today")
        #expect(CoachMath.inline(#"Margin is $$\frac{a}{b}$$ at $100."#) == "Margin is a/b at $100.")
        #expect(CoachMath.display("$$EV = E + D$$") == ["EV = E + D"])
        #expect(CoachMath.display("$$a$$ $$b$$") == ["a", "b"])
        #expect(CoachMath.display("$100 and $200") == nil)
        #expect(CoachMath.display("So $$a$$ today") == nil)
    }

    @Test func parenthesisedFormulasRender() {
        #expect(CoachMath.inline(#"Let \(x^2\) be the base"#) == "Let x² be the base")
        #expect(CoachMath.display(#"\(EV = E + D\)"#) == ["EV = E + D"])
        #expect(CoachMath.inline("A (plain) aside") == "A (plain) aside")
    }
}
