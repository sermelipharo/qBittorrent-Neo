import SwiftUI

/// The items of Sort By, in the toolbar's pull-down and in the View menu:
/// the field, how names compare (while sorting by name), then the direction.
struct TransferSortFields: View {
    @Bindable var list: TransferListModel
    let queueingEnabled: Bool

    var body: some View {
        Picker(TransferSortMenu.title, selection: $list.sortColumn) {
            ForEach(TransferColumn.sortFields(queueing: queueingEnabled, current: list.sortColumn), id: \.self) { column in
                Text(column.sortTitle).tag(column)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
        if list.sortColumn == .name {
            Picker(TransferSortMenu.namesTitle, selection: $list.sortsNamesByTitle) {
                Text(TransferSortMenu.fullNameTitle).tag(false)
                Text(TransferSortMenu.titleTitle).tag(true)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        Picker(String(localized: "sort.direction", defaultValue: "Order", comment: "Sort By: the ascending / descending choice"),
               selection: $list.sortAscending) {
            Text(TransferSortMenu.ascendingTitle).tag(true)
            Text(TransferSortMenu.descendingTitle).tag(false)
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}
