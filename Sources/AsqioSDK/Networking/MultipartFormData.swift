import Foundation

/// multipart/form-data のリクエストボディ
struct MultipartFormData {
    private let boundary = "asqio-\(UUID().uuidString)"
    private var parts = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    var data: Data { parts + Data("--\(boundary)--\r\n".utf8) }

    mutating func append(_ value: String, name: String) {
        append(Data(value.utf8), headers: ["Content-Disposition: form-data; name=\"\(escape(name))\""])
    }

    mutating func append(_ file: Data, name: String, filename: String, contentType: String) {
        append(file, headers: [
            "Content-Disposition: form-data; name=\"\(escape(name))\"; filename=\"\(escape(filename))\"",
            "Content-Type: \(contentType)"
        ])
    }

    private mutating func append(_ content: Data, headers: [String]) {
        let head = ["--\(boundary)"] + headers + ["", ""]
        parts.append(Data(head.joined(separator: "\r\n").utf8))
        parts.append(content)
        parts.append(Data("\r\n".utf8))
    }

    /// 名前に引用符や改行があっても、ヘッダーが壊れないようにする
    private func escape(_ name: String) -> String {
        name.replacingOccurrences(of: "\"", with: "%22")
            .replacingOccurrences(of: "\r", with: "%0D")
            .replacingOccurrences(of: "\n", with: "%0A")
    }
}
