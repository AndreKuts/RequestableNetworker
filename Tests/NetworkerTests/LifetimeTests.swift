import Foundation
import Networker
import Testing

#if os(macOS)
    @Suite(.timeLimit(.minutes(1)))
#endif
struct LifetimeTests {
    private final class SessionObserver: NSObject, URLSessionDelegate {
        let invalidations = AsyncStream<ObjectIdentifier>.makeStream()

        func urlSession(_ session: URLSession, didBecomeInvalidWithError error: Error?) {
            invalidations.continuation.yield(ObjectIdentifier(session.delegateQueue))
        }
    }

    private final class Probe: Sendable {
        let released: AsyncStream<Bool>.Continuation

        init(_ released: AsyncStream<Bool>.Continuation) {
            self.released = released
        }

        deinit {
            released.yield(true)
            released.finish()
        }
    }

    @Test func releasingLastOwnerInvalidatesTheSessionOnTheDelegateQueue() async {
        let observer = SessionObserver()
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        var events = observer.invalidations.stream.makeAsyncIterator()
        autoreleasepool {
            let client = Networker(configuration: .ephemeral, delegate: observer, delegateQueue: queue)
            withExtendedLifetime(client) {}
        }
        let callbackQueue = await events.next()
        #expect(callbackQueue == ObjectIdentifier(queue))
        observer.invalidations.continuation.finish()
    }

    @Test func clientKeepsValidationAliveUntilLastOwnerIsReleased() async {
        let (events, released) = AsyncStream<Bool>.makeStream()
        weak var weakProbe: Probe?
        var client: Networker? = autoreleasepool {
            let probe = Probe(released)
            weakProbe = probe
            return Networker(isCertificateValid: { [probe] _ in withExtendedLifetime(probe) { false } })
        }
        withExtendedLifetime(client) { #expect(weakProbe != nil) }
        client = nil
        var iterator = events.makeAsyncIterator()
        let didRelease = await iterator.next()
        #expect(didRelease == true)
    }
}
