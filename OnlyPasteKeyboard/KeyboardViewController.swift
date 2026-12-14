import UIKit

/// 根视图遵循 UIInputViewAudioFeedback，这样 UIDevice.current.playInputClick()
/// 才能生效，并且自动遵循系统「按键音」开关。
private final class KeyboardRootView: UIView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController {
    private let cellID = "ClipboardHistoryCell"
    private let portraitKeyboardHeight: CGFloat = 245
    private let landscapeKeyboardHeight: CGFloat = 175

    private var appData = AppData()
    private var keyboardHeightConstraint: NSLayoutConstraint?
    private var tableView: UITableView!
    private var emptyLabel: UILabel!
    private var toolbarBackground: UIView!
    private var lockButton: UIButton!
    private var favoriteButton: UIButton!
    private var newlineButton: UIButton!
    /// false = 最近剪贴板历史，true = 收藏夹
    private var showingFavorites = false

    /// 当前列表数据源
    private var displayedItems: [HistoryItem] {
        showingFavorites ? appData.favorites : appData.history
    }

    // 触感反馈生成器
    private let clickFeedback = UIImpactFeedbackGenerator(style: .light)
    private let deleteFeedback = UINotificationFeedbackGenerator()

    private var keyboardKeyColor: UIColor {
        UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 58.0 / 255.0, green: 58.0 / 255, blue: 60.0 / 255, alpha: 1)
            }
            return .white
        }
    }

    /// 工具栏底色，贴近系统键盘背景，随深浅模式自动切换。
    /// 只垫在按钮行下方，堵住按钮间隙透出的底层键盘；不铺满根视图以保留系统圆角。
    private var keyboardBackgroundColor: UIColor {
        UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0, alpha: 1)
            }
            return UIColor(red: 209.0 / 255.0, green: 213.0 / 255.0, blue: 219.0 / 255.0, alpha: 1)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        appData = SharedStore.shared.load()
        refreshUI()
        registerLifecycleObservers()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.superview?.backgroundColor = .clear
        tableView.layer.borderColor = UIColor.separator.withAlphaComponent(0.45).cgColor
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 每次切回键盘都回到「全部历史」，避免停留在收藏夹打断快速粘贴
        showingFavorites = false
        appData = SharedStore.shared.load()
        refreshUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        captureCurrentClipboard()
        DispatchQueue.main.async { [weak self] in
            self?.forceKeyboardRedraw()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func registerLifecycleObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshDisplayAfterScreenshot),
            name: UIApplication.userDidTakeScreenshotNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshDisplayAfterScreenshot),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func refreshDisplayAfterScreenshot() {
        refreshUI()
        forceKeyboardRedraw()
    }

    private func forceKeyboardRedraw() {
        guard let rootView = viewIfLoaded, rootView.window != nil else { return }
        rootView.setNeedsLayout()
        rootView.layoutIfNeeded()
        rootView.alpha = 0.99
        DispatchQueue.main.async {
            rootView.alpha = 1.0
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        keyboardHeightConstraint?.constant = size.width > size.height
            ? landscapeKeyboardHeight
            : portraitKeyboardHeight
    }

    override func loadView() {
        view = KeyboardRootView()
    }

    private func playClickFeedback() {
        UIDevice.current.playInputClick()
        clickFeedback.impactOccurred()
    }

    private func playDeleteFeedback() {
        deleteFeedback.notificationOccurred(.warning)
    }

    private func buildUI() {
        // 根视图保持透明，让系统容器绘制的顶部圆角正常显示。
        view.backgroundColor = .clear

        // 只在顶部按钮行垫一条不透明背景，堵住按钮间隙透出的底层键盘。
        // 左右与顶部均留出边距，不覆盖系统圆角区域。
        toolbarBackground = UIView()
        toolbarBackground.translatesAutoresizingMaskIntoConstraints = false
        toolbarBackground.backgroundColor = keyboardBackgroundColor
        toolbarBackground.layer.cornerRadius = 8
        view.addSubview(toolbarBackground)

        let heightConstraint = view.heightAnchor.constraint(equalToConstant: portraitKeyboardHeight)
        heightConstraint.priority = UILayoutPriority(999)
        heightConstraint.isActive = true
        keyboardHeightConstraint = heightConstraint

        lockButton = UIButton(type: .system)
        lockButton.translatesAutoresizingMaskIntoConstraints = false
        lockButton.setImage(lockIcon(), for: .normal)
        lockButton.tintColor = .label
        styleKey(lockButton)
        lockButton.addTarget(self, action: #selector(toggleLockKeyboard), for: .touchUpInside)

        favoriteButton = UIButton(type: .system)
        favoriteButton.translatesAutoresizingMaskIntoConstraints = false
        favoriteButton.setImage(UIImage(systemName: "star"), for: .normal)
        favoriteButton.tintColor = .label
        styleKey(favoriteButton)
        favoriteButton.addTarget(self, action: #selector(toggleFavoritesView), for: .touchUpInside)

        newlineButton = UIButton(type: .system)
        newlineButton.translatesAutoresizingMaskIntoConstraints = false
        newlineButton.setTitle("换行", for: .normal)
        newlineButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        newlineButton.setTitleColor(.label, for: .normal)
        styleKey(newlineButton)
        newlineButton.addTarget(self, action: #selector(insertNewline), for: .touchUpInside)

        view.addSubview(lockButton)
        view.addSubview(favoriteButton)
        view.addSubview(newlineButton)

        tableView = UITableView(frame: .zero, style: .plain)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: cellID)
        tableView.backgroundColor = keyboardKeyColor
        tableView.layer.cornerRadius = 8
        tableView.layer.borderWidth = 0.5
        tableView.clipsToBounds = true
        tableView.separatorStyle = .singleLine
        tableView.rowHeight = 48
        tableView.tableFooterView = UIView()
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel = UILabel()
        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            toolbarBackground.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            toolbarBackground.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            toolbarBackground.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            toolbarBackground.bottomAnchor.constraint(equalTo: tableView.topAnchor, constant: 4),

            newlineButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            newlineButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            newlineButton.widthAnchor.constraint(equalToConstant: 65),
            newlineButton.heightAnchor.constraint(equalToConstant: 38),

            lockButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            lockButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            lockButton.widthAnchor.constraint(equalToConstant: 50),
            lockButton.heightAnchor.constraint(equalToConstant: 38),

            favoriteButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            favoriteButton.leadingAnchor.constraint(equalTo: lockButton.trailingAnchor, constant: 8),
            favoriteButton.widthAnchor.constraint(equalToConstant: 50),
            favoriteButton.heightAnchor.constraint(equalToConstant: 38),

            tableView.topAnchor.constraint(equalTo: newlineButton.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),

            emptyLabel.centerXAnchor.constraint(equalTo: tableView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: tableView.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: tableView.trailingAnchor, constant: -24)
        ])
    }

    private func styleKey(_ button: UIButton) {
        button.backgroundColor = keyboardKeyColor
        button.layer.cornerRadius = 7
        button.layer.borderWidth = 0.5
        button.layer.borderColor = UIColor.separator.withAlphaComponent(0.5).cgColor
    }

    private func captureCurrentClipboard() {
        guard viewIfLoaded?.window != nil, hasFullAccess, let text = UIPasteboard.general.string else {
            updateEmptyState()
            return
        }
        if let data = SharedStore.shared.captureClipboard(text) {
            appData = data
            tableView?.reloadData()
        }
        updateEmptyState()
    }

    private func refreshUI() {
        updateLockButton()
        updateFavoriteButton()
        updateEmptyState()
        tableView.reloadData()
    }

    private func updateLockButton() {
        let locked = SharedStore.shared.lockKeyboard
        lockButton.tintColor = locked ? .systemBlue : .label
        lockButton.backgroundColor = keyboardKeyColor
        lockButton.setImage(lockIcon(), for: .normal)
        lockButton.accessibilityLabel = "锁定键盘"
        lockButton.accessibilityValue = locked ? "已锁定" : "未锁定"
    }

    private func updateFavoriteButton() {
        favoriteButton.tintColor = showingFavorites ? .systemYellow : .label
        favoriteButton.backgroundColor = keyboardKeyColor
        favoriteButton.setImage(
            UIImage(systemName: showingFavorites ? "star.fill" : "star"),
            for: .normal
        )
        favoriteButton.accessibilityLabel = "收藏夹"
        favoriteButton.accessibilityValue = showingFavorites ? "收藏夹" : "全部历史"
    }

    @objc private func toggleFavoritesView() {
        playClickFeedback()
        showingFavorites.toggle()
        refreshUI()
    }

    private func lockIcon() -> UIImage {
        let size = CGSize(width: 31, height: 29)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            UIImage(systemName: "keyboard")?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: 0, y: 8.4, width: 21.6, height: 15.6))
            UIImage(systemName: "lock.fill")?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: 14.4, y: 0, width: 16.8, height: 16.8))
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    private func updateEmptyState() {
        if !hasFullAccess {
            emptyLabel.text = "开启「允许完全访问」后\n键盘才能读取当前剪贴板。"
        } else if showingFavorites {
            emptyLabel.text = "收藏夹为空。\n在「全部历史」中左滑某条\n点星标即可长期收藏。"
        } else {
            emptyLabel.text = "剪贴板列表为空。\n复制一段文字后切回此键盘\n内容将会自动收录。"
        }
        emptyLabel.isHidden = !displayedItems.isEmpty
    }

    @objc private func toggleLockKeyboard() {
        playClickFeedback()
        SharedStore.shared.lockKeyboard = !SharedStore.shared.lockKeyboard
        updateLockButton()
    }

    @objc private func insertNewline() {
        playClickFeedback()
        textDocumentProxy.insertText("\n\u{200B}")
        textDocumentProxy.deleteBackward()
    }

    private func insert(_ item: HistoryItem) {
        textDocumentProxy.insertText(item.content)
        if !SharedStore.shared.lockKeyboard {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.advanceToNextInputMode()
            }
        }
    }

    private func deleteHistoryItem(id: UUID) {
        var data = SharedStore.shared.load()
        guard let index = data.history.firstIndex(where: { $0.id == id }) else { return }
        data.history.remove(at: index)
        guard SharedStore.shared.save(data) else { return }
        appData = data
        tableView.reloadData()
        updateEmptyState()
    }

    /// 把一条历史加入收藏夹（按内容去重），收藏不随历史上限被清除
    private func favoriteHistoryItem(id: UUID) {
        var data = SharedStore.shared.load()
        guard let item = data.history.first(where: { $0.id == id }),
              !data.favorites.contains(where: { $0.content == item.content }) else { return }
        data.favorites.insert(
            HistoryItem(id: item.id, content: item.content, createdAt: item.createdAt),
            at: 0
        )
        guard SharedStore.shared.save(data) else { return }
        appData = data
        tableView.reloadData()
    }

    /// 从收藏夹移除，不影响历史记录
    private func unfavoriteItem(id: UUID) {
        var data = SharedStore.shared.load()
        guard let index = data.favorites.firstIndex(where: { $0.id == id }) else { return }
        data.favorites.remove(at: index)
        guard SharedStore.shared.save(data) else { return }
        appData = data
        tableView.reloadData()
        updateEmptyState()
    }
}

extension KeyboardViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        displayedItems.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: cellID, for: indexPath)
        var content = cell.defaultContentConfiguration()
        guard displayedItems.indices.contains(indexPath.row) else {
            content.text = nil
            cell.contentConfiguration = content
            return cell
        }
        let item = displayedItems[indexPath.row]
        content.text = item.content
        content.textProperties.font = .systemFont(ofSize: 17)
        content.textProperties.numberOfLines = 1
        content.textProperties.lineBreakMode = .byTruncatingTail
        let favorited = !showingFavorites && appData.favorites.contains(where: { $0.content == item.content })
        content.image = UIImage(
            systemName: favorited ? "star.fill" : "doc.on.clipboard",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)
        )
        content.imageProperties.tintColor = favorited ? .systemYellow : .secondaryLabel
        cell.contentConfiguration = content
        cell.backgroundColor = keyboardKeyColor
        cell.selectionStyle = .default
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard displayedItems.indices.contains(indexPath.row) else { return }
        playClickFeedback()
        insert(displayedItems[indexPath.row])
    }

    // 系统原生滑动：左滑时操作区从右侧随内容一起展开，滑到底触发第一个动作。
    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        guard displayedItems.indices.contains(indexPath.row) else { return nil }
        let item = displayedItems[indexPath.row]

        if showingFavorites {
            // 收藏夹里：从收藏夹移除（不动历史记录）
            let remove = UIContextualAction(style: .destructive, title: nil) { [weak self] _, _, done in
                self?.playDeleteFeedback()
                self?.unfavoriteItem(id: item.id)
                done(true)
            }
            remove.backgroundColor = .systemRed
            remove.image = UIImage(
                systemName: "trash",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)
            )?.withTintColor(.white, renderingMode: .alwaysOriginal)
            return UISwipeActionsConfiguration(actions: [remove])
        }

        // 全部历史里：删除历史；已收藏的条目不再提供收藏按钮（按内容去重）
        let delete = UIContextualAction(style: .destructive, title: nil) { [weak self] _, _, done in
            self?.playDeleteFeedback()
            self?.deleteHistoryItem(id: item.id)
            done(true)
        }
        delete.backgroundColor = .systemRed
        delete.image = UIImage(
            systemName: "trash",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        )?.withTintColor(.white, renderingMode: .alwaysOriginal)

        // 已收藏则只留删除，避免无意义的重复收藏
        let isFavorited = appData.favorites.contains(where: { $0.content == item.content })
        if isFavorited {
            return UISwipeActionsConfiguration(actions: [delete])
        }

        let favorite = UIContextualAction(style: .normal, title: nil) { [weak self] _, _, done in
            self?.playClickFeedback()
            self?.favoriteHistoryItem(id: item.id)
            done(true)
        }
        favorite.backgroundColor = .systemYellow
        favorite.image = UIImage(
            systemName: "star.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        )?.withTintColor(.white, renderingMode: .alwaysOriginal)
        return UISwipeActionsConfiguration(actions: [delete, favorite])
    }
}
