public import HTTP
public import HTTP_Client

extension Amazon.S3.Client {
    /// Why a call did not give its answer.
    public enum Error: Swift.Error, Sendable, Equatable {
        /// The request did not get an answer.
        case unreachable(HTTP.Client.Error)

        /// The bucket answered with another status than the call expects, with the start of its own words.
        case refused(status: Int, words: String)

        /// The answer was not what the call asked for: fewer or more bytes, or no size.
        case unreadable
    }
}
