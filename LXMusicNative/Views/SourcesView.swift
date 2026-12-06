import SwiftUI
import UniformTypeIdentifiers

struct SourcesView: View {
    @EnvironmentObject private var sources: SourceManager
    @State private var showImporter = false
    @State private var sourceURL = ""
    @State private var localError: String?
    @State private var showRemoveConfirm = false

    var body: some View {
        NavigationStack {
            List {
                Section("当前音源") {
                    if let stored = sources.stored {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(stored.name)
                                .font(.headline)
                            HStack(spacing: 8) {
                                if !stored.version.isEmpty {
                                    Text(stored.version.hasPrefix("v") ? stored.version : "v\(stored.version)")
                                }
                                if !stored.author.isEmpty { Text(stored.author) }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)

                        if sources.isLoading {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在加载音源…")
                                    .foregroundStyle(.secondary)
                            }
                        } else if let info = sources.info {
                            LabeledContent("支持平台", value: info.supportedPlatforms.map(\.title).joined(separator: " / "))
                            LabeledContent("音质", value: info.qualitySummary.isEmpty ? "未知" : info.qualitySummary)
                            LabeledContent("状态", value: "已加载")
                        } else {
                            Label("未加载", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    } else {
                        ContentUnavailableView(
                            "还没有音源",
                            systemImage: "antenna.radiowaves.left.and.right",
                            description: Text("导入 LX 自定义音源 .js 文件后即可播放")
                        )
                    }
                }

                Section("操作") {
                    Button {
                        showImporter = true
                    } label: {
                        Label("导入 LX 音源 (.js)", systemImage: "square.and.arrow.down")
                    }

                    if sources.stored != nil {
                        Button {
                            Task { await sources.reload() }
                        } label: {
                            Label("重新加载", systemImage: "arrow.clockwise")
                        }
                        .disabled(sources.isLoading)

                        Button(role: .destructive) {
                            showRemoveConfirm = true
                        } label: {
                            Label("移除音源", systemImage: "trash")
                        }
                    }
                }

                Section {
                    TextField("https://…/lxmusic?key=…", text: $sourceURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.callout.monospaced())
                    Button {
                        Task {
                            await sources.importScript(fromRemote: sourceURL)
                            sourceURL = ""
                        }
                    } label: {
                        Label("从链接导入/更换音源", systemImage: "link")
                    }
                    .disabled(!isValidSourceURL || sources.isLoading)
                } header: {
                    Text("通过链接导入")
                } footer: {
                    Text("链接和 key 只保存在本机 App 容器，不会写入工程。导入新音源会自动替换当前音源。")
                }

                Section("说明") {
                    Text("音源只在本地 JavaScriptCore 中运行，仅暴露网络、MD5/AES/RSA 和定时器桥。请只导入你信任、并拥有合法使用权的脚本。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("搜索使用 KW/KG 内置接口；播放地址由你的音源提供。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .contentMargins(.bottom, 90, for: .scrollContent)
            .navigationTitle("音源")
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [UTType(filenameExtension: "js") ?? .plainText]
            ) { result in
                switch result {
                case .success(let url):
                    Task { await sources.importScript(from: url) }
                case .failure(let error):
                    localError = error.localizedDescription
                }
            }
            .confirmationDialog("移除当前音源？", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
                Button("移除", role: .destructive) { sources.remove() }
                Button("取消", role: .cancel) {}
            }
            .alert("提示", isPresented: Binding(
                get: { (sources.errorMessage ?? localError) != nil },
                set: {
                    if !$0 {
                        sources.dismissError()
                        localError = nil
                    }
                }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(sources.errorMessage ?? localError ?? "")
            }
        }
    }

    private var isValidSourceURL: Bool {
        guard let url = URL(string: sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }
}
