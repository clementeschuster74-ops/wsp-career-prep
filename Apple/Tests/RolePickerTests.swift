import Testing
@testable import WSPPrep

/// RolePicker's style choice (src/components/shared/RolePicker.tsx is one control; the native pages
/// carry it in the iPhone navigation bar, so `.automatic` has to land there on iPhone only).
struct RolePickerTests {
    @Test func automaticIsTheWebControlOnIPadAndMacAndTheBarItemOnIPhone() {
        #expect(RolePicker.resolve(.automatic, regularWidth: true) == .field)
        #expect(RolePicker.resolve(.automatic, regularWidth: false) == .toolbar)
    }

    @Test func anExplicitStyleIsKeptEverywhere() {
        for style in [RolePicker.Style.field, .stacked, .toolbar] {
            #expect(RolePicker.resolve(style, regularWidth: true) == style)
            #expect(RolePicker.resolve(style, regularWidth: false) == style)
        }
    }
}
