public import Amazon_S3
import Amazon_Signature
public import Byte
import HTTP
import HTTP_Client
import IETF_RFC_3986
import IETF_RFC_9110

extension Amazon.S3.Client {
    /// The answer to one signed message.
    func answer(_ message: Amazon.S3.Message, content: [Byte]? = nil) async throws(Error) -> IETF.RFC.`9110`.Message.Response<[Byte]> {
        let request = IETF.RFC.`9110`.Message.Request<[Byte]>(
            method: IETF.RFC.`9110`.Method(rawValue: message.method),
            target: .resource(IETF.RFC.`3986`.URI(unchecked: message.address)),
            headers: .init(message.headers.map { IETF.RFC.`9110`.Field(name: .init(unchecked: $0.name), value: .init(unchecked: $0.value)) }),
            content: content
        )
        do throws(HTTP.Client.Error) {
            return try await client.send(request)
        } catch {
            throw .unreachable(error)
        }
    }

    static func refusal(_ response: IETF.RFC.`9110`.Message.Response<[Byte]>) -> Error {
        .refused(status: Int(response.status.code), words: String(decoding: (response.content ?? []).prefix(300).map(\.bitPattern), as: UTF8.self))
    }

    var moment: Amazon.Signature.Moment {
        Amazon.Signature.Moment(seconds: now())
    }

    /// The size in bytes of the object at `key`, or nil when the bucket has no object there.
    public func size(of key: String) async throws(Error) -> Int? {
        let response = try await answer(.size(of: key, in: bucket, at: moment, credential: credential))
        let status = Int(response.status.code)
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw Self.refusal(response) }
        let length = response.headers.first { $0.name.description.lowercased() == "content-length" }?.value.description
        guard let size = length.flatMap({ Int($0) }) else { throw .unreadable }
        return size
    }

    /// `count` bytes of the object at `key`, from the byte at `offset`.
    public func read(_ key: String, from offset: Int, count: Int) async throws(Error) -> [Byte] {
        let response = try await answer(.read(key, from: offset, count: count, in: bucket, at: moment, credential: credential))
        guard Int(response.status.code) == 206 else { throw Self.refusal(response) }
        guard let bytes = response.content, bytes.count == count else { throw .unreadable }
        return bytes
    }

    /// The whole object at `key`, or nil when the bucket has no object there.
    public func read(_ key: String) async throws(Error) -> [Byte]? {
        let response = try await answer(.read(key, in: bucket, at: moment, credential: credential))
        let status = Int(response.status.code)
        if status == 404 { return nil }
        guard status == 200 else { throw Self.refusal(response) }
        return response.content ?? []
    }

    /// Puts `bytes` under `key`, in place of what is there.
    public func write(_ bytes: [Byte], to key: String) async throws(Error) {
        let payload = Amazon.Signature.digest(bytes.map(\.bitPattern))
        let response = try await answer(.write(to: key, payload: payload, in: bucket, at: moment, credential: credential), content: bytes)
        guard (200..<300).contains(Int(response.status.code)) else { throw Self.refusal(response) }
    }

    /// Removes the object at `key`; an object that is not there is removed already.
    public func remove(_ key: String) async throws(Error) {
        let response = try await answer(.removal(of: key, in: bucket, at: moment, credential: credential))
        let status = Int(response.status.code)
        guard (200..<300).contains(status) || status == 404 else { throw Self.refusal(response) }
    }

    /// Makes the bucket; a bucket that this key already owns stays as it is.
    public func create() async throws(Error) {
        let response = try await answer(.creation(of: bucket, at: moment, credential: credential))
        let status = Int(response.status.code)
        guard (200..<300).contains(status) || status == 409 else { throw Self.refusal(response) }
    }

    /// A ticket for a browser to put an object of exactly `size` bytes at `key`, good for `lasting` seconds
    /// from now. After the post the bucket sends the browser to `redirect`.
    public func ticket(for key: String, size: Int, redirect: String, lasting: Int) -> Amazon.S3.Ticket {
        let start = now()
        return Amazon.S3.Ticket(
            for: key,
            size: size,
            in: bucket,
            redirect: redirect,
            expiry: Amazon.Signature.Moment(seconds: start + lasting),
            at: Amazon.Signature.Moment(seconds: start),
            credential: credential
        )
    }
}
