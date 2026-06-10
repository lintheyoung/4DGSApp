import Foundation

enum CSVWriter {
    static func write(headers: [String], rows: [[String]], to url: URL) throws {
        var output = headers.map(escape).joined(separator: ",") + "\n"
        for row in rows {
            output += row.map(escape).joined(separator: ",") + "\n"
        }
        try output.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func escape(_ field: String) -> String {
        let needsQuotes = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        return needsQuotes ? "\"\(escaped)\"" : escaped
    }
}
