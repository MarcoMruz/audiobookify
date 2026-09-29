import CoreGraphics
import AudiobookifyKit

/// How tall the chapter list should be.
///
/// A fixed height was wrong in both directions: it left a two-chapter book in a
/// mostly empty box, and it made a long book scroll even when there was room to
/// show more. The list now takes exactly the height its rows need, and scrolls
/// only once that would crowd out the controls underneath it.
///
/// The cap is a share of the space actually available rather than a fixed
/// number of points. A fixed cap has to be budgeted against every other control
/// on the screen, and that budget is wrong the moment anything above or below
/// changes size -- or the reader resizes the window.
enum ChapterListLayout {
    /// The most of the pane the list may take. The rest has to hold the book
    /// title, three controls and the Convert button, all of which must stay
    /// visible: a reader who cannot see the button cannot start.
    /// Measured against the real screen: the title, the "What to read" header
    /// and summary, three controls with their explanations, the Convert button
    /// and the spacing between them need roughly 350 pt. At the smallest window
    /// the app allows, this share leaves that intact.
    static let maximumShareOfPane: CGFloat = 0.35

    /// Never smaller than this, so the list does not collapse to nothing on the
    /// first frame, before the rows have been measured.
    static let minimumHeight: CGFloat = 44

    /// Nor larger than this, however tall the window gets. A list occupying
    /// half a full-screen display is not easier to use, just emptier.
    static let absoluteMaximumHeight: CGFloat = 320

    static func height(forContent contentHeight: CGFloat,
                       availableHeight: CGFloat) -> CGFloat {
        let cap = capped(availableHeight: availableHeight)
        guard contentHeight.isFinite, contentHeight > 0 else {
            return min(minimumHeight, cap)
        }
        return min(max(contentHeight, minimumHeight), cap)
    }

    static func capped(availableHeight: CGFloat) -> CGFloat {
        guard availableHeight.isFinite, availableHeight > 0 else {
            return minimumHeight
        }
        let share = availableHeight * maximumShareOfPane
        return max(minimumHeight, min(share, absoluteMaximumHeight))
    }

    /// True when the rows do not fit and the reader will have to scroll.
    static func overflows(contentHeight: CGFloat, availableHeight: CGFloat) -> Bool {
        contentHeight.isFinite
            && contentHeight > capped(availableHeight: availableHeight)
    }
}
