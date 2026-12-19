import Testing

@testable import SmartTubeIOS

// MARK: - PIN sheet progress (#10)

@Suite("Parental controls progress (#10)")
struct ParentalControlsProgressTests {
    @Test("Setting a PIN is two steps: enter, then confirm")
    func setPIN() {
        #expect(ParentalControlsMode.set.progress(at: .enterNew) == "Step 1 of 2")
        #expect(ParentalControlsMode.set.progress(at: .confirmNew) == "Step 2 of 2")
        #expect(ParentalControlsMode.set.progress(at: .verifyCurrent) == nil)
    }

    @Test("Changing a PIN verifies the current one first: three steps")
    func changePIN() {
        #expect(ParentalControlsMode.change.progress(at: .verifyCurrent) == "Step 1 of 3")
        #expect(ParentalControlsMode.change.progress(at: .enterNew) == "Step 2 of 3")
        #expect(ParentalControlsMode.change.progress(at: .confirmNew) == "Step 3 of 3")
    }

    @Test("Removing a PIN is a single step, so it shows no progress")
    func removePIN() {
        #expect(ParentalControlsMode.remove.progress(at: .verifyCurrent) == nil)
    }

    @Test("Each mode names its sheet")
    func titles() {
        #expect(ParentalControlsMode.set.sheetTitle == "Set PIN")
        #expect(ParentalControlsMode.change.sheetTitle == "Change PIN")
        #expect(ParentalControlsMode.remove.sheetTitle == "Remove PIN")
    }
}
