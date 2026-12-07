public import Amazon_S3
public import Amazon_Signature
public import HTTP
public import HTTP_Client

extension Amazon.S3 {
    /// One bucket, reached over an HTTP client with one access key. It keeps nothing between calls.
    public struct Client: Sendable {
        public let client: HTTP.Client
        public let bucket: Bucket
        let credential: Amazon.Signature.Credential
        let now: @Sendable () -> Int

        /// - Parameters:
        ///   - client: takes an answer as large as the largest range that is read.
        ///   - now: the moment, in seconds since 1970; every request is signed at it.
        public init(client: HTTP.Client, bucket: Bucket, credential: Amazon.Signature.Credential, now: @escaping @Sendable () -> Int) {
            self.client = client
            self.bucket = bucket
            self.credential = credential
            self.now = now
        }
    }
}
