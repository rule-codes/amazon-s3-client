import Amazon_S3_Client
import Byte
import HTTP
import HTTP_Client
import IETF_RFC_9110
import Synchronization
import Testing

@Suite
struct `Amazon.S3.Client Tests` {
    struct Seen: Equatable {
        var method: String
        var address: String
        var range: String?
        var signed: Bool
    }

    final class Wire: Sendable {
        let seen = Mutex<[Seen]>([])
        let answers: Mutex<[(status: Int, length: String?, body: [UInt8])]>

        init(_ answers: [(status: Int, length: String?, body: [UInt8])]) {
            self.answers = Mutex(answers)
        }

        var client: Amazon.S3.Client {
            let transport = HTTP.Client { [self] request throws(HTTP.Client.Error) in
                let header = { (name: String) in request.headers.first { $0.name.description.lowercased() == name }?.value.description }
                seen.withLock {
                    $0.append(
                        Seen(
                            method: "\(request.method)",
                            address: request.target.reference ?? "",
                            range: header("range"),
                            signed: header("authorization")?.hasPrefix("AWS4-HMAC-SHA256 Credential=key/20130524/us-east-1/s3/aws4_request") == true
                        )
                    )
                }
                guard let answer = answers.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) else { throw .unreachable }
                var headers: IETF.RFC.`9110`.Message.Headers = []
                if let length = answer.length {
                    headers.append(IETF.RFC.`9110`.Field(name: .init(unchecked: "Content-Length"), value: .init(unchecked: length)))
                }
                if (request.target.reference ?? "").contains("partNumber="), answer.status == 200, answer.body.isEmpty {
                    headers.append(IETF.RFC.`9110`.Field(name: .init(unchecked: "ETag"), value: .init(unchecked: "\"tag\"")))
                }
                return IETF.RFC.`9110`.Message.Response(status: .init(answer.status), headers: headers, content: answer.body.map { Byte($0) })
            }
            return Amazon.S3.Client(
                client: transport,
                bucket: Amazon.S3.Bucket(name: "films", host: "store.example"),
                credential: .init(id: "key", secret: "secret"),
                now: { 1_369_353_600 }
            )
        }
    }

    @Test
    func `the size of an object is its content length, and nil when the bucket has none there`() async throws {
        let wire = Wire([(200, "150000000", []), (404, nil, []), (200, nil, []), (403, nil, Array("<Error>no</Error>".utf8))])
        #expect(try await wire.client.size(of: "films/a b.mp4") == 150_000_000)
        #expect(try await wire.client.size(of: "films/none") == nil)
        await #expect(throws: Amazon.S3.Client.Error.unreadable) { try await wire.client.size(of: "films/odd") }
        await #expect(throws: Amazon.S3.Client.Error.refused(status: 403, words: "<Error>no</Error>")) { try await wire.client.size(of: "films/shut") }
        #expect(wire.seen.withLock { $0.first } == Seen(method: "HEAD", address: "https://films.store.example/films/a%20b.mp4", range: nil, signed: true))
    }

    @Test
    func `a range is read whole or not at all`() async throws {
        let wire = Wire([(206, nil, [1, 2, 3]), (206, nil, [1, 2]), (200, nil, [1, 2, 3])])
        #expect(try await wire.client.read("k", from: 5, count: 3).map(\.bitPattern) == [1, 2, 3])
        await #expect(throws: Amazon.S3.Client.Error.unreadable) { try await wire.client.read("k", from: 5, count: 3) }
        await #expect(throws: Amazon.S3.Client.Error.refused(status: 200, words: "\u{1}\u{2}\u{3}")) { try await wire.client.read("k", from: 5, count: 3) }
        #expect(wire.seen.withLock { $0.first } == Seen(method: "GET", address: "https://films.store.example/k", range: "bytes=5-7", signed: true))
    }

    @Test
    func `removing an object that is gone, and making a bucket that is there, are done`() async throws {
        let wire = Wire([(204, nil, []), (404, nil, []), (200, nil, []), (409, nil, []), (500, nil, [])])
        try await wire.client.remove("k")
        try await wire.client.remove("k")
        try await wire.client.create()
        try await wire.client.create()
        await #expect(throws: Amazon.S3.Client.Error.refused(status: 500, words: "")) { try await wire.client.remove("k") }
        await #expect(throws: Amazon.S3.Client.Error.unreachable(.unreachable)) { try await wire.client.remove("k") }
        #expect(wire.seen.withLock { $0.map(\.method) } == ["DELETE", "DELETE", "PUT", "PUT", "DELETE", "DELETE"])
    }

    @Test
    func `a ticket is good from now for as long as it is given`() {
        let ticket = Wire([]).client.ticket(for: "films/k", size: 9, redirect: "https://example.org/back", lasting: 1_800)
        #expect(ticket.address == "https://films.store.example/" && ticket.fields.first?.value == "films/k")
        #expect(ticket.fields.first { $0.name == "x-amz-date" }?.value == "20130524T000000Z")
    }

    @Test
    func `an object is written whole and read back whole, and nil when the bucket has none there`() async throws {
        let wire = Wire([(200, nil, []), (200, nil, [7, 8]), (404, nil, []), (403, nil, [])])
        try await wire.client.write([7, 8].map { Byte($0) }, to: "films/k/0")
        #expect(try await wire.client.read("films/k/0")?.map(\.bitPattern) == [7, 8])
        #expect(try await wire.client.read("films/k/1") == nil)
        await #expect(throws: Amazon.S3.Client.Error.refused(status: 403, words: "")) { try await wire.client.write([], to: "k") }
        #expect(wire.seen.withLock { $0.prefix(2).map(\.method) } == ["PUT", "GET"])
        #expect(wire.seen.withLock { $0.first } == Seen(method: "PUT", address: "https://films.store.example/films/k/0", range: nil, signed: true))
    }

    @Test
    func `an upload in parts gives each part's tag, and a finish that answers 200 with an error is refused`() async throws {
        let started = Array("<InitiateMultipartUploadResult><UploadId>2~abc</UploadId></InitiateMultipartUploadResult>".utf8)
        let failed = Array("<Error><Code>InternalError</Code></Error>".utf8)
        let wire = Wire([(200, nil, started), (200, nil, []), (200, nil, [1]), (200, nil, []), (200, nil, failed), (204, nil, []), (200, nil, [])])
        let upload = try await wire.client.start("films/k")
        #expect(upload == Amazon.S3.Upload(key: "films/k", id: "2~abc"))
        #expect(try await wire.client.send([7].map { Byte($0) }, part: 1, of: upload) == "\"tag\"")
        await #expect(throws: Amazon.S3.Client.Error.unreadable) { try await wire.client.send([7].map { Byte($0) }, part: 2, of: upload) }
        try await wire.client.finish(upload, tags: ["\"tag\""])
        await #expect(throws: Amazon.S3.Client.Error.refused(status: 200, words: "<Error><Code>InternalError</Code></Error>")) {
            try await wire.client.finish(upload, tags: ["\"tag\""])
        }
        try await wire.client.abandon(upload)
        await #expect(throws: Amazon.S3.Client.Error.unreadable) { try await wire.client.start("films/k") }
        #expect(wire.seen.withLock { $0.map(\.method) } == ["POST", "PUT", "PUT", "POST", "POST", "DELETE", "POST"])
        #expect(wire.seen.withLock { $0[1].address } == "https://films.store.example/films/k?partNumber=1&uploadId=2~abc")
    }

    @Test
    func `a link is signed now for as long as it is given`() {
        let address = Wire([]).client.link(to: "films/k", lasting: 900).address
        #expect(address.hasPrefix("https://films.store.example/films/k?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=key%2F20130524"))
        #expect(address.contains("&X-Amz-Date=20130524T000000Z&X-Amz-Expires=900&X-Amz-SignedHeaders=host&X-Amz-Signature="))
    }
}
