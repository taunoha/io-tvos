import SwiftUI

struct SearchProgrammeCard: View {
    let programme: Programme
    let history: WatchHistory

    // Observe progress inside SwiftUI even when UIKit keeps the same result cell.
    var body: ProgrammeCard {
        ProgrammeCard(programme: programme, reservesProgressSpace: history.entry(for: programme.id) != nil)
    }
}
