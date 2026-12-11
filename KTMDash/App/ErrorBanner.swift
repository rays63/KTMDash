import SwiftUI

/// One banner shape for every Phase 1 error state: no network, location denied,
/// no route found, GPS lost, terms not accepted, missing API key.
///
/// Always explains what happened and what to do, and never blocks the screen.
struct ErrorBanner: View {

    enum Level {
        case info, warning, error

        var tint: Color {
            switch self {
            case .info:    return Theme.ok
            case .warning: return Theme.warn
            case .error:   return Theme.danger
            }
        }

        var icon: String {
            switch self {
            case .info:    return "info.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .error:   return "xmark.octagon.fill"
            }
        }
    }

    let level: Level
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: level.icon)
                    .foregroundStyle(level.tint)
                    .font(.system(size: 18, weight: .semibold))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.primaryText)
                    Text(message)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(Theme.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(level.tint.opacity(0.12))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.corner)
                .strokeBorder(level.tint.opacity(0.45), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    }
}
