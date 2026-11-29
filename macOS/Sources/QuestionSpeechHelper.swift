import Foundation

extension NSBQuestion {
    /// Builds the official competition dictation script including stem and choices W, X, Y, Z
    public var spokenText: String {
        var script = "\(format.replacingOccurrences(of: "_", with: " ")). \(stem)"
        
        if !choices.isEmpty {
            script += "\n"
            for key in ["W", "X", "Y", "Z"] {
                if let val = choices[key], !val.isEmpty {
                    script += ". Option \(key): \(val)"
                }
            }
        }
        return script
    }
}
