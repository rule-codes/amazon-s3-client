# amazon-s3-client

Use this package when a program keeps objects in a bucket of Amazon S3, or of a store that speaks its protocol, and lets a browser put them there: it writes an object, reads it whole or a range of it, reads its size, removes it, makes the bucket and signs the ticket for a browser's form post. It goes out on an `HTTP.Client` you give it and keeps nothing between calls.

## Laws

- Every request is signed at the moment the client's `now` gives.
- `size(of:)` gives nil only when the bucket says the object is not there.
- `read(_:from:count:)` gives exactly the bytes asked for, or throws.
- `remove(_:)` of an object that is gone, and `create()` of a bucket this key owns, succeed.
- `ticket(for:size:redirect:lasting:)` sends nothing: a browser posts the object itself, and the caller asks for its size afterwards.
