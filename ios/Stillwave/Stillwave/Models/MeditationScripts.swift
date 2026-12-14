import Foundation

/// Original guidance written for Stillwave and spoken by on-device text-to-speech.
///
/// A `|` inside a line splits it into separate utterances with a deliberate pause
/// between them (used for "hold … release" instructions).
struct GuidedScript {
    let opening: [String]
    let body: [String]
    let closing: [String]
}

enum ScriptLibrary {
    static func script(for mode: SessionMode) -> GuidedScript {
        switch mode {
        case .meditate: return meditate
        case .sleep: return sleep
        case .deepRelaxation: return deepRelaxation
        case .stressRelief: return stressRelief
        case .focus: return focus
        }
    }

    static let meditate = GuidedScript(
        opening: [
            "Welcome. Find a position that lets you feel both relaxed and awake.",
            "Let your eyes close, or rest your gaze softly on a point in front of you.",
            "Take a slow breath in through the nose... and let it go, a little longer on the way out.",
            "Once more. Breathing in... and slowly out.",
            "Now let the breath return to its own natural rhythm. There is nothing to control.",
            "Rest your attention wherever you feel the breath most clearly. The nostrils, the chest, or the belly.",
        ],
        body: [
            "Notice the beginning of the in-breath, and follow it all the way through.",
            "Notice the small pause at the end of the out-breath.",
            "If your mind has wandered, that is completely normal. Notice where it went, and gently come back to the breath.",
            "There is no right way to feel. Just this breath, and then the next one.",
            "You might silently note 'in' as you breathe in, and 'out' as you breathe out.",
            "Let sounds come and go around you, like weather passing through the sky.",
            "If you notice tension in the jaw or shoulders, let it soften on the next out-breath.",
            "Each time you return to the breath is a moment of practice. Be kind to yourself about it.",
            "Feel the body breathing itself. You don't need to do anything at all.",
            "Notice the coolness of the air coming in, and the warmth as it leaves.",
            "If thoughts arrive, let them stay in the background, and let the breath be in the foreground.",
            "Rest here. Steady, open, and at ease.",
        ],
        closing: [
            "In a moment we'll bring this practice to a close.",
            "Take a slightly deeper breath, and notice how you feel right now, without judging it.",
            "Gently move your fingers and toes.",
            "When you're ready, open your eyes, and carry some of this steadiness with you.",
        ]
    )

    static let sleep = GuidedScript(
        opening: [
            "Welcome. Get comfortable in bed, and let your body be fully supported.",
            "There is nothing you need to do now, and nowhere you need to be.",
            "Let your eyes close. Take a slow breath in... and a long, slow breath out.",
            "Again. Breathe in gently... and let the out-breath be a little longer, like a sigh.",
            "Now let your breathing settle into its own easy rhythm.",
        ],
        body: [
            "Bring your attention to your forehead. Let it soften and smooth out.",
            "Let the muscles around your eyes relax. Let your eyelids feel heavy.",
            "Unclench your jaw. Let your tongue rest gently in your mouth.",
            "Let your shoulders sink down, away from your ears, into the bed.",
            "Feel your arms growing heavy and warm, from your shoulders to your fingertips.",
            "Notice your chest rising and falling, slowly, all by itself.",
            "Let your belly soften. Each out-breath lets you sink a little deeper.",
            "Let your lower back release into the mattress.",
            "Feel your hips and legs becoming heavy and relaxed.",
            "Let your feet soften, all the way to the tips of your toes.",
            "Now your whole body is heavy, warm, and at rest.",
            "If thoughts come, there is no need to follow them. Let them drift past, like clouds.",
            "Imagine each out-breath as a slow wave, washing a little more tension away.",
            "You don't need to try to sleep. Just rest, and let sleep find you when it's ready.",
            "Sinking deeper, and softer, with every breath.",
            "Let the sound around you become soft and distant.",
        ],
        closing: [
            "I'll leave you now to rest.",
            "Let the sound carry you.",
            "Sleep well.",
        ]
    )

    static let deepRelaxation = GuidedScript(
        opening: [
            "Welcome to deep relaxation. Settle into a comfortable position, sitting or lying down.",
            "Close your eyes, and take a long, easy breath in... and out.",
            "In this practice we'll gently tense and then release different muscle groups.",
            "Only tense softly, never to the point of pain, and skip any area that is injured or sore.",
        ],
        body: [
            "Make gentle fists with both hands. Hold for a moment.|And release. Notice the difference between tension and ease.",
            "Draw your shoulders up towards your ears. Hold.|And let them drop. Feel the release spreading.",
            "Gently scrunch the muscles of your face. Hold.|And let everything go soft.",
            "Tighten your stomach muscles a little. Hold.|And release, letting the breath flow freely.",
            "Press your feet gently down, tensing your legs. Hold.|And release. Let your legs become heavy.",
            "Scan through your body. If any area still holds tension, breathe into it, and let it soften.",
            "Now imagine a place where you feel completely safe and at ease. It can be real or imagined.",
            "Notice the colours and the light in this place.",
            "Notice the sounds, the temperature of the air, and how your body feels here.",
            "With each breath out, let yourself settle more deeply into this calm.",
            "There's nothing to do here but rest.",
            "Let the body feel heavy, and the mind feel spacious.",
            "Notice how relaxation can spread slowly, like warmth, through your whole body.",
        ],
        closing: [
            "Slowly let your safe place fade, knowing you can return whenever you like.",
            "Take a deeper breath, and feel the surface beneath you.",
            "Gently stretch if you'd like, and open your eyes when you're ready.",
        ]
    )

    static let stressRelief = GuidedScript(
        opening: [
            "Welcome. Let's take a few minutes to help your body settle.",
            "Sit comfortably, and let your shoulders drop.",
            "We'll begin with a few sighing breaths. Breathe in through the nose, then take a second short sip of air on top.|Then a long, slow exhale through the mouth.",
            "Again. In through the nose... a little more...|And a long, slow breath out.",
            "One more time. In... top up...|And slowly, all the way out.",
            "Now let your breathing become slow and smooth, with the out-breath a little longer than the in-breath.",
        ],
        body: [
            "Follow the light if you like, or simply count. In for four, out for six.",
            "Notice a few things you can hear right now, near or far.",
            "Feel the places where your body makes contact with the chair, the floor, or the bed.",
            "Notice the temperature of the air on your skin.",
            "Stress is a natural response. It doesn't need solving right now. Let it be here as you breathe.",
            "If a worry pulls you away, name it gently, planning, or worrying, and come back to the breath.",
            "Let each out-breath be like setting down something you don't need to carry right now.",
            "Notice your hands. Let them rest, open and soft.",
            "Long, slow exhales tend to help the body settle. There's no need to force anything.",
            "Breathing in, notice this moment. Breathing out, let it be.",
            "Let your face soften. Let your belly soften.",
        ],
        closing: [
            "Let's take one final sighing breath together. In... top up...|And slowly out.",
            "Notice how your body feels now, compared to when we began.",
            "Whenever you're ready, return to your day, a little lighter.",
        ]
    )

    static let focus = GuidedScript(
        opening: [
            "Welcome. This session is for steady, relaxed focus.",
            "Sit upright, comfortable and alert. Let your hands rest.",
            "Take one full breath in... and out.",
            "Before you begin, choose one task to give your attention to.",
            "Let the sound become a quiet background for your work. I'll check in only occasionally.",
        ],
        body: [
            "A gentle check-in. Where is your attention right now? If it has drifted, simply bring it back to your task.",
            "Notice your posture. Let your shoulders soften and your jaw relax.",
            "Take one slow breath, and return to what you're doing.",
            "If you feel the pull of a distraction, notice it, and let it pass without acting on it.",
            "One thing at a time. Just the next small step.",
            "If your eyes feel strained, look into the distance for a moment, then return.",
        ],
        closing: [
            "This focus session is coming to an end.",
            "Take a breath, and notice what you've done.",
            "Consider a short break. Stand, stretch, or drink some water.",
        ]
    )
}

struct ScheduledCue: Equatable {
    enum Section { case opening, body, closing }
    /// Earliest session time at which the cue may be spoken.
    let earliest: TimeInterval
    /// Minimum silence after the previous utterance finished.
    let gap: TimeInterval
    let text: String
    let section: Section
}

/// Turns a script into a timeline that fits any session length: the opening plays
/// at the start, body prompts are spread evenly with long silences between them, and
/// the closing finishes before the fade-out. Short sessions use fewer prompts.
enum CuePlanner {
    static func plan(for config: SessionConfiguration, rateMultiplier: Double) -> (cues: [ScheduledCue], closingStart: TimeInterval) {
        let script = ScriptLibrary.script(for: config.mode)
        let duration = config.duration
        let charactersPerSecond = max(6, 14 * rateMultiplier * Double(config.mode.speechRateScale))

        func estimate(_ lines: [String]) -> TimeInterval {
            lines.reduce(0) { total, line in
                let parts = line.split(separator: "|")
                let speech = Double(line.count) / charactersPerSecond
                return total + speech + 2.0 + Double(max(0, parts.count - 1)) * 5.0
            }
        }

        var opening = script.opening
        var closing = script.closing
        if estimate(opening) + estimate(closing) > duration * 0.6 {
            opening = Array(opening.prefix(2))
            closing = Array(closing.suffix(1))
        }

        let openingStart: TimeInterval = 3
        let openingEnd = openingStart + estimate(opening)
        let closingLength = estimate(closing)
        let closingStart: TimeInterval
        if config.mode == .sleep {
            closingStart = max(openingEnd + 30, duration - config.fadeDuration - closingLength - 10)
        } else {
            let tail = min(config.fadeDuration * 0.5, 30)
            closingStart = max(openingEnd + 10, duration - tail - closingLength - 8)
        }

        var cues: [ScheduledCue] = []
        func append(_ line: String, earliest: TimeInterval, gap: TimeInterval, section: ScheduledCue.Section) {
            let parts = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            for (index, part) in parts.enumerated() where !part.isEmpty {
                cues.append(ScheduledCue(earliest: earliest, gap: index == 0 ? gap : 4.5, text: part, section: section))
            }
        }

        for (index, line) in opening.enumerated() {
            append(line, earliest: openingStart, gap: index == 0 ? 0 : 1.8, section: .opening)
        }

        let bodyStart = openingEnd + (config.mode == .sleep ? 25 : 20)
        let bodyEnd = closingStart - 15
        if bodyEnd > bodyStart {
            let window = bodyEnd - bodyStart
            let capacity = Int(window / config.mode.minimumCueSpacing) + 1
            let chosen = evenlySample(script.body, count: min(script.body.count, capacity))
            let step = chosen.count > 1 ? window / Double(chosen.count - 1) : 0
            for (index, line) in chosen.enumerated() {
                append(line, earliest: bodyStart + step * Double(index), gap: 6, section: .body)
            }
        }

        if closingStart < duration {
            for (index, line) in closing.enumerated() {
                append(line, earliest: closingStart, gap: index == 0 ? 0 : 1.8, section: .closing)
            }
        }
        return (cues, closingStart)
    }

    /// Picks `count` items spread across the array, preserving order.
    static func evenlySample<T>(_ items: [T], count: Int) -> [T] {
        guard count > 0, !items.isEmpty else { return [] }
        guard count < items.count else { return items }
        if count == 1 { return [items[0]] }
        let last = Double(items.count - 1)
        return (0..<count).map { items[Int((Double($0) * last / Double(count - 1)).rounded())] }
    }
}
