import Foundation

/// The dadi services a joined device talks to, all over the same connection.
struct Services: Sendable {
    let hath: HathClient
    let yaad: YaadClient
    let ghar: GharClient
    let chaavi: ChaaviClient
    let nas: NasClient
    /// What every client sends through; replacing its session moves them all to another node without recreating anything.
    let transport: Transport

    init(transport: Transport) {
        self.transport = transport
        hath = HathClient(transport: transport)
        yaad = YaadClient(transport: transport)
        ghar = GharClient(transport: transport)
        chaavi = ChaaviClient(transport: transport)
        nas = NasClient(transport: transport)
    }

    init(session: URLSession) {
        self.init(transport: Transport(session: session))
    }
}
