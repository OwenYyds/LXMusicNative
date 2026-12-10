import SwiftUI

/// Apple Music 风格的视觉基座。
/// 只放颜色、尺寸、排版等设计令牌，方便后续各页面统一替换。
enum AM {
    /// Apple Music 主题红
    static let accent = Color(red: 0.98, green: 0.19, blue: 0.28)

    /// 封面圆角（列表 / 迷你播放器）
    static let coverCorner: CGFloat = 6
    /// 大封面圆角（播放页）
    static let largeCoverCorner: CGFloat = 10
    /// 列表封面尺寸
    static let rowCoverSize: CGFloat = 48
    /// 迷你播放器封面尺寸
    static let miniCoverSize: CGFloat = 40
    /// 页面左右边距
    static let screenPadding: CGFloat = 16
    /// 迷你播放器高度
    static let miniPlayerHeight: CGFloat = 56

    static let hairline = Color(uiColor: .separator)

    /// 列表主标题
    static func title(_ size: CGFloat = 17) -> Font {
        .system(size: size, weight: .semibold)
    }

    /// 列表副标题
    static func subtitle(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .regular)
    }
}

/// Apple Music 风格的分组标题
struct AMSectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 22, weight: .bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AM.screenPadding)
            .padding(.top, 18)
            .padding(.bottom, 8)
            .textCase(nil)
    }
}

/// Apple Music 风格的细分割线
struct AMHairline: View {
    var body: some View {
        Rectangle()
            .fill(AM.hairline)
            .frame(height: 0.5)
    }
}

// MARK: - 正在播放指示器

/// Apple Music 风格的「正在播放」动画指示器：三根跳动的竖条
struct NowPlayingBars: View {
    var isPlaying: Bool
    var tint: Color = AM.accent
    var size: CGFloat = 15

    private let phases: [Double] = [0.0, 0.6, 1.2]

    var body: some View {
        TimelineView(.animation(minimumInterval: isPlaying ? 0.09 : 3600, paused: !isPlaying)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: size * 0.14) {
                ForEach(Array(phases.enumerated()), id: \.offset) { index, phase in
                    Capsule()
                        .fill(tint)
                        .frame(width: size * 0.22, height: height(index: index, time: time))
                }
            }
            .frame(width: size, height: size, alignment: .bottom)
        }
        .accessibilityLabel(isPlaying ? "正在播放" : "已暂停")
    }

    private func height(index: Int, time: Double) -> CGFloat {
        guard isPlaying else {
            // 暂停时保持一个静态的短条形态
            let base: [CGFloat] = [0.45, 0.7, 0.55]
            return size * base[index]
        }
        let value = sin(time * (3.2 + Double(index) * 0.7) + phases[index])
        let normalized = (value + 1) / 2      // 0...1
        return size * (0.3 + 0.7 * CGFloat(normalized))
    }
}

// MARK: - Play / Shuffle

/// Apple Music 列表页顶部的「播放 / 随机播放」按钮组
struct AMPlayShuffleBar: View {
    var playTitle: String = "播放"
    var shuffleTitle: String = "随机播放"
    var isEnabled: Bool = true
    let onPlay: () -> Void
    let onShuffle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            button(icon: "play.fill", title: playTitle, action: onPlay)
            button(icon: "shuffle", title: shuffleTitle, action: onShuffle)
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }

    private func button(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Color.primary.opacity(0.07), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 条件修饰符

extension View {
    /// 按条件应用修饰符，用于「同一个页面在不同入口下显示不同导航元素」
    @ViewBuilder
    func applyIf<T: View>(_ condition: Bool, transform: (Self) -> T) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
}
