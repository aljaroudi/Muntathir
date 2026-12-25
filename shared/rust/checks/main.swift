import Foundation
precondition(abs(qibla(latitude: 40.7128, longitude: -74.0059)! - 58.48) < 0.01)
precondition(headingError(bearing: 1, heading: 359) == 2)
precondition(baselineMonth(epochDay: -14137) == 16199)
precondition(baselineStart(monthIndex: 16199) == -14137)
precondition(verseIndex(month: 12, day: 30) == 359)
precondition(readingMinutes(words: 201) == 2)
