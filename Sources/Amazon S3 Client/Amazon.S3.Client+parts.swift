public import Amazon_S3
import Amazon_Signature
public import Byte
import IETF_RFC_9110

extension Amazon.S3.Client {
    public func start(_ key: String) async throws(Error) -> Amazon.S3.Upload {
        let response = try await answer(.start(key, in: bucket, at: moment, credential: credential))
        guard (200..<300).contains(Int(response.status.code)) else { throw Self.refusal(response) }
        guard let upload = Amazon.S3.Upload(key: key, reply: Self.text(response)) else { throw .unreadable }
        return upload
    }

    public func send(_ bytes: [Byte], part number: Int, of upload: Amazon.S3.Upload) async throws(Error) -> String {
        let payload = Amazon.Signature.digest(bytes.map(\.bitPattern))
        let response = try await answer(.part(number, of: upload, payload: payload, in: bucket, at: moment, credential: credential), content: bytes)
        guard (200..<300).contains(Int(response.status.code)) else { throw Self.refusal(response) }
        guard let tag = response.headers.first(where: { $0.name.description.lowercased() == "etag" })?.value.description, !tag.isEmpty else {
            throw .unreadable
        }
        return tag
    }

    public func finish(_ upload: Amazon.S3.Upload, tags: [String]) async throws(Error) {
        let body = Amazon.S3.Upload.completion(of: tags).utf8.map { Byte($0) }
        let payload = Amazon.Signature.digest(body.map(\.bitPattern))
        let response = try await answer(.finish(upload, payload: payload, in: bucket, at: moment, credential: credential), content: body)
        guard (200..<300).contains(Int(response.status.code)), !Amazon.S3.Upload.refused(Self.text(response)) else { throw Self.refusal(response) }
    }

    public func abandon(_ upload: Amazon.S3.Upload) async throws(Error) {
        let response = try await answer(.abandon(upload, in: bucket, at: moment, credential: credential))
        let status = Int(response.status.code)
        guard (200..<300).contains(status) || status == 404 else { throw Self.refusal(response) }
    }

    public func link(to key: String, lasting seconds: Int) -> Amazon.S3.Link {
        Amazon.S3.Link(to: key, in: bucket, lasting: seconds, at: moment, credential: credential)
    }

    static func text(_ response: IETF.RFC.`9110`.Message.Response<[Byte]>) -> String {
        String(decoding: (response.content ?? []).map(\.bitPattern), as: UTF8.self)
    }
}
