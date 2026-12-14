import ActivityKit
import Foundation

struct DemoActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}

    let title: String
    let endDate: Date
}
