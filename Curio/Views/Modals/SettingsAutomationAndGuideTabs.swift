import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

extension CurioSettingsContent {
    // MARK: - 2. Siri & Apple Shortcuts Subpage

    var shortcutsGallerySubpage: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let activityCount = policy.shortcutsActivityLog.count

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                HStack(spacing: 8) {
                    AppleShortcutsLinkButton()
                    Spacer()
                    Button {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + (onClose == nil ? 0.0 : 0.12)) {
                            store.showQuickRecipesSheet = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "wand.and.stars")
                                .font(CurioTypography.badge)
                            Text("Quick Recipes…")
                                .font(CurioTypography.secondaryMetaMedium)
                        }
                    }
                    .curioPillButton()
                }
                .padding(.horizontal, 2)
                .padding(.top, 2)

                CurioSectionHeader("Shortcuts Privacy")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Allow Apple Shortcuts & Siri",
                        isOn: Binding(
                            get: { policy.allowAppleShortcutsAccess },
                            set: { newVal in
                                policy.allowAppleShortcutsAccess = newVal
                                store.privacyRefreshRevision &+= 1
                                CurioShortcutsProvider.updateAppShortcutParameters()
                            }
                        ),
                        iconName: "sparkles.rectangle.stack",
                        iconColor: Color(hex: "#007AFF"),
                        helpMessage: "Allows Apple Shortcuts and Siri to run actions on collections set to Allowed or Require Touch ID."
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Use Blind Alias Codes",
                        isOn: Binding(
                            get: { policy.useBlindShortcutAliases },
                            set: { newVal in
                                policy.useBlindShortcutAliases = newVal
                                store.privacyRefreshRevision &+= 1
                                CurioShortcutsProvider.updateAppShortcutParameters()
                            }
                        ),
                        iconName: "eye.slash",
                        iconColor: Color(hex: "#5856D6"),
                        helpMessage: "Displays deterministic COL-XXXX alias codes instead of collection names inside Shortcuts and widget pickers."
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Shortcuts Activity", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button(activityCount == 0 ? "Inspect…" : "\(activityCount) Recent…") {
                            isNavigatingForward = true
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                subpage = .shortcutsActivity
                            }
                        }
                        .curioPillButton()
                    }
                }

                if !store.collections.isEmpty {
                    CurioSectionHeader("Collection Shortcuts Access")

                    CurioFormCard {
                        ForEach(Array(store.collections.enumerated()), id: \.element.id) { idx, col in
                            HStack(spacing: 10) {
                                Image(systemName: col.iconName)
                                    .font(CurioTypography.rowTitleSemibold)
                                    .foregroundStyle(Color.curioSystemIconColor(hex: col.accentHex, colorScheme: colorScheme))
                                    .frame(width: 20)

                                Text(col.name)
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Spacer(minLength: 8)

                                Picker(
                                    "",
                                    selection: Binding(
                                        get: { col.shortcutsPolicy },
                                        set: { newPolicy in
                                            var copy = col
                                            copy.shortcutsPolicy = newPolicy
                                            store.updateCollection(copy)
                                            CurioShortcutsProvider.updateAppShortcutParameters()
                                        }
                                    )
                                ) {
                                    ForEach(CollectionShortcutsPolicy.allCases) { p in
                                        Text(p.displayName).tag(p)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .fixedSize()
                            }
                            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                            .padding(.trailing, CurioFormMetrics.switchTrailingPadding)
                            .padding(.vertical, 6)

                            if idx < store.collections.count - 1 {
                                CurioFormDivider(leadingInset: 46)
                            }
                        }
                    }
                }

                localMCPSettingsSection

                CurioSectionHeader("Featured Workflows & Automations")

                CurioFormCard {
                    let workflows = CurioShortcutShowcaseCatalog.workflows
                    ForEach(Array(workflows.enumerated()), id: \.element.id) { idx, wf in
                        shortcutShowcaseWorkflowRow(wf)

                        if idx < workflows.count - 1 {
                            CurioFormDivider(leadingInset: 54)
                        }
                    }
                }

                CurioSectionHeader("Find & Filter")

                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "folder.badge.gearshape",
                        color: "#007AFF",
                        title: "Find Collections, Lists, Views & Summaries",
                        shortcutFileName: "Find Collections in Curio",
                        infoMessage: "Query Collections, Shared Lists, List Items, Saved Smart Views, or live Summary Bar metrics across your workspace.",
                        infoSteps: [
                            "Use Find Collections, Find Lists, Find List Items, Find Views, or Find Summaries under Curio's 'Find & Filter' section in Apple Shortcuts."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "magnifyingglass",
                        color: "#5856D6",
                        title: "Find Documents",
                        shortcutFileName: "Find Documents in Curio",
                        infoMessage: "Instant SQLite FTS5 full-text search across all unlocked collections or a specific collection, with optional Pinned filter.",
                        infoSteps: [
                            "Enter a search query (or leave blank to list documents in a collection).",
                            "Optionally filter by Collection, Pinned Only, and Maximum Results."
                        ],
                        infoExample: "Find documents matching \"Active\" in Subscriptions"
                    )
                }

                CurioSectionHeader("Collections, Schema & Lists")

                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "folder.fill.badge.plus",
                        color: "#007AFF",
                        title: "Create or Delete Collection",
                        shortcutFileName: "Create Collection in Curio",
                        infoMessage: "Creates a new collection from any built-in template (Smart Home & Matter, Water & Habit Log, Books, Subscriptions, etc.) or deletes a collection after confirmation.",
                        infoSteps: [
                            "Enter a Collection Name and pick a starter Template or Blank Custom Collection."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "slider.horizontal.3",
                        color: "#0A84FF",
                        title: "Add, Configure, or Get Fields",
                        shortcutFileName: "Add or Configure Field in Curio",
                        infoMessage: "Add typed fields (Text, Currency, Select, Formula, Relationship, Address/Map, Group, Image, etc.) or inspect/remove fields in any collection.",
                        infoSteps: [
                            "Choose a Collection, enter a Field Name, and select any of Curio's 23 Field Types.",
                            "For Single/Multi-Select pass comma-separated choices or a Shared List name; for Formulas enter any Curio formula expression."
                        ],
                        infoExample: "Formula: ROUND({Quantity} * {Unit Price}, 2)"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "list.bullet.clipboard",
                        color: "#5856D6",
                        title: "Manage Shared Lists & List Items",
                        shortcutFileName: "Add List in Curio",
                        infoMessage: "Add Lists, Get List Items, Add List Item, Find or Add List Item, and Delete List Items for reusable tags and dropdowns.",
                        infoSteps: [
                            "Use 'Find or Add List Item' to ensure incoming tags exist without duplicates."
                        ],
                        infoExample: nil
                    )
                }

                CurioSectionHeader("Documents, Typed Getters & Dictionary Updates")

                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "plus.circle.fill",
                        color: "#007AFF",
                        title: "Add, Clone, Pin, or Get Documents by View / ID",
                        shortcutFileName: "Add Document in Curio",
                        infoMessage: "Create documents, Auto-Fill from Online Catalogs, Clone as Clean Template, Pin/Unpin, or fetch documents by Short ID, batch IDs, Collection, or Saved Smart View.",
                        infoSteps: [
                            "Use 'Get Documents by View' to run any Saved View's live filters and sort order straight inside Shortcuts.",
                            "Use 'Get Document by ID' or 'Get Documents by IDs' for direct Short ID / UUID lookups."
                        ],
                        infoExample: "Amount = 14.99\nDuration = Month\nActive = true"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "sparkles",
                        color: "#34C759",
                        title: "Auto-Fill Document from Online Catalog",
                        shortcutFileName: "Auto-Fill from Catalog in Curio",
                        infoMessage: "Pass a book ISBN, movie, album, or topic — Curio fetches metadata and saves cover artwork locally automatically.",
                        infoSteps: [
                            "Select a Collection and pass a search query, title, or ISBN."
                        ],
                        infoExample: "Query: \"Dune Frank Herbert\" → Auto-fills Author, Year & Cover"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "doc.text.magnifyingglass",
                        color: "#AF52DE",
                        title: "Get Typed Values (Date, Decimal, Image, Location, Links)",
                        shortcutFileName: "Get Document Field in Curio",
                        infoMessage: "Extract native Date, Decimal, Integer, Checkbox, Duration, Linked Document(s), Group/Tag list, Image file, Location/Maps URLs, or full JSON.",
                        infoSteps: [
                            "Pick the typed getter matching your next app action (Calendar, Apple Maps, Health, Numbers, Photos, or Quick Look)."
                        ],
                        infoExample: "Get Location or Maps Link → Directions URL → Apple Maps"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "curlybraces.square.fill",
                        color: "#0A84FF",
                        title: "Update Values, Images, Groups, or Dictionary",
                        shortcutFileName: "Update Values with Dictionary in Curio",
                        infoMessage: "Set single fields, batch Key = Value lines, attach Photos/Camera images, append to Groups/Tags, or pass a native Apple Shortcuts Dictionary / REST API JSON.",
                        infoSteps: [
                            "Connect a Shortcuts 'Dictionary' or 'Get Contents of URL' output directly into Update Values with Dictionary."
                        ],
                        infoExample: "{\"Status\": \"Completed\", \"Tags\": [\"Matter\", \"Thread\"]}"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "trash.fill",
                        color: "#FF3B30",
                        title: "Delete Document",
                        shortcutFileName: "Delete Document in Curio",
                        infoMessage: "Deletes a document with optional interactive confirmation while preserving an in-app Undo snapshot on Mac.",
                        infoSteps: [
                            "Toggle 'Confirm Before Deleting' off only when running trusted unattended cleanups."
                        ],
                        infoExample: nil
                    )
                }

                CurioSectionHeader("Open, Analytics & Spreadsheets")

                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "macwindow",
                        color: "#5856D6",
                        title: "Open Collection, View, Charts, Map, Form, or Document",
                        shortcutFileName: "Open Collection in Curio",
                        infoMessage: "Jump straight to any Collection, Saved View, Swift Charts Explorer, multi-pin Collection Map, pre-filled New Document Form, Document, or Pinned Items.",
                        infoSteps: [
                            "Use 'Open New Document Form' to pre-fill fields and finish editing interactively."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "chart.bar.xaxis",
                        color: "#FF9500",
                        title: "Calculate Collection Summary",
                        shortcutFileName: "Calculate Summary in Curio",
                        infoMessage: "Compute live Sum, Average, Minimum, Maximum, Count, % Checked, or Summary Bar overviews across any collection.",
                        infoSteps: [
                            "Choose a Collection and Summary Metric (Overview, Sum, Average, Min, Max, Count)."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "arrow.triangle.2.circlepath",
                        color: "#00C7BE",
                        title: "Sync or Export Spreadsheets",
                        shortcutFileName: "Export Spreadsheet from Curio",
                        infoMessage: "Idempotently upsert CSV/TSV rows by Short ID or Title, or export any collection (with live Formulas) as CSV, TSV, Markdown, or JSON.",
                        infoSteps: [
                            "Chain exported files straight into Numbers, Excel, Save File, or Share."
                        ],
                        infoExample: nil
                    )
                }

                CurioSectionHeader("Quick Capture")

                CurioFormCard {
                    CurioFormControlRow("Sample curio:// Link", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy") {
                            let sample = "curio://add?collection=Personal%20Library&title=Neuromancer"
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(sample, forType: .string)
                            store.alertBannerMessage = "Copied curio:// quick-capture URL."
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("URL Automation Token", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        HStack(spacing: 6) {
                            Button("Copy Token") {
                                let token = store.cipher.ensureURLAutomationToken()
                                ConcealedClipboard.copySecret(token)
                                store.alertBannerMessage = "Copied Keychain curio:// URL automation token (clears in 45s)."
                            }
                            .curioPillButton(compact: true)

                            Button("Rotate") {
                                let token = store.cipher.rotateURLAutomationToken()
                                ConcealedClipboard.copySecret(token)
                                store.alertBannerMessage = "Rotated and copied new curio:// URL automation token (clears in 45s)."
                            }
                            .curioPillButton(compact: true)
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    var shortcutsActivitySubpage: some View {
        let _ = store.privacyRefreshRevision
        let entries = CurioPrivacyPolicy.shared.shortcutsActivityLog

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                HStack {
                    CurioSectionHeader("Session Shortcuts Log")
                    Spacer()
                    if !entries.isEmpty {
                        Button("Clear") {
                            CurioPrivacyPolicy.shared.clearShortcutsActivityLog()
                            store.privacyRefreshRevision &+= 1
                        }
                        .curioPillButton(compact: true)
                    }
                }

                CurioFormCard {
                    if entries.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "checkmark.shield")
                                .font(CurioTypography.featureIcon)
                                .foregroundStyle(.secondary)
                            Text("No Shortcuts Activity in This Session")
                                .font(CurioTypography.rowTitleSelected)
                                .foregroundStyle(.primary)
                            Text("Invocations from Apple Shortcuts and Siri appear here in volatile RAM and are never saved to disk.")
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                        .padding(.horizontal, 16)
                    } else {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                            let isBlocked = entry.status.localizedCaseInsensitiveContains("block")
                                || entry.status.localizedCaseInsensitiveContains("denied")
                                || entry.status.localizedCaseInsensitiveContains("cancel")

                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: isBlocked ? "hand.raised.fill" : "sparkles")
                                    .font(CurioTypography.sectionHeader)
                                    .foregroundStyle(isBlocked ? Color.orange : Color.accentColor)
                                    .frame(width: 18)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(entry.actionName)
                                            .font(CurioTypography.rowTitleSelected)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                            .font(CurioTypography.codeCaption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    HStack(spacing: 6) {
                                        Text(entry.targetLabel)
                                            .font(CurioTypography.codeCaption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(entry.status)
                                            .font(CurioTypography.captionMetaMedium)
                                            .foregroundStyle(isBlocked ? Color.orange : .secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 9)

                            if idx < entries.count - 1 {
                                CurioFormDivider(leadingInset: 42)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    func shortcutCompactActionRow(
        symbol: String,
        color: String,
        title: String,
        shortcutFileName: String,
        infoMessage: String,
        infoSteps: [String],
        infoExample: String?
    ) -> some View {
        HStack(spacing: 12) {
            CurioSettingsBadgeIcon(systemName: symbol, colorHex: color)

            HStack(spacing: 3) {
                Text(title)
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                CurioInfoTooltipButton(
                    title: title,
                    message: infoMessage,
                    steps: infoSteps,
                    example: infoExample,
                    iconSize: 14.5,
                    hitDiameter: 22
                )
            }

            Spacer(minLength: 6)

            Button {
                openStarterShortcutInAppleShortcuts(named: shortcutFileName)
            } label: {
                Image(systemName: "square.2.layers.3d.fill")
            }
            .buttonStyle(ShortcutCompactIconPillButtonStyle())
            .help("Add '\(title)' to Apple Shortcuts")
            .accessibilityLabel("Add \(title) shortcut")
        }
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, 8)
    }

    func shortcutShowcaseWorkflowRow(_ wf: CurioShortcutWorkflowSpec) -> some View {
        let hasMatchingCollection: Bool = {
            guard let tplName = wf.recommendedTemplateName else { return true }
            return store.collections.contains { $0.name.caseInsensitiveCompare(tplName) == .orderedSame }
        }()

        return HStack(spacing: 12) {
            CurioSettingsBadgeIcon(systemName: wf.symbol, colorHex: wf.colorHex)

            HStack(spacing: 3) {
                Text(wf.title)
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                CurioInfoTooltipButton(
                    title: wf.title,
                    message: wf.summary,
                    steps: wf.steps.map { "\($0.heading): \($0.detail)" },
                    example: wf.automationTrigger,
                    iconSize: 14.5,
                    hitDiameter: 22
                )
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                if !hasMatchingCollection,
                   let tplID = wf.recommendedTemplateID,
                   let tplName = wf.recommendedTemplateName {
                    Button {
                        if let created = try? store.shortcutsCreateCollection(name: tplName, templateID: tplID) {
                            CurioShortcutsProvider.updateAppShortcutParameters()
                            store.alertBannerMessage = "Created '\(created.name)' collection."
                        }
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .buttonStyle(ShortcutCompactIconPillButtonStyle())
                    .help("Add '\(tplName)' collection")
                    .accessibilityLabel("Add \(tplName) collection")
                }

                Button {
                    openStarterShortcutInAppleShortcuts(named: wf.shortcutFileName)
                } label: {
                    Image(systemName: "square.2.layers.3d.fill")
                }
                .buttonStyle(ShortcutCompactIconPillButtonStyle())
                .help("Add '\(wf.title)' to Apple Shortcuts")
                .accessibilityLabel("Add \(wf.title) shortcut")
            }
        }
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, 8)
    }

    func openStarterShortcutInAppleShortcuts(named shortcutFileName: String) {
        let bundledURL = Bundle.main.url(
            forResource: shortcutFileName,
            withExtension: "shortcut",
            subdirectory: "StarterShortcuts"
        ) ?? Bundle.main.url(forResource: shortcutFileName, withExtension: "shortcut")

        if let src = bundledURL {
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("CurioShortcuts", isDirectory: true)
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let destURL = tempDir.appendingPathComponent("\(shortcutFileName).shortcut")
            try? FileManager.default.removeItem(at: destURL)
            if (try? FileManager.default.copyItem(at: src, to: destURL)) != nil {
                NSWorkspace.shared.open(destURL)
                return
            }
            NSWorkspace.shared.open(src)
        } else if let fallback = URL(string: "shortcuts://create-shortcut") {
            NSWorkspace.shared.open(fallback)
        }
    }

    // MARK: - 3. Interactive Quick Guide (Cards -> In-Depth Step-by-Step Detail Page)

    var quickGuideTopicsSubpage: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(QuickGuideTopic.allCases) { topic in
                    QuickGuideTopicCardRow(topic: topic) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            selectedGuideTopic = topic
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    func quickGuideDetailPage(_ topic: QuickGuideTopic) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    HStack(alignment: .top, spacing: 12) {
                        CurioSettingsBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex)
                        Text(topic.overview)
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)
                }

                CurioSectionHeader("How to Use It")

                CurioFormCard {
                    ForEach(Array(topic.steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 11) {
                            Text("\(idx + 1)")
                                .font(CurioTypography.badgeRounded)
                                .foregroundStyle(Color.curioSystemIconColor(hex: topic.colorHex, colorScheme: colorScheme))
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle()
                                        .fill(Color(hex: topic.colorHex).opacity(0.14))
                                )

                            VStack(alignment: .leading, spacing: 2.5) {
                                Text(step.heading)
                                    .font(CurioTypography.rowTitleSemibold)
                                    .foregroundStyle(.primary)
                                Text(step.detail)
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 11)

                        if idx < topic.steps.count - 1 {
                            CurioFormDivider(leadingInset: 47)
                        }
                    }
                }

                CurioSectionHeader("Shortcuts & Examples")

                CurioFormCard {
                    Text(topic.codeOrShortcutExample)
                        .font(CurioTypography.codeCaption)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                        .padding(12)
                }

                CurioSectionHeader("Helpful Tips")

                CurioFormCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(topic.helpfulTips.enumerated()), id: \.offset) { _, tip in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "lightbulb.fill")
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.orange)
                                    .padding(.top, 2)
                                Text(tip)
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)

                    if topic == .spreadsheetsImportExport {
                        CurioFormDivider()
                        CurioFormControlRow("Spreadsheets, Import & Export", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Open") {
                                isNavigatingForward = true
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    selectedGuideTopic = nil
                                    subpage = .spreadsheetsAndExport
                                }
                            }
                            .curioPillButton()
                        }
                    } else if topic == .shortcutsAndDataBridge {
                        CurioFormDivider()
                        CurioFormControlRow("Siri & Apple Shortcuts", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Open") {
                                isNavigatingForward = true
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    selectedGuideTopic = nil
                                    subpage = .shortcuts
                                }
                            }
                            .curioPillButton()
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }
}

private struct QuickGuideTopicCardRow: View {
    let topic: CurioSettingsContent.QuickGuideTopic
    let action: () -> Void
    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex)
                Text(topic.numberTitle)
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(isHovered ? .secondary : .tertiary)
                    .offset(x: isHovered ? 1.5 : 0)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .curioGroupedCard(cornerRadius: CurioFormMetrics.cardCornerRadius, isHovered: isHovered)
            .contentShape(RoundedRectangle(cornerRadius: CurioFormMetrics.cardCornerRadius, style: .continuous))
        }
        .buttonStyle(FluidInteractiveCardStyle())
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

private struct ShortcutCompactIconPillButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let fill: Color = {
            if isDark {
                if configuration.isPressed { return Color.white.opacity(0.195) }
                return Color.white.opacity(isHovered ? 0.155 : 0.115)
            } else {
                if configuration.isPressed { return Color.black.opacity(0.12) }
                return Color.black.opacity(isHovered ? 0.088 : 0.062)
            }
        }()

        configuration.label
            .font(CurioTypography.secondaryMetaMedium)
            .foregroundStyle(Color.primary)
            .frame(width: 30, height: 26)
            .background {
                Capsule(style: .continuous)
                    .fill(fill)
            }
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.955 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.42)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : CurioMotion.pressSpring,
                value: configuration.isPressed
            )
            .animation(CurioMotion.hoverAnimation, value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}



extension CurioSettingsContent {
    // MARK: - Opt-In Local macOS MCP Server Settings Section (#3.6)

    @ViewBuilder
    var localMCPSettingsSection: some View {
        let _ = store.privacyRefreshRevision
        let bioCollections = store.collections.filter { $0.shortcutsPolicy == .requireBiometrics }

        CurioSectionHeader("Local MCP Server (macOS Agents)")

        CurioFormCard {
            CurioFormToggleRow(
                "Enable Local MCP Server (127.0.0.1)",
                isOn: Binding(
                    get: { store.isLocalMCPServerEnabled },
                    set: { store.isLocalMCPServerEnabled = $0 }
                ),
                iconName: "terminal",
                iconColor: Color(hex: "#007AFF"),
                helpMessage: "Exposes an opt-in loopback-only (127.0.0.1:\(store.localMCPPort)) Model Context Protocol endpoint protected by a 256-bit Keychain Bearer token, CollectionShortcutsPolicy, and App Lock."
            )

            CurioFormDivider()

            CurioFormToggleRow(
                "Allow MCP Write Tools",
                isOn: Binding(
                    get: { store.isLocalMCPWriteAllowed },
                    set: { store.isLocalMCPWriteAllowed = $0 }
                ),
                iconName: "square.and.pencil",
                iconColor: Color(hex: "#007AFF"),
                helpMessage: "Off by default (read-only). When enabled, permits curio_create_item and curio_update_item on non-secret fields in unlocked, allowed collections."
            )

            if store.isLocalMCPServerEnabled {
                CurioFormDivider()

                CurioFormControlRow("Endpoint Status", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.localMCPServer.isRunning ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text(
                            store.localMCPServer.isRunning
                                ? "127.0.0.1:\(store.localMCPServer.activePort)/mcp"
                                : (store.localMCPServer.lastErrorMessage ?? "Stopped")
                        )
                        .font(CurioTypography.secondaryMeta.monospaced())
                        .foregroundStyle(.secondary)
                    }
                }

                CurioFormDivider()

                CurioFormControlRow("Agent Config", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    HStack(spacing: 6) {
                        Button("Copy Claude Desktop") {
                            let snippet = CurioLocalMCPConfigGenerator.claudeDesktopStdioConfigJSON(
                                port: store.localMCPPort,
                                bearerToken: store.localMCPBearerToken
                            )
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(snippet, forType: .string)
                            store.alertBannerMessage = "Copied claude_desktop_config.json snippet to clipboard."
                        }
                        .curioPillButton()

                        Button("Copy Cursor / HTTP") {
                            let snippet = CurioLocalMCPConfigGenerator.streamableHTTPConfigJSON(
                                port: store.localMCPPort,
                                bearerToken: store.localMCPBearerToken
                            )
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(snippet, forType: .string)
                            store.alertBannerMessage = "Copied .cursor/mcp.json snippet to clipboard."
                        }
                        .curioPillButton()

                        Button("Rotate Token") {
                            store.rotateLocalMCPBearerToken()
                        }
                        .curioPillButton()
                    }
                }

                if !bioCollections.isEmpty {
                    ForEach(bioCollections) { col in
                        CurioFormDivider()
                        CurioFormControlRow("Touch ID: \(col.name)", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            let granted = store.localMCPBiometricCollectionIDs.contains(col.id)
                            Button(granted ? "Revoke Session" : "Authorize Touch ID…") {
                                if granted {
                                    store.localMCPBiometricCollectionIDs.remove(col.id)
                                    store.privacyRefreshRevision &+= 1
                                } else {
                                    store.authorizeCollectionForLocalMCP(col)
                                }
                            }
                            .curioPillButton()
                        }
                    }
                }

                if !store.localMCPServer.auditEntries.isEmpty {
                    CurioFormDivider()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recent Local MCP Activity")
                            .font(CurioTypography.captionMeta.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(store.localMCPServer.auditEntries.prefix(5)) { entry in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(entry.succeeded ? Color.green : Color.red)
                                    .frame(width: 6, height: 6)
                                Text(entry.method)
                                    .font(CurioTypography.captionMeta.monospaced())
                                Text("· \(entry.detail)")
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 8)
                }
            }
        }
    }
}
