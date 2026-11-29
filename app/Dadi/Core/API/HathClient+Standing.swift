import Foundation

extension HathClient {
    /// How many of the newest thread messages and wakes are read for a standing.
    private static let standingMessages = 5
    private static let standingWakes = 3

    /// Reads what the thread of `agentId` still waits on: its newest messages and its newest wakes.
    func standing(agentId: String) async throws -> Standing? {
        let messages = try await self.messages(agentId: agentId, limit: Self.standingMessages)
        if messages.contains(where: { $0.status != nil }) { return Standing.of(messages: messages, wakes: []) }
        let page = try await wakes(agentId: agentId, limit: Self.standingWakes)
        var details: [WakeDetail] = []
        for wake in page.wakes.prefix(Self.standingWakes) { details.append(try await self.wake(agentId: agentId, wakeId: wake.id)) }
        return Standing.of(messages: messages, wakes: details)
    }
}
