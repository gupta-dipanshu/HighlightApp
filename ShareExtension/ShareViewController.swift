import UIKit
import Social
import UniformTypeIdentifiers
import SwiftData

class ShareViewController: UIViewController {

    private let containerView = UIView()
    private let titleLabel = UILabel()
    private let contentTextView = UITextView()
    private let cancelButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private var sharedText: String = ""
    private var pageTitle: String?
    private var pageURL: String?

    // App Group identifier - must match main app's App Group
    static let appGroupIdentifier = "group.com.dipanshugupta.highlights"

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        extractSharedContent()
    }

    // MARK: - UI Setup

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground

        // Container
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.backgroundColor = UIColor.secondarySystemBackground
        containerView.layer.cornerRadius = 16
        view.addSubview(containerView)

        // Title
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "Save Highlight"
        titleLabel.font = UIFont.preferredFont(forTextStyle: .headline)
        titleLabel.textAlignment = .center
        containerView.addSubview(titleLabel)

        // Content text view
        contentTextView.translatesAutoresizingMaskIntoConstraints = false
        contentTextView.font = UIFont.preferredFont(forTextStyle: .body)
        contentTextView.backgroundColor = UIColor.tertiarySystemBackground
        contentTextView.layer.cornerRadius = 8
        contentTextView.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        containerView.addSubview(contentTextView)

        // Cancel button
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.setTitle("Cancel", for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        containerView.addSubview(cancelButton)

        // Save button
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        saveButton.setTitle("Save", for: .normal)
        saveButton.titleLabel?.font = UIFont.boldSystemFont(ofSize: 17)
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        containerView.addSubview(saveButton)

        // Constraints
        NSLayoutConstraint.activate([
            containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            containerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            containerView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            containerView.heightAnchor.constraint(lessThanOrEqualToConstant: 400),

            titleLabel.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -16),

            contentTextView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
            contentTextView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 16),
            contentTextView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -16),
            contentTextView.heightAnchor.constraint(greaterThanOrEqualToConstant: 150),

            cancelButton.topAnchor.constraint(equalTo: contentTextView.bottomAnchor, constant: 16),
            cancelButton.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 16),
            cancelButton.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -16),

            saveButton.topAnchor.constraint(equalTo: contentTextView.bottomAnchor, constant: 16),
            saveButton.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -16),
            saveButton.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Content Extraction

    private func extractSharedContent() {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem] else {
            return
        }

        for item in extensionItems {
            guard let attachments = item.attachments else { continue }

            for provider in attachments {
                // Try to get text
                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] (text, error) in
                        if let text = text as? String {
                            DispatchQueue.main.async {
                                self?.sharedText = text
                                self?.contentTextView.text = text
                            }
                        }
                    }
                }

                // Try to get URL
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { [weak self] (url, error) in
                        if let url = url as? URL {
                            DispatchQueue.main.async {
                                self?.pageURL = url.absoluteString
                            }
                        }
                    }
                }
            }

            // Get page title from attributed content title
            if let attributedTitle = item.attributedContentText {
                pageTitle = attributedTitle.string
            }
        }
    }

    // MARK: - Actions

    @objc private func cancelTapped() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    @objc private func saveTapped() {
        let content = contentTextView.text ?? sharedText
        guard !content.isEmpty else {
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            return
        }

        // Save to shared UserDefaults for the main app to pick up
        saveToSharedContainer(content: content, title: pageTitle, url: pageURL)

        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func saveToSharedContainer(content: String, title: String?, url: String?) {
        guard let userDefaults = UserDefaults(suiteName: Self.appGroupIdentifier) else {
            return
        }

        // Create a pending highlight entry
        var pendingHighlights = userDefaults.array(forKey: "pendingHighlights") as? [[String: String]] ?? []

        let highlight: [String: String] = [
            "content": content,
            "title": title ?? "",
            "url": url ?? "",
            "date": ISO8601DateFormatter().string(from: Date())
        ]

        pendingHighlights.append(highlight)
        userDefaults.set(pendingHighlights, forKey: "pendingHighlights")
    }
}
