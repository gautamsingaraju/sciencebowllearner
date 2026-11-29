import Foundation

/// Repository pattern for loading and querying NSB questions.
/// Questions are packaged directly inside the app bundle Resources.
public final class QuestionRepository: @unchecked Sendable {
    private var questions: [NSBQuestion] = []
    public private(set) var disciplines: [String] = []
    public private(set) var subtopicsByDiscipline: [String: [String]] = [:]

    public init() {
        loadCorpus()
    }

    private func loadCorpus() {
        // 1. First look directly inside App Bundle Resources, test runner working directories, and repo root
        let bundleResourceURL = Bundle.main.url(forResource: "corpus", withExtension: "json")
        let relativePaths = [
            bundleResourceURL,
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("data/corpus.json"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("../data/corpus.json"),
            URL(fileURLWithPath: "/Users/gsingaraju/git/sciencebowllearner/data/corpus.json"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("macOS/build/ScienceBowlLearner.app/Contents/Resources/corpus.json")
        ].compactMap { $0 }

        for path in relativePaths {
            if let data = try? Data(contentsOf: path),
               let decoded = try? JSONDecoder().decode([NSBQuestion].self, from: data),
               !decoded.isEmpty {
                self.questions = decoded
                break
            }
        }

        // Build index
        var discSet = Set<String>()
        var subMap: [String: Set<String>] = [:]

        for q in questions {
            discSet.insert(q.discipline)
            subMap[q.discipline, default: []].insert(q.subtopic)
        }

        self.disciplines = discSet.sorted()
        self.subtopicsByDiscipline = subMap.mapValues { $0.sorted() }
    }

    public func drawQuestion(discipline: String?, subtopic: String?, tier: String?) -> NSBQuestion? {
        let filtered = questions.filter { q in
            if let d = discipline, !d.isEmpty, q.discipline != d { return false }
            if let s = subtopic, !s.isEmpty, q.subtopic != s { return false }
            if let t = tier, !t.isEmpty, q.tier != t { return false }
            return true
        }
        return filtered.randomElement()
    }

    public func findQuestion(byId id: Int) -> NSBQuestion? {
        return questions.first(where: { $0.id == id })
    }
}
