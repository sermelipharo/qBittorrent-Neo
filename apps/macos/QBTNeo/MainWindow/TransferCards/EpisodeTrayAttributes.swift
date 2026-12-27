import AppKit

/// Layout attributes of an episode panel, with its pointer's x.
final class EpisodeTrayAttributes: NSCollectionViewLayoutAttributes {
    /// Set by the layout before the attributes are handed out.
    nonisolated(unsafe) var pointerX: CGFloat = 0

    override func copy(with zone: NSZone? = nil) -> Any {
        let copy = super.copy(with: zone)
        (copy as? Self)?.pointerX = pointerX
        return copy
    }

    override func isEqual(_ object: Any?) -> Bool {
        super.isEqual(object) && (object as? Self)?.pointerX == pointerX
    }
}
