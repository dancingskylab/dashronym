import XCTest

// Add to an iOS UI testing target whose host runs the adjacent main.dart.
final class VoiceOverTests: XCTestCase {
    @MainActor
    func testReadOpenAndResume() throws {
        guard #available(iOS 27.0, *) else {
            throw XCTSkip("VoiceOver automation requires iOS 27 or later.")
        }

        let app = XCUIApplication()
        let reader = XCUIDevice.shared.voiceOverService
        let alreadyEnabled = reader.isEnabled
        var transcript: [String] = []
        defer {
            if !alreadyEnabled && reader.isEnabled {
                XCTAssertNoThrow(try reader.disable())
            }
            let attachment = XCTAttachment(string: transcript.joined(separator: "\n"))
            attachment.name = "VoiceOver focus and speech"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        if !alreadyEnabled { try reader.enable() }
        app.launch()
        defer { app.terminate() }
        guard app.buttons["SDK"].waitForExistence(timeout: 15) else {
            return XCTFail("The SDK trigger never appeared.")
        }

        func speech(current: Bool = false) throws -> String {
            let output = try current ? reader.currentSpeech() : reader.moveForward()
            transcript.append(output.utterance)
            return output.utterance
        }

        // Launch may initially announce the app's title.
        var line = try speech(current: true)
        if !line.contains("Use the") { line = try speech() }
        XCTAssertTrue(line.contains("Use the"), line)
        for (term, definition) in [
            ("SDK", "Software Development Kit"),
            ("API", "Application Programming Interface"),
        ] {
            let trigger = try speech()
            guard trigger.contains(term) else {
                return XCTFail("Expected \(term), heard \(trigger)")
            }
            // XCTest sends the taps. VoiceOver supplies the spoken evidence.
            app.buttons[term].tap()
            let label = "Hide definition for \(term)"
            let close = app.buttons[label]
            guard close.waitForExistence(timeout: 5) else {
                return XCTFail("The \(term) card did not open.")
            }

            // Focus may stay on the trigger or move to the card. The title
            // and description may also be separate accessibility elements.
            line = try speech(current: true)
            for _ in 0..<3 where !line.contains(definition) {
                line = try speech()
            }
            XCTAssertTrue(line.contains(definition), line)
            let control = try speech()
            XCTAssertTrue(control.contains(label), control)
            close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5))
            if term == "SDK" {
                line = try speech(current: true)
                if line.contains("SDK") { line = try speech() }
                XCTAssertTrue(line.contains("to call the"), line)
            }
        }
    }
}
