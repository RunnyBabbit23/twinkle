import QuartzCore

/// Timers that stop when the scene stops. Each block remembers when it's due
/// in scene time, so if the screen locks or sleeps halfway through a routine,
/// the rest of it still lines up with the (equally frozen) animations.
final class SceneClock {
    private struct Item {
        var due: Double
        var block: () -> Void
    }

    private(set) var paused = false
    private var items: [Int: Item] = [:]
    private var nextID = 0
    private var pausedAt = 0.0
    private var timePaused = 0.0

    /// Seconds of un-paused time.
    var now: Double { (paused ? pausedAt : CACurrentMediaTime()) - timePaused }

    func after(_ seconds: Double, _ block: @escaping () -> Void) {
        let due = now + max(0, seconds)
        items[nextID] = Item(due: due, block: block)
        nextID += 1
        if !paused { wake(at: due) }
    }

    func setPaused(_ pause: Bool) {
        guard pause != paused else { return }
        if pause {
            pausedAt = CACurrentMediaTime()
            paused = true
        } else {
            timePaused += CACurrentMediaTime() - pausedAt
            paused = false
            items.values.forEach { wake(at: $0.due) }
        }
    }

    /// Forget everything still waiting.
    func cancelAll() { items = [:] }

    private func wake(at due: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, due - now)) { [weak self] in self?.runDue() }
    }

    /// Run whatever is due, oldest first. A wake-up from before a pause finds
    /// nothing due yet and does nothing.
    private func runDue() {
        while !paused, let next = items.filter({ $0.value.due <= now + 0.002 })
            .min(by: { ($0.value.due, $0.key) < ($1.value.due, $1.key) }) {
            items[next.key] = nil
            next.value.block()
        }
    }
}
