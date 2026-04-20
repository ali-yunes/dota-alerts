import Foundation

/// Format a clock time (seconds, possibly negative for pre-game) as `m:ss`.
func formatClock(_ t: Int) -> String {
    let sign = t < 0 ? "-" : ""
    let magnitude = Swift.abs(t)
    return String(format: "%@%d:%02d", sign, magnitude / 60, magnitude % 60)
}

/// Format a duration in seconds as `Ns` for short waits or `m:ss` for longer.
func formatDelta(_ s: Int) -> String {
    if s < 60 { return "\(s)s" }
    return String(format: "%d:%02d", s / 60, s % 60)
}
