/// Everything needed to strike a medal. Text arrives ready to engrave: worded, translated and
/// with its unit, so this module knows nothing about lifts or records.
public struct MedalDesign: Hashable, Sendable {
    public enum Finish: Hashable, Sendable, CaseIterable {
        /// Polished gold with a bright blue enamel ring.
        case gold
        /// Silver with a dark navy enamel ring.
        case silver
        /// Plain bronze gone dull, with no enamel.
        case bronze
        /// Dark bare metal with no enamel: a medal that has not been earned.
        case unstruck
        /// Bright steel with a deep red enamel ring, on a red ribbon.
        case steel
    }

    /// The small raised picture over the number.
    public enum Emblem: Hashable, Sendable, CaseIterable {
        case barbell, star, plate, stack, chevrons, stopwatch, route, flame
    }

    public var finish: Finish
    public var emblem: Emblem
    /// Follows the top of the ring. Shrinks to fit, and is cut short if it still does not.
    public var title: String
    /// Follows the bottom of the ring.
    public var caption: String
    public var value: String
    public var unit: String
    /// Two lines on the back.
    public var backTitle: String
    public var backDetail: String

    public init(
        finish: Finish, emblem: Emblem, title: String, caption: String, value: String, unit: String,
        backTitle: String, backDetail: String
    ) {
        self.finish = finish
        self.emblem = emblem
        self.title = title
        self.caption = caption
        self.value = value
        self.unit = unit
        self.backTitle = backTitle
        self.backDetail = backDetail
    }
}
