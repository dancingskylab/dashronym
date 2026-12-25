import Cocoa

func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return value
}

func string(_ element: AXUIElement, _ attribute: String) -> String {
    read(element, attribute) as? String ?? ""
}

func children(_ element: AXUIElement) -> [AXUIElement] {
    read(element, "AXChildren") as? [AXUIElement] ?? []
}

func tree(_ element: AXUIElement) -> [AXUIElement] {
    [element] + children(element).flatMap(tree)
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

func waitFor(_ description: String, until predicate: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(10)
    repeat {
        if predicate() { return }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    } while Date() < deadline
    throw Failure("Timed out waiting for " + description)
}

func run() throws {
    guard CommandLine.arguments.count == 2 else {
        throw Failure("Expected the path to the macOS fixture executable.")
    }
    guard AXIsProcessTrusted() else {
        throw Failure("This terminal does not have macOS Accessibility permission.")
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
    let commands = Pipe()
    process.standardInput = commands
    try process.run()
    defer { if process.isRunning { process.terminate() } }

    let app = AXUIElementCreateApplication(process.processIdentifier)
    // Only visit this app's content, never the user's other windows.
    func elements() -> [AXUIElement] {
        guard let window = (read(app, "AXWindows") as? [AXUIElement])?.first,
              let content = children(window).first else { return [] }
        return tree(content)
    }
    func button(_ name: String) -> AXUIElement? {
        let found = elements().filter {
            string($0, "AXRole") == "AXButton" && string($0, "AXTitle") == name
        }
        return found.count == 1 ? found.first : nil
    }
    func press(_ name: String) throws {
        guard let control = button(name),
              AXUIElementPerformAction(control, "AXPress" as CFString) == .success
        else { throw Failure("Missing, duplicate or inactive button: " + name) }
    }
    func labels() -> [String] {
        elements().compactMap { element in
            switch string(element, "AXRole") {
            case "AXStaticText": return string(element, "AXValue").trimmingCharacters(in: .whitespaces)
            case "AXButton": return string(element, "AXTitle")
            default: return nil
            }
        }
    }

    let expected = ["Use the", "SDK", "to call the", "API", "."]
    try waitFor("the test window") { !(read(app, "AXWindows") as? [AXUIElement] ?? []).isEmpty }
    // Ask AppKit to enable enhanced accessibility for this process only.
    // Flutter starts publishing its native tree after the request.
    AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    try waitFor("the SDK button") { button("SDK") != nil }
    guard labels() == expected else { throw Failure("Unexpected reading order: \(labels())") }
    print("PASS macOS reading order:", labels())

    // Observe only this child process. The event is the request AppKit
    // receives for VoiceOver, independent of the button's accessible name.
    let messages = NSMutableArray()
    var observer: AXObserver?
    let result = AXObserverCreateWithInfoCallback(process.processIdentifier, { _, _, _, info, context in
        if let context, let message = (info as NSDictionary)[kAXAnnouncementKey] as? String {
            Unmanaged<NSMutableArray>.fromOpaque(context).takeUnretainedValue().add(message)
        }
    }, &observer)
    guard result == .success, let observer,
          AXObserverAddNotification(observer, app, kAXAnnouncementRequestedNotification as CFString,
              Unmanaged.passUnretained(messages).toOpaque()) == .success
    else { throw Failure("Could not observe this app's speech requests") }
    let source = AXObserverGetRunLoopSource(observer)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
    defer {
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .defaultMode)
        withExtendedLifetime((observer, messages)) {}
    }
    func expectMessage(_ expected: String) throws {
        try waitFor("macOS announcement “" + expected + "”") { messages.count > 0 }
        guard messages.firstObject as? String == expected else {
            throw Failure("Expected “\(expected)”, received \(messages)")
        }
        messages.removeObject(at: 0)
        print("PASS macOS announcement request:", expected)
    }
    let terms = [("SDK", "Software Development Kit"), ("API", "Application Programming Interface")]
    for (term, definition) in terms {
        let close = "Close definition for " + term
        try commands.fileHandleForWriting.write(contentsOf: Data("next\n".utf8))
        try expectMessage("Showing definition for \(term). \(definition)")
        try commands.fileHandleForWriting.write(contentsOf: Data("next\n".utf8))
        try expectMessage(close)
        try press(close)
        try expectMessage("Closed definition for \(term).")
    }
    for (term, definition) in terms {
        try press(term)
        let close = "Close definition for " + term
        try waitFor("the definition and named close control under " + term) {
            guard let trigger = button(term), let dismiss = button(close) else { return false }
            let subtree = tree(trigger)
            let definitions = subtree.filter {
                string($0, "AXTitle") == "Definition for " + term && string($0, "AXValue") == definition
            }
            let repeats = subtree.contains {
                string($0, "AXRole") == "AXStaticText" && [term, definition].contains(string($0, "AXValue"))
            }
            return definitions.count == 1 && !repeats && subtree.contains { CFEqual($0, dismiss) }
        }
        try press(close)
        try waitFor("the original sentence after dismissal") {
            labels() == expected && !elements().contains { string($0, "AXValue") == definition }
        }
        print("PASS native AXPress:", term, "→", definition, "→", close, "→ original sentence")
    }
}

do {
    try run()
} catch {
    print("FAIL macOS accessibility:", error)
    exit(1)
}
