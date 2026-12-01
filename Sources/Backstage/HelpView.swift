import SwiftUI

struct HelpView: View {

    @ObservedObject var controller: StatusBarController
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Backstage")
                        .font(.title2.bold())
                    Text("Clear the clutter, keep the icons you rely on.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                StepRow(number: 1,
                        title: "Choose your icons",
                        detail: "Hold ⌘ and drag the eye so it sits just to the right of the icons you want hidden. The thin line marks the edge, and everything to its left hides — including icons you drag there later.")
                StepRow(number: 2,
                        title: "Hide them",
                        detail: "Click the eye icon in the menu bar. Every icon to the left of the line slides out of sight, and the line goes with them.")
                StepRow(number: 3,
                        title: "Bring them back",
                        detail: "Click the eye again and all of them reappear. The eye itself never moves, so it is always clickable — right-click it for options and Quit.")
            }

            Divider()

            Toggle("Collapse the hidden section again after \(Int(controller.autoHideDelay)) seconds",
                   isOn: $controller.autoHideEnabled)
                .toggleStyle(.checkbox)

            HStack {
                Button(controller.isCollapsed ? "Show Hidden Icons" : "Hide Icons") {
                    controller.toggle()
                }
                Spacer()
                Button("Done", action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 470)
    }
}

private struct StepRow: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "\(number).circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
