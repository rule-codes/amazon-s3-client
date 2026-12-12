# amazon-s3-client

The client of a bucket of Amazon S3 is now in [amazon-s3](https://github.com/rule-codes/amazon-s3), the package for Amazon S3. A vendor's API is one package named for the vendor. Use amazon-s3: `Amazon.S3.API` is the root of its interfaces, and the product `Amazon S3 HTTP Client` with the trait `HTTPClient` gives `Amazon.S3.client(bucket:credential:now:over:)`, which sets the bucket's origin and signs each request.

## Laws

- The product `Amazon S3 Client` adds nothing. It exports the products `Amazon S3` and `Amazon S3 HTTP Client` of amazon-s3, with the trait `HTTPClient`.
