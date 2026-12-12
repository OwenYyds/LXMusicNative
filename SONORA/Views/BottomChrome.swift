import SwiftUI

// MARK: - Tab 定义

enum AppTab: Int, CaseIterable, Identifiable {
    case search
    case library
    case settings

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .search: return "搜索"
        case .library: return "媒体库"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .search: return "magnifyingglass"
        case .library: return "square.stack"
        case .settings: return "gearshape"
        }
    }
}

// MARK: - 底部系统状态

@MainActor
final class BottomChromeModel: ObservableObject {
    /// 打开 App 默认停在媒体库
    @Published var selectedTab: AppTab = .library
    /// 向下滚动时收起为「圆形按钮 + 紧凑迷你播放器 + 搜索」
    @Published var isCollapsed = false
    @Published var showPlayer = false
    /// 点击当前 Tab 时自增，用于让对应页面回到顶部
    @Published var scrollTopToken = UUID()
    /// 每个 Tab 的根页面 token：变化时重建该 Tab 的导航栈，回到 1 级页面
    @Published var rootTokens: [AppTab: UUID] = [
        .search: UUID(),
        .library: UUID(),
        .settings: UUID(),
    ]
    /// 底部系统实测高度，供内容做安全区内缩
    @Published var chromeHeight: CGFloat = 136
    /// 没有正在播放的歌曲时不收起（收起态中间是迷你播放器，空着会很难看）
    @Published var hasTrack = false

    private var lastOffset: CGFloat = 0
    private var lastCollapseChange = Date.distantPast

    /// 收起态点左侧圆形按钮：只展开，不触发回顶
    func expand() {
        setCollapsed(false)
    }

    func select(_ tab: AppTab) {
        // 无论当前在哪个 Tab、在几级页面，点底部导航都回到该 Tab 的 1 级页面
        selectedTab = tab
        scrollTopToken = UUID()
        rootTokens[tab] = UUID()
        setCollapsed(false)
        lastOffset = 0
    }

    func rootToken(for tab: AppTab) -> UUID {
        rootTokens[tab] ?? UUID()
    }

    /// 由各 Tab 的滚动视图上报
    func reportScrollOffset(_ offset: CGFloat) {
        let delta = offset - lastOffset
        lastOffset = offset

        guard hasTrack else {
            setCollapsed(false)
            return
        }

        // 只有回到顶部才展开；其余情况只按「向下滑动」收起
        if offset <= 8 {
            setCollapsed(false)
            return
        }
        guard delta > 4 else { return }
        setCollapsed(true)
    }

    private func setCollapsed(_ value: Bool) {
        guard value != isCollapsed else { return }
        // 防止来回抖动
        let now = Date()
        guard now.timeIntervalSince(lastCollapseChange) > 0.18 else { return }
        lastCollapseChange = now
        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
            isCollapsed = value
        }
    }
}

// MARK: - 滚动上报

struct ScrollOffsetReporter: ViewModifier {
    let model: BottomChromeModel

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, newValue in
            model.reportScrollOffset(newValue)
        }
    }
}

extension View {
    func trackBottomChrome(_ model: BottomChromeModel) -> some View {
        modifier(ScrollOffsetReporter(model: model))
    }

    /// 给滚动内容留出底部系统的高度，避免最后一行被遮挡
    /// 只接收高度值：折叠状态变化时不会让整个列表重新布局
    func bottomChromeInset(_ height: CGFloat) -> some View {
        contentMargins(.bottom, height + 12, for: .scrollContent)
    }
}

// MARK: - 底部系统

struct BottomChrome: View {
    @ObservedObject var model: BottomChromeModel
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    var namespace: Namespace.ID

    // 参照 Apple Music：Tab 栏比迷你播放器略高
    private let expandedHeight: CGFloat = 60
    private let collapsedHeight: CGFloat = 50

    var body: some View {
        // GlassEffectContainer：让相邻的玻璃形状作为一个整体融合，和系统 Tab 栏观感一致
        GlassEffectContainer(spacing: 10) {
        VStack(spacing: 8) {
            if model.isCollapsed {
                collapsedRow
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            } else {
                if let track = player.current {
                    MiniPlayerPill(
                        track: track,
                        namespace: namespace,
                        isPresented: model.showPlayer,
                        style: .expanded
                    ) {
                        model.showPlayer = true
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                tabBar
                    .transition(.opacity)
            }
        }
        }
        .padding(.horizontal, 12)
        // 贴近屏幕底部（只留出 Home 指示条的空间）
        .padding(.bottom, 14)
        .ignoresSafeArea(edges: .bottom)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ChromeHeightKey.self, value: proxy.size.height)
            }
        )
        .onPreferenceChange(ChromeHeightKey.self) { height in
            // 只记录展开态高度，收起时内容底部内缩保持不变，列表不会跳动
            if height > 0, !model.isCollapsed, abs(height - model.chromeHeight) > 1 {
                model.chromeHeight = height
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.88), value: model.isCollapsed)
        .animation(.spring(response: 0.34, dampingFraction: 0.9), value: player.current?.id)
    }

    // MARK: 展开态 Tab 栏

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                        model.select(tab)
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 22, weight: .regular))
                            .frame(height: 26)
                        Text(tab.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(model.selectedTab == tab ? Color(uiColor: .systemBlue) : Color.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: expandedHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: expandedHeight)
        .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
        .glassEffectID("tabBar", in: namespace)
        // 选中项：Apple Music 风格的高亮胶囊，切换时在三个位置之间滑动
        .overlay(alignment: .leading) {
            GeometryReader { proxy in
                let count = CGFloat(AppTab.allCases.count)
                let itemWidth = proxy.size.width / count
                let index = CGFloat(AppTab.allCases.firstIndex(of: model.selectedTab) ?? 0)
                Capsule(style: .continuous)
                    .fill(colorScheme == .dark ? Color.black.opacity(0.38) : Color.black.opacity(0.09))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.0))
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 5, y: 1)
                    .frame(width: max(itemWidth - 10, 0), height: expandedHeight - 12)
                    .offset(x: index * itemWidth + 5, y: 6)
                    .animation(.spring(response: 0.36, dampingFraction: 0.82), value: model.selectedTab)
            }
            .allowsHitTesting(false)
        }
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05))
        )
    }

    // MARK: 收起态

    private var collapsedRow: some View {
        HStack(spacing: 8) {
            circleButton(icon: "square.grid.2x2", label: "展开") {
                model.expand()
            }

            if let track = player.current {
                MiniPlayerPill(
                    track: track,
                    namespace: namespace,
                    isPresented: model.showPlayer,
                    style: .compact
                ) {
                    model.showPlayer = true
                }
            } else {
                Spacer(minLength: 0)
            }

            circleButton(icon: "magnifyingglass", label: "搜索") {
                model.select(.search)
            }
        }
        .frame(height: collapsedHeight)
    }

    private func circleButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: collapsedHeight, height: collapsedHeight)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct ChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - 迷你播放器（两种形态）

struct MiniPlayerPill: View {
    enum Style {
        case expanded
        case compact
    }

    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    let track: MusicTrack
    var namespace: Namespace.ID?
    let isPresented: Bool
    let style: Style
    let onTap: () -> Void

    private var coverSize: CGFloat { style == .expanded ? 40 : 30 }
    private var cornerRadius: CGFloat { style == .expanded ? 10 : 7 }
    private var height: CGFloat { style == .expanded ? 52 : 46 }

    var body: some View {
        HStack(spacing: style == .expanded ? 12 : 10) {
            cover

            VStack(alignment: .leading, spacing: 1) {
                Text(track.name)
                    .font(.system(size: style == .expanded ? 19 : 15, weight: .semibold))
                    .lineLimit(1)
                Text(track.singer)
                    .font(.system(size: style == .expanded ? 16 : 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if style == .expanded {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) {
                        playPauseButton(size: 22)
                        nextButton(size: 20)
                    }
                    playPauseButton(size: 22)
                }
            } else {
                playPauseButton(size: 19)
            }
        }
        .padding(.leading, style == .expanded ? 8 : 8)
        .padding(.trailing, 10)
        .frame(height: height)
        .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
        .overlay(alignment: .bottom) {
            if style == .expanded {
                GeometryReader { proxy in
                    Capsule()
                        .fill(AM.accent.opacity(0.85))
                        .frame(width: max(0, proxy.size.width * player.progress), height: 2)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .clipShape(Capsule(style: .continuous))
                .allowsHitTesting(false)
            }
        }
        .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.05)))
        .contentShape(Capsule(style: .continuous))
        .onTapGesture(perform: onTap)
    }

    @ViewBuilder
    private var cover: some View {
        let image = TrackCover(track: track, size: coverSize, cornerRadius: cornerRadius)
        if let namespace {
            image.matchedGeometryEffect(id: "nowPlayingCover", in: namespace, isSource: !isPresented)
        } else {
            image
        }
    }

    private func playPauseButton(size: CGFloat) -> some View {
        Button {
            player.toggle()
        } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 42, height: 42)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
    }

    private func nextButton(size: CGFloat) -> some View {
        Button {
            Task { await coordinator.next() }
        } label: {
            Image(systemName: "forward.fill")
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 42, height: 42)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("下一首")
    }
}
