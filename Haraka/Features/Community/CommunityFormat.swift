import Foundation

/// Display formats for the community screens, so every screen shows times and counts the same way.
enum CommunityFormat {

    /// "Just now", "5 min", "2 h", "3 d": how long ago a post was made.
    static func age(of date: Date, now: Date) -> String {
        let seconds = max(now.timeIntervalSince(date), 0)
        switch seconds {
        case ..<60:
            return String(localized: "Just now")
        case ..<3_600:
            return String(localized: "\(Int(seconds / 60)) min")
        case ..<86_400:
            return String(localized: "\(Int(seconds / 3_600)) h")
        default:
            return String(localized: "\(Int(seconds / 86_400)) d")
        }
    }

    /// "Sat 18 Oct · 6:00 AM".
    static func eventDate(_ date: Date) -> String {
        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let time = date.formatted(date: .omitted, time: .shortened)
        return "\(day) · \(time)"
    }

    /// "Public group · 1,240 members · Seef".
    static func groupInfo(_ group: CommunityGroup) -> String {
        let privacy = group.isPublic ? String(localized: "Public group") : String(localized: "Private group")
        let members = group.memberCount == 1
            ? String(localized: "1 member")
            : String(localized: "\(group.memberCount.formatted()) members")
        // A group made by a member may have no place.
        return [privacy, members, group.location].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "42 min · 312 kcal · PR: Bench 40 kg".
    static func workoutDetails(_ attachment: WorkoutAttachment) -> String {
        var parts = [
            String(localized: "\(attachment.minutes) min"),
            String(localized: "\(attachment.calories) kcal"),
        ]
        if let record = attachment.personalRecord {
            parts.append(String(localized: "PR: \(record)"))
        }
        return parts.joined(separator: " · ")
    }

    /// The message shared with a post: "Fatima K. on Haraka: …".
    static func shareText(_ post: CommunityPost) -> String {
        let body = post.text.isEmpty
            ? post.attachment.map { String(localized: "Completed \($0.name)") } ?? ""
            : post.text
        return "\(post.authorName) on Haraka: \(body)"
    }
}
