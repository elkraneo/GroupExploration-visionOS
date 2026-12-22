import Foundation

/// Pure coordinate specification for a custom `SpatialTemplate` gallery layout.
///
/// Follows Apple's SharePlay HIG (Sept 2026):
/// - Predefines all 5 seats up front (maximum spatial Personas on Apple Vision Pro)
/// - Places seats at least 1.0 meter apart to avoid Persona contact-photo fallback
/// - Orders seats symmetrically from center outward so partial groups look balanced
/// - Keeps presenter/explorer roles independent of seat availability
public struct SpatialSeatSpec: Equatable, Sendable {
    public enum RoleKind: String, CaseIterable, Sendable {
        case presenter
        case explorer
    }

    public let x: Double
    public let z: Double
    public let role: RoleKind?

    public init(x: Double, z: Double, role: RoleKind? = nil) {
        self.x = x
        self.z = z
        self.role = role
    }

    public func distance(to other: SpatialSeatSpec) -> Double {
        hypot(x - other.x, z - other.z)
    }

    /// 5 balanced explorer seats in a semi-circle facing the shared content (2.6m–3.0m away),
    /// plus a dedicated presenter spot to the side.
    public static let gallerySeats: [SpatialSeatSpec] = [
        // Balanced fill order (center, left, right, far-left, far-right) — all >= 1.2m apart
        SpatialSeatSpec(x: 0.0, z: 2.8, role: nil),
        SpatialSeatSpec(x: -1.3, z: 2.5, role: nil),
        SpatialSeatSpec(x: 1.3, z: 2.5, role: nil),
        SpatialSeatSpec(x: -2.4, z: 1.8, role: nil),
        SpatialSeatSpec(x: 2.4, z: 1.8, role: nil),
        // Optional role-assigned presenter seat facing the group/content
        SpatialSeatSpec(x: -1.8, z: 0.4, role: .presenter),
    ]
}
