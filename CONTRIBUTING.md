# Contributing to Networker

Keep the package small, source-compatible and usable from concurrent Swift tasks. Discuss API
breaks, platform changes and new dependencies before implementation.

## Terms and contracts

| Term         | Meaning                                                                      |
| ------------ | ---------------------------------------------------------------------------- |
| Client       | A `Networker` instance that owns a foreground session.                       |
| Origin       | The HTTPS host and effective port. Port 443 is the default.                  |
| Request      | An `HTTPRequest<Response>` with a path or absolute URL and a result type.    |
| Modifier     | An asynchronous closure applied to the original request before each attempt. |
| Response     | An `HTTPResponse<Value>` containing the value and final HTTP metadata.       |
| Retry policy | A `RetryPolicy` that limits attempts and delays for transient GET failures.  |
| Trust policy | The synchronous decision supplied to `SSLDelegate`.                          |

Validate the encoded HTTPS destination and each redirect, including delegate rewrites. Preserve system
trust evaluation when adding certificate checks. Cover rejected destinations without contacting a server.
Keep 204 and 205 responses empty. Review [HTTP semantics](https://www.rfc-editor.org/rfc/rfc9110.html)
before changing method, response or retry behavior.

Reject duplicate header names regardless of case. Keep transport, HTTP status and decoding errors distinct.
Validate status before handling an empty body. Keep redirect checks on the task delegate. Require explicit
approval for a redirect to another HTTPS host or effective port. Test cancellation during preparation,
transfer and retries. Exercise the full redirect chain when testing retries, including a return to GET
after a write. Keep policies sendable and exclude sensitive data from diagnostics.

## Code and documentation

Use English for code and technical prose. Preserve licenses, localized strings and intentional multilingual
test data. Follow Swift API Design Guidelines. Use four spaces, 110 columns, ordered imports and at most one
blank line. Use UpperCamelCase for types and lowerCamelCase for members and locals. Prefer immutable state.

Order declarations by imports, type documentation, nested types, static members, properties, initialization,
public operations and private helpers. Keep related conformances together. Preserve initialization order.
Explain constraints and ownership with short sentences. Document public contracts with `///` and use double
backticks for DocC symbol links. Omit file banners and redundant section markers.

Use a single Markdown title, sentence case headings, aligned tables and fenced code with a language. Name
the relevant release or working tree for new features. Keep examples in [Examples](Examples) on the public
API and use reserved example domains. Never log request fields, payloads or arbitrary errors.

## Tests and examples

Use Swift Testing with suites named after the subject and a `Tests` suffix. Name tests for observable
outcomes. Reproduce a defect before changing behavior and retain the regression test.
Use local URL protocols, per-request state and explicit signals instead of live networks, shared mutable
handlers or delays. Cancel outstanding tasks and invalidate test-owned sessions.

## Automated checks

Use Swift 6.2 or later. The manifest selects Swift 6 language mode for both targets. Run from the
repository root with the selected Xcode toolchain and an isolated scratch directory.

```sh
scratch=$(mktemp -d)
xcrun swift format lint --strict --recursive Package.swift Sources Tests \
    Examples/Package.swift Examples/Sources Benchmarks
xcrun swift build --scratch-path "$scratch"
xcrun swift test --scratch-path "$scratch" --sanitize thread -Xswiftc -warnings-as-errors
xcrun swift test --scratch-path "$scratch" -c release -Xswiftc -warnings-as-errors
bin=$(xcrun swift build --scratch-path "$scratch" -c release --show-bin-path)
xcrun swiftc -swift-version 6 -typecheck -I "$bin" -I "$bin/Modules" Benchmarks/Benchmark.swift
xcrun swiftc -swift-version 6 -typecheck -warnings-as-errors -parse-as-library \
    -default-isolation MainActor -I "$bin" -I "$bin/Modules" Examples/Sources/CatalogExample/*.swift
xcrun swift run --package-path Examples --scratch-path "$scratch/examples" -c release \
    -Xswiftc -warnings-as-errors CatalogExample
xcodebuild docbuild -scheme Networker -destination 'platform=macOS' \
    -derivedDataPath "$scratch/docs" OTHER_DOCC_FLAGS="--warnings-as-errors"
git diff --check
```

Use `xcrun simctl list devices available` to choose an installed simulator. Set `SIMULATOR_ID` to its UUID.

```sh
xcodebuild -scheme Networker -configuration Debug -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -derivedDataPath "$scratch/ios" CODE_SIGNING_ALLOWED=NO test
```

[CI](.github/workflows/ci.yml) checks pull requests and pushes to main. Two jobs run in parallel on
Intel Macs. One runs the full suite and the [offline client](Examples/README.md) on Swift 6.2 with
Xcode 26.0.1, then tests on the iOS simulator with Xcode 26.6. The other uses Xcode 26.6 for strict
lint, Thread Sanitizer, Release tests, client checks with main actor isolation and documentation.

## Release checks

Update the [release notes](CHANGELOG.md) and migration guide when changing public API. Compare the
example output with its README. Verify the package from a clean copy of the proposed release files.
Before tagging, check that the reviewed tree matches the commit and that both CI jobs passed.
Tag that exact commit with a semantic version such as `2.0.0`. Tags do not trigger a second CI run.

## Performance checks

Use the Release build and variables above with Xcode 27.3 and its Swift Build engine. The benchmark links
the library as an external client. Each process runs ten warm-up batches followed by 101 timed batches of
500 operations per case. It verifies the output and reports nanoseconds per operation. Compare the median
and p95 of batch averages under the same conditions. Peak resident memory covers the entire process.

```sh
xcrun swiftc -swift-version 6 -O -I "$bin" -L "$bin" -lNetworker Benchmarks/Benchmark.swift \
    -o "$scratch/benchmark"
for run in 1 2 3; do
    /usr/bin/time -l "$scratch/benchmark"
done
```

For build comparisons use separate scratch directories for each run and configuration. Time the first build,
an unchanged rebuild, a rebuild after an identical comment edit in a disposable source copy, the full test
command and a subsequent `swift test --skip-build`. Record toolchain, SDK, hardware, ranges and cache state.

## Manual review

Review tracked and new files, API changes, documentation links, migration examples, privacy and session
ownership. Check response ordering and cancellation under concurrency. Verify that diagnostics are addressed
at their source and identify any platform or toolchain combination that could not run. Preserve generated
workspace files and let SwiftPM manage resolution. The package currently has no external dependencies.
