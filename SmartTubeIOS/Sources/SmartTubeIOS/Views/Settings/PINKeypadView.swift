import SwiftUI

// MARK: - PINKeypadView (#126)
//
// Reusable 4-digit PIN entry: dot progress indicator + on-screen numeric keypad.
// Used both by SettingsPINLockView (verifying an existing PIN to unlock Settings) and
// ParentalControlsSheet (setting/changing/removing the PIN) — built as on-screen buttons
// rather than a TextField/keyboard so behavior is identical on iOS, macOS and tvOS
// (a tvOS on-screen keyboard for a numeric PIN is a poor, slow experience with the
// focus engine; this reads exactly like every other tvOS/iOS PIN pad).
//
// iOS keys (#10) use design tokens rather than the tint, so they read the same with every Accent Color: digits and
// the delete icon in `textPrimary` on `surfaceContainer` keys with a `borderSubtle` ring. tvOS and native macOS keep
// their system buttons (the tvOS focus engine styles them).

struct PINKeypadView: View {
    let title: String
    var subtitle: String? = nil
    /// "Step 1 of 2" when the PIN takes more than one screen (#10).
    var step: String? = nil
    var errorMessage: String? = nil
    /// Fired once exactly `pinLength` digits have been entered. The keypad then clears, so a rejected PIN can be
    /// retried at once (even when the error message is the same as last time).
    let onSubmit: (String) -> Void

    private let pinLength = 4

    @State private var digits: [Int] = []

    #if os(iOS)
    private enum HeaderPart: Hashable { case step, title }
    /// VoiceOver starts each screen on its step (or title) (#10). Each step is a new keypad, so this runs per step.
    @AccessibilityFocusState private var focusedHeader: HeaderPart?
    #endif

    var body: some View {
        #if os(iOS)
        // Scrolls only when it does not fit, e.g. an iPhone in landscape.
        ScrollView {
            keypadStack
        }
        .scrollBounceBehavior(.basedOnSize)
        #else
        keypadStack
        #endif
    }

    private var keypadStack: some View {
        VStack(spacing: 24) {
            header

            HStack(spacing: 16) {
                ForEach(0..<pinLength, id: \.self) { index in
                    Circle()
                        .strokeBorder(.secondary, lineWidth: 1.5)
                        .background(Circle().fill(index < digits.count ? Color.primary : .clear))
                        .frame(width: 16, height: 16)
                }
            }
            .accessibilityIdentifier("pinKeypad.dots")

            keypad
        }
        .padding()
        // A container, so the caller's identifier (e.g. `parentalControls.enterNew`) does not replace the keys'.
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        VStack(spacing: 8) {
            if let step {
                Text(step)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                    .accessibilityIdentifier("pinKeypad.step")
                    #if os(iOS)
                .accessibilityFocused($focusedHeader, equals: .step)
                // VoiceOver starts here, so it also says what to do on this step.
                .accessibilityHint(Text(title))
                    #endif
            }
            Text(title)
                .font(.title2.bold())
                #if os(iOS)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedHeader, equals: .title)
                #endif
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundStyle(errorColor)
                    .accessibilityIdentifier("pinKeypad.errorMessage")
            }
        }
        .multilineTextAlignment(.center)
        #if os(iOS)
        // VoiceOver starts on the step: the default focus on iOS 26, and a focus request after the sheet's own focus
        // change on earlier versions.
        .modifier(DefaultHeaderFocus(focus: $focusedHeader, target: step == nil ? .title : .step))
        .task(id: step ?? title) {
            await Task.yield()
            focusedHeader = step == nil ? .title : .step
        }
        #endif
    }

    /// Localized from the package on iOS; tvOS and native macOS keep their previous label.
    private var deleteLabel: Text {
        #if os(iOS)
        Text("Delete", bundle: .module)
        #else
        Text("Delete")
        #endif
    }

    #if os(iOS)
    private struct DefaultHeaderFocus: ViewModifier {
        let focus: AccessibilityFocusState<HeaderPart?>.Binding
        let target: HeaderPart

        func body(content: Content) -> some View {
            if #available(iOS 26.0, *) {
                content.accessibilityDefaultFocus(focus, target)
            } else {
                content
            }
        }
    }
    #endif

    private var errorColor: Color {
        #if os(iOS)
        AppColor.destructive
        #else
        .red
        #endif
    }

    private var keySize: CGFloat {
        #if os(iOS)
        AppMetrics.pinKeySize
        #else
        64
        #endif
    }

    private var keypad: some View {
        let rows: [[Int?]] = [
            [1, 2, 3],
            [4, 5, 6],
            [7, 8, 9],
            [nil, 0, -1],  // -1 == delete
        ]
        return VStack(spacing: 16) {
            ForEach(rows.indices, id: \.self) { rowIndex in
                HStack(spacing: 16) {
                    ForEach(rows[rowIndex].indices, id: \.self) { colIndex in
                        keyButton(for: rows[rowIndex][colIndex])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func keyButton(for value: Int?) -> some View {
        switch value {
        case nil:
            Color.clear.frame(width: keySize, height: keySize)
        case -1:
            Button {
                guard !digits.isEmpty else { return }
                digits.removeLast()
            } label: {
                Image(systemName: AppSymbol.pinDelete)
                    .font(.title2)
                    .frame(width: keySize, height: keySize)
            }
            #if os(iOS)
            .buttonStyle(PINKeyButtonStyle(filled: false))
            #endif
            .accessibilityLabel(deleteLabel)
            .accessibilityIdentifier("pinKeypad.delete")
        case .some(let digit):
            Button {
                appendDigit(digit)
            } label: {
                Text("\(digit)")
                    .font(.title2)
                    .frame(width: keySize, height: keySize)
                    #if !os(iOS)
                .background(Circle().fill(.secondary.opacity(0.15)))
                    #endif
            }
            #if os(iOS)
            .buttonStyle(PINKeyButtonStyle(filled: true))
            #endif
            .accessibilityIdentifier("pinKeypad.digit\(digit)")
        }
    }

    private func appendDigit(_ digit: Int) {
        guard digits.count < pinLength else { return }
        digits.append(digit)
        if digits.count == pinLength {
            let pin = digits.map(String.init).joined()
            digits.removeAll()
            onSubmit(pin)
        }
    }
}

#if os(iOS)
/// A PIN key (#10): `textPrimary` label, and for digits a `surfaceContainer` circle with a 1 pt `borderSubtle` ring,
/// independent of the Accent Color. Pressing dims the key; scale is dropped under Reduce Motion. With Increase
/// Contrast the ring uses `textSecondary`, so the key's edge stands out from the sheet.
private struct PINKeyButtonStyle: ButtonStyle {
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        KeyBody(configuration: configuration, filled: filled)
    }

    private struct KeyBody: View {
        let configuration: Configuration
        let filled: Bool
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .foregroundStyle(AppColor.textPrimary)
                .background {
                    if filled {
                        Circle()
                            .fill(AppColor.surfaceContainer)
                            .overlay(
                                Circle().strokeBorder(
                                    contrast == .increased ? AppColor.textSecondary : AppColor.borderSubtle,
                                    lineWidth: AppMetrics.borderWidth
                                )
                            )
                    }
                }
                .contentShape(Circle())
                .opacity(pressed ? AppMetrics.Press.opacity : 1)
                .scaleEffect(pressed && !reduceMotion ? AppMetrics.Press.keyScale : 1)
                .animation(.easeOut(duration: AppMetrics.Press.duration), value: pressed)
        }
    }
}
#endif
