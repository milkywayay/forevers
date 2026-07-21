import Foundation
import Combine

enum PublisherAsyncError: Error {
    case finishedWithoutValue
}

extension Publisher {
    func async() async throws -> Output {
        try await withCheckedThrowingContinuation { continuation in
            var cancellable: AnyCancellable?
            var didResume = false
            cancellable = self
                .sink(
                    receiveCompletion: { completion in
                        switch completion {
                        case .finished:
                            // 若流在无值的情况下结束，避免 continuation 永久挂起
                            if !didResume {
                                didResume = true
                                continuation.resume(throwing: PublisherAsyncError.finishedWithoutValue)
                            }
                        case .failure(let error):
                            if !didResume {
                                didResume = true
                                continuation.resume(throwing: error)
                            }
                        }
                        cancellable?.cancel()
                    },
                    receiveValue: { value in
                        if !didResume {
                            didResume = true
                            continuation.resume(returning: value)
                        }
                        cancellable?.cancel()
                    }
                )
        }
    }
}
