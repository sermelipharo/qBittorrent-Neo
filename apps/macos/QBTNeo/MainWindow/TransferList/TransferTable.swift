import SwiftUI

/// The transfer list (an AppKit table, see `TransferTableController`) with its
/// empty-state placeholder. Drops on the placeholder add torrents too.
struct TransferTable: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TransferTableView(model: model)
            .overlay {
                if model.list.visibleItems.isEmpty, model.phase == .running {
                    TransferListEmptyView(isFiltering: !model.transfers.items.isEmpty)
                        .dropDestination(for: DroppedItem.self) { items, _ in
                            _ = model.handleDrop(items)
                        }
                }
            }
    }
}
