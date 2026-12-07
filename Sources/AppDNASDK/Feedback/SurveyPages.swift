import Foundation

/// Several survey questions on one screen.
///
/// Consecutive VISIBLE questions with the same `page` number share a screen; a question with no page has a screen of
/// its own, and two runs of the same number split by another page are two screens. Grouping is over the visible
/// questions, so a follow-up revealed by an answer on the same screen joins that screen. The shared fixture
/// `dto_parsing/survey_question_pages` pins this on every platform (Android `SurveyPages`, the console's
/// `survey-pages.ts`).
enum SurveyPages {
    /// The end (exclusive) of the screen that starts at `start`.
    static func end(_ questions: [SurveyQuestion], from start: Int) -> Int {
        guard start >= 0, start < questions.count else { return max(0, start) }
        guard let p = questions[start].pageNumber else { return start + 1 }
        var e = start + 1
        while e < questions.count, questions[e].pageNumber == p { e += 1 }
        return e
    }

    /// The index each screen starts at, in order.
    static func starts(_ questions: [SurveyQuestion]) -> [Int] {
        var out: [Int] = []
        var i = 0
        while i < questions.count {
            out.append(i)
            i = end(questions, from: i)
        }
        return out
    }

    /// The start of the screen holding question `index` (0 when there are no questions).
    static func start(_ questions: [SurveyQuestion], containing index: Int) -> Int {
        starts(questions).last(where: { $0 <= index }) ?? 0
    }

    /// The screen holding question `index`, as a range of question indexes.
    static func range(_ questions: [SurveyQuestion], containing index: Int) -> Range<Int> {
        let s = start(questions, containing: index)
        return s..<max(s, end(questions, from: s))
    }
}
