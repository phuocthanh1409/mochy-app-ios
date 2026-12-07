import SwiftUI

private enum MochyAccent: String, CaseIterable, Identifiable {
    case violet = "8B5CF6"
    case blue = "3B82F6"
    case pink = "EC4899"
    case teal = "14B8A6"
    case orange = "F97316"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .violet: return "Tím"
        case .blue: return "Xanh dương"
        case .pink: return "Hồng"
        case .teal: return "Xanh ngọc"
        case .orange: return "Cam"
        }
    }

    var color: Color {
        Color(
            red: Double(Int(rawValue.prefix(2), radix: 16) ?? 0) / 255,
            green: Double(Int(rawValue.dropFirst(2).prefix(2), radix: 16) ?? 0) / 255,
            blue: Double(Int(rawValue.suffix(2), radix: 16) ?? 0) / 255
        )
    }
}

struct SettingsView: View {
    @AppStorage("mochy.accentColor") private var accentHex = MochyAccent.violet.rawValue
    @ObservedObject private var library = LibraryStore.shared
    @State private var showClearHistoryConfirmation = false
    @State private var showAbout = false

    private var selectedAccent: MochyAccent {
        MochyAccent(rawValue: accentHex) ?? .violet
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                    header
                    appearanceSection
                    librarySection
                    aboutSection
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }

            MiniPlayerView()
        }
        .background(Color.black.ignoresSafeArea())
        .tint(selectedAccent.color)
        .confirmationDialog(
            "Xóa toàn bộ lịch sử nghe?",
            isPresented: $showClearHistoryConfirmation,
            titleVisibility: .visible
        ) {
            Button("Xóa lịch sử", role: .destructive) {
                library.clearHistory()
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Thao tác này không thể hoàn tác.")
        }
        .sheet(isPresented: $showAbout) {
            AboutMochyView()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("MOCHY")
                .font(.caption.weight(.heavy))
                .tracking(3)
                .foregroundColor(selectedAccent.color)

            Text("Cài đặt")
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            Text("Tùy chỉnh trải nghiệm nghe nhạc của bạn.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("GIAO DIỆN")

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Màu nhấn")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.white)
                        Text(selectedAccent.title)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 12) {
                        ForEach(MochyAccent.allCases) { accent in
                            Button {
                                accentHex = accent.rawValue
                            } label: {
                                Circle()
                                    .fill(accent.color)
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if accent == selectedAccent {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundColor(.white)
                                        }
                                    }
                                    .overlay {
                                        Circle()
                                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(accent.title)
                        }
                    }
                }
                .padding(16)

                Divider()
                    .overlay(Color.white.opacity(0.08))
                    .padding(.leading, 16)

                HStack(spacing: 12) {
                    Image(systemName: "moon.stars.fill")
                        .font(.title3)
                        .foregroundColor(selectedAccent.color)
                        .frame(width: 34)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Chế độ tối")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.white)
                        Text("Giao diện hiện được tối ưu cho nền tối.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(selectedAccent.color)
                }
                .padding(16)
            }
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("THƯ VIỆN")

            VStack(spacing: 0) {
                settingRow(
                    icon: "heart.fill",
                    title: "Bài yêu thích",
                    value: "\(library.favorites.count) bài"
                )

                rowDivider

                settingRow(
                    icon: "clock.fill",
                    title: "Lịch sử nghe",
                    value: "\(library.history.count) bài"
                )

                rowDivider

                Button {
                    showClearHistoryConfirmation = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "trash")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.red)
                            .frame(width: 34)

                        Text("Xóa lịch sử nghe")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.red)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            Text("Xóa lịch sử không ảnh hưởng đến danh sách yêu thích.")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("THÔNG TIN")

            VStack(spacing: 0) {
                settingRow(
                    icon: "music.note",
                    title: "Mochy",
                    value: "Bản học tập"
                )

                rowDivider

                Button {
                    showAbout = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "info.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundColor(selectedAccent.color)
                            .frame(width: 34)

                        Text("Giới thiệu và giấy phép")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.white)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var footer: some View {
        Text("Mochy iOS là dự án học tập độc lập, không chính thức và không liên kết với YouTube hay Spotify.")
            .font(.caption)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
    }

    private var rowDivider: some View {
        Divider()
            .overlay(Color.white.opacity(0.08))
            .padding(.leading, 62)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.bold))
            .tracking(1.5)
            .foregroundColor(selectedAccent.color)
            .padding(.horizontal, 4)
    }

    private func settingRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundColor(selectedAccent.color)
                .frame(width: 34)

            Text(title)
                .font(.body.weight(.semibold))
                .foregroundColor(.white)

            Spacer()

            Text(value)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .padding(16)
    }
}

private struct AboutMochyView: View {
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "music.note")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(Color(red: 0.55, green: 0.36, blue: 0.96))
                        .frame(width: 72, height: 72)
                        .background(Color.purple.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text("Mochy iOS")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)

                    Text("Dự án học tập cá nhân, viết bằng Swift và SwiftUI, lấy cảm hứng từ ứng dụng Mochy Music trên Android.")
                        .font(.body)
                        .foregroundColor(.secondary)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ghi công")
                            .font(.headline)
                            .foregroundColor(.white)

                        Text("Mochy Music by realidkroo")
                        Text("Mochy iOS by HGPhutJB")
                        Text("Lời bài hát: LRCLIB")
                    }
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    Text("Ứng dụng không chính thức, không được YouTube, Spotify hoặc các tác giả nêu trên xác nhận hay bảo trợ. Phần mềm được cung cấp theo giấy phép GNU GPL phiên bản 3. Không có bảo đảm.")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Link(
                        "Xem giấy phép GNU GPL-3.0",
                        destination: URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .padding(22)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Giới thiệu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .preferredColorScheme(.dark)
    }
}
