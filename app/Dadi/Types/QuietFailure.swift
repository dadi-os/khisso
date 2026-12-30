/// A refusal the owner made himself (closing Face ID), which is not told as a failure while `isQuiet`.
protocol QuietFailure: Error {
    /// Whether to say nothing about it.
    var isQuiet: Bool { get }
}
