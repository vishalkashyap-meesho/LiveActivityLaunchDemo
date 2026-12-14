import UIKit

/// Start a Live Activity, and list every logged callback grouped by process (newest first).
final class LogViewController: UIViewController, UITableViewDataSource {
    private struct ProcessGroup {
        let pid: Int32
        let entries: [LaunchLog.Entry]
    }

    private let durations: [TimeInterval] = [60, 120, 180]
    private let durationControl = UISegmentedControl(items: ["End in 60s", "End in 120s", "End in 180s"])
    private let statusLabel = UILabel()
    private let memoryLabel = UILabel()
    private let fillButton = UIButton()
    private var memoryTimer: Timer?
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var groups: [ProcessGroup] = []

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Launch log"
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Clear log",
                                                            style: .plain,
                                                            target: self,
                                                            action: #selector(clearLog))
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Issue",
                                                           style: .plain,
                                                           target: self,
                                                           action: #selector(openIssue))

        durationControl.selectedSegmentIndex = 1
        var startConfiguration = UIButton.Configuration.filled()
        startConfiguration.title = "Start Live Activity"
        startConfiguration.cornerStyle = .large
        let startButton = UIButton(configuration: startConfiguration)
        startButton.addTarget(self, action: #selector(startActivity), for: .touchUpInside)
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 0
        statusLabel.text = "pid of this process: \(ProcessInfo.processInfo.processIdentifier)"

        memoryLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        memoryLabel.numberOfLines = 0
        var fillConfiguration = UIButton.Configuration.filled()
        fillConfiguration.title = "Fill memory until iOS kills the app"
        fillConfiguration.baseBackgroundColor = .systemRed
        fillConfiguration.cornerStyle = .large
        fillButton.configuration = fillConfiguration
        fillButton.addTarget(self, action: #selector(fillMemory), for: .touchUpInside)

        let buttons = UIStackView(arrangedSubviews: [startButton, fillButton])
        buttons.axis = .horizontal
        buttons.distribution = .fillEqually
        buttons.spacing = 8

        let controls = UIStackView(arrangedSubviews: [durationControl, buttons, statusLabel, memoryLabel])
        controls.axis = .vertical
        controls.spacing = 8
        controls.translatesAutoresizingMaskIntoConstraints = false

        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "entry")
        tableView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(controls)
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            controls.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            controls.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            controls.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        NotificationCenter.default.addObserver(self,
                                               selector: #selector(reload),
                                               name: LaunchLog.didChange,
                                               object: nil)
        reload()
        updateMemoryLabel()
        memoryTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateMemoryLabel()
        }
    }

    deinit {
        memoryTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    private func updateMemoryLabel() {
        let monitor = MemoryMonitor.shared
        memoryLabel.text = monitor.statusText(separator: "\n")
        memoryLabel.textColor = monitor.pressure == "normal" ? .label : .systemRed
    }

    @objc private func fillMemory() {
        fillButton.isEnabled = false
        fillButton.configuration?.title = "Filling memory…"
        MemoryMonitor.shared.startFillingUntilKilled()
    }

    @objc private func startActivity() {
        let seconds = durations[durationControl.selectedSegmentIndex]
        let result = LiveActivityStarter.start(endingIn: seconds)
        statusLabel.text = result
        LaunchLog.record("startLiveActivity", details: result)
    }

    @objc private func openIssue() {
        guard let url = URL(string: "https://developer.apple.com/forums/thread/856831") else {
            return
        }
        UIApplication.shared.open(url)
    }

    @objc private func clearLog() {
        LaunchLog.clear()
    }

    @objc private func reload() {
        let entries = LaunchLog.entries()
        let byPid = Dictionary(grouping: entries, by: \.pid)
        groups = byPid
            .map { ProcessGroup(pid: $0.key, entries: $0.value.sorted { $0.timestamp > $1.timestamp }) }
            .sorted { ($0.entries.first?.timestamp ?? .distantPast) > ($1.entries.first?.timestamp ?? .distantPast) }
        tableView.reloadData()
    }

    // MARK: - UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        groups.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let group = groups[section]
        let launch = group.entries.first { $0.event == "didFinishLaunchingWithOptions" }
        let launchState = launch.map { "launched in \($0.applicationState)" } ?? "launch not logged"
        let current = group.pid == ProcessInfo.processInfo.processIdentifier ? " (this process)" : ""
        return "pid \(group.pid)\(current) — \(launchState)"
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        groups[section].entries.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let entry = groups[indexPath.section].entries[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "entry", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = "\(entry.event)  [state: \(entry.applicationState)]"
        let time = Self.timeFormatter.string(from: entry.timestamp)
        content.secondaryText = entry.details.isEmpty ? time : "\(time)\n\(entry.details)"
        content.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = content
        return cell
    }
}
