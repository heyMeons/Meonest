import Foundation

/// 邮箱地址的**宽松**格式检查。
///
/// 只用来挡住明显打错的输入、省掉一次没意义的往返，**不是校验**——真正的判定在服务端
/// 和 Buttondown 那边（它还有一次性邮箱与保留域名的永久黑名单）。写严了只会误伤合法地址：
/// 真实世界的邮箱地址比大多数人以为的宽松得多。
enum EmailAddressCheck {
    /// RFC 5321 的地址上限，和服务端那道校验保持同一个数字。
    static let maximumLength = 254

    static func looksValid(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= maximumLength else { return false }
        guard !value.contains(" ") else { return false }

        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = parts[0]
        let domain = parts[1]
        guard !local.isEmpty, !domain.isEmpty else { return false }
        // 域名至少要有一个点，且点不在两端。
        guard domain.contains("."), domain.first != ".", domain.last != "." else { return false }
        return true
    }
}

enum SubscriptionOutcome: Equatable {
    /// 新建成功。Buttondown 会先发一封确认邮件，用户点了才算数。
    case created
    /// 这个邮箱已经在名单里。对用户来说不是错误，照成功收场。
    case alreadySubscribed
}

protocol SubscriptionSubmitting {
    func submit(email: String, firstLaunchDate: Date?) async throws -> SubscriptionOutcome
}

typealias SubscriptionRequestLoader = (URLRequest) async throws -> (Data, URLResponse)

struct NoopSubscriptionSubmitter: SubscriptionSubmitting {
    init() {}

    func submit(email: String, firstLaunchDate: Date?) async throws -> SubscriptionOutcome {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard EmailAddressCheck.looksValid(trimmed) else {
            throw SubscriptionError.invalidEmail
        }
        throw SubscriptionError.httpStatus(503)
    }
}

/// Live external network submission has been neutralized; validates email format locally and
/// immediately returns a local unavailable result without creating any `URLRequest`.
final class WebsiteSubscriptionSubmitter: SubscriptionSubmitting {
    static let requestTimeout: TimeInterval = 15
    static let clientHeaderField = "X-Tungsten-Client"
    static let clientHeaderValue = "app"

    init(session: URLSession = .shared) {}

    init(loader: @escaping SubscriptionRequestLoader) {}

    func submit(email: String, firstLaunchDate: Date?) async throws -> SubscriptionOutcome {
        try await NoopSubscriptionSubmitter().submit(email: email, firstLaunchDate: firstLaunchDate)
    }

    static func dayString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

enum SubscriptionError: LocalizedError, Equatable {
    case invalidEmail
    case invalidResponse
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidEmail:
            return String(localized: "The email address is not valid.")
        case .invalidResponse:
            return String(localized: "The subscription server returned an invalid response.")
        case .httpStatus(let status):
            return String(format: String(localized: "The subscription server returned status code %d."), status)
        }
    }
}

struct SubscriptionSubmitPresentation: Equatable {
    let title: String
    let isEnabled: Bool
}

/// 在飞守卫。和检查更新那个 `UpdateCheckMenuState` 是同一套路：
/// 连点两下不能发两次请求。
struct SubscriptionSubmitState {
    private(set) var isSubmitting = false

    var presentation: SubscriptionSubmitPresentation {
        if isSubmitting {
            return SubscriptionSubmitPresentation(title: String(localized: "Submitting…"), isEnabled: false)
        }
        return SubscriptionSubmitPresentation(title: String(localized: "Subscribe"), isEnabled: true)
    }

    mutating func begin() -> Bool {
        guard !isSubmitting else { return false }
        isSubmitting = true
        return true
    }

    mutating func finish() {
        isSubmitting = false
    }
}

/// 订阅结果的**文案单一来源**，纯值类型、可单测。
struct SubscriptionAlertContent: Equatable {
    let title: String
    let message: String
    let isWarning: Bool
    /// 只有真正写进名单了才算数：调用方据此决定要不要把「已订阅」记到本地。
    let didSubscribe: Bool

    init(title: String, message: String, isWarning: Bool = false, didSubscribe: Bool = false) {
        self.title = title
        self.message = message
        self.isWarning = isWarning
        self.didSubscribe = didSubscribe
    }

    init(outcome: SubscriptionOutcome) {
        switch outcome {
        case .created:
            self.init(
                title: String(localized: "Subscribed"),
                // 双重确认的流程，不点确认信是不会真正进名单的，所以这句必须说出来，
                // 否则用户会以为已经完事了。**垃圾邮件那半句同样不能省**：2026-08-25
                // 小红书 / B 站有用户反馈收不到确认信，而实测信都投递成功了——
                // 人没在收件箱看到。**Gmail 那半句同样不能省**：确认信带 List-Unsubscribe 头
                // （为 QQ 加的），Gmail 会据此归进「推广」标签页，收件箱和垃圾箱都看不到。
                // 官网侧同一句话已经同步（functions/_lib/i18n.js）。
                message: String(localized: "Check your inbox and click the confirmation link to finish subscribing. If it is not there, check your spam folder, or the Promotions tab in Gmail."),
                didSubscribe: true
            )
        case .alreadySubscribed:
            self.init(
                title: String(localized: "You’re Already Subscribed"),
                message: String(localized: "This address is already on the list. Your license will be sent straight to it."),
                didSubscribe: true
            )
        }
    }

    static let invalidEmail = SubscriptionAlertContent(
        title: String(localized: "Invalid Email Address"),
        message: String(localized: "Check whether there is a typo."),
        isWarning: true
    )

    static let failure = SubscriptionAlertContent(
        title: String(localized: "Can’t Subscribe Right Now"),
        message: String(localized: "Check your network connection and try again."),
        isWarning: true
    )
}
