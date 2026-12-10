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
