import Foundation
import SwiftUI
import WebKit

/// Authenticated `WKWebView` sheet for signing into TAM Intranet (`intranet.tam.ch/<school>/`,
/// including Azure `edu.zh.ch` SSO) and extracting timetable lessons, `.ics` links, and BMS grades.
struct TAMLoginAndSyncSheet: View {
    @Bindable var store: AppStore
    private let vocational: Bool
    private let loginSlug: String
    @Environment(\.dismiss) private var dismiss

    @State private var currentURL: URL?
    @State private var isLoading = true
    @State private var isSyncing = false
    @State private var syncStatusMessage: String?
    @State private var syncError: String?
    @State private var lastSyncPayload: TAMSyncPayload?
    @State private var reloadTrigger = UUID()
    @State private var importCurrentPageTrigger = UUID()

    init(store: AppStore) {
        self.store = store
        self.vocational = store.tamLoginIsVocational
        self.loginSlug = store.tamLoginIsVocational ? store.preferences.tam.vocationalSchoolSlug : store.preferences.tam.schoolSlug
        let initial = TAMIntranetService.portalURL(schoolSlug: loginSlug)
        self._currentURL = State(initialValue: initial)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var school: TAMSchool {
        TAMIntranetService.school(forSlug: loginSlug)
    }

    private var portalURL: URL? {
        TAMIntranetService.portalURL(schoolSlug: school.slug)
    }

    private var isOnTAMHost: Bool {
        guard let host = currentURL?.host?.lowercased() else { return false }
        return host == "intranet.tam.ch" || host.hasSuffix(".intranet.tam.ch")
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerStrip

                HairlineDivider()

                statusStrip

                TAMSyncWebView(
                    initialURL: portalURL,
                    schoolSlug: school.slug,
                    vocational: vocational,
                    tamIntranetService: store.container.tamIntranetService,
                    reloadTrigger: reloadTrigger,
                    importCurrentPageTrigger: importCurrentPageTrigger,
                    isLoading: $isLoading,
                    currentURL: $currentURL,
                    onSyncStarted: {
                        isSyncing = true
                        syncError = nil
                    },
                    onSyncCompleted: { payload in
                        isSyncing = false
                        guard !payload.events.isEmpty || !payload.grades.isEmpty || payload.discoveredICSURL != nil else {
                            syncError = store.preferences.language == .german
                                ? "Noch keine Daten gefunden. Öffne nach der Anmeldung den Stundenplan oder die Notenseite und tippe auf Importieren."
                                : "No data found yet. After signing in, open the timetable or grades page and tap Import."
                            return
                        }
                        lastSyncPayload = payload
                        store.applyTAMSyncResult(payload)
                        syncStatusMessage = l10n.tamImportedSummary(
                            lessons: payload.events.count,
                            grades: payload.grades.count
                        )
                    },
                    onSyncFailed: { message in
                        isSyncing = false
                        syncError = message
                    }
                )

                HairlineDivider()

                bottomBar
            }
            .background(BBCTheme.Colors.canvas)
            .navigationTitle("\(l10n.tamIntranetTitle) · \(school.slug.uppercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(lastSyncPayload != nil ? l10n.done : l10n.cancel) {
                        dismiss()
                    }
                    .font(BBCTypography.controlLabel)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        reloadTrigger = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(l10n.retry)
                }
            }
        }
    }

    private var headerStrip: some View {
        HStack(spacing: BBCTheme.Spacing.xs) {
            SourceBadge(source: .tamIntranet)

            Text(currentURL?.host ?? "intranet.tam.ch")
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                .lineLimit(1)

            Spacer()

            if isLoading || isSyncing {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.xs)
        .background(BBCTheme.Colors.surfaceSubtle)
    }

    @ViewBuilder
    private var statusStrip: some View {
        VStack(spacing: BBCTheme.Spacing.xs) {
            if let syncError {
                StatusBanner(severity: .error, message: syncError)
            } else if isSyncing {
                StatusBanner(severity: .info, message: l10n.tamSyncingMessage)
            } else if let syncStatusMessage {
                StatusBanner(
                    severity: .info,
                    message: syncStatusMessage,
                    actionTitle: l10n.done,
                    action: { dismiss() }
                )
            } else {
                Text(l10n.tamLoginPrompt)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.xs)
        .background(BBCTheme.Colors.surface)
    }

    private var bottomBar: some View {
        HStack(spacing: BBCTheme.Spacing.sm) {
            Button {
                importCurrentPageTrigger = UUID()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.doc")
                        .font(.system(size: 13, weight: .semibold))
                    Text(l10n.tamImportCurrentPage)
                        .lineLimit(1)
                }
            }
            .buttonStyle(BBCSecondaryButtonStyle())
            .disabled(isSyncing || !isOnTAMHost)

            if lastSyncPayload != nil {
                Button(l10n.done) {
                    dismiss()
                }
                .buttonStyle(BBCPrimaryButtonStyle())
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.sm)
        .background(BBCTheme.Colors.canvas)
    }
}

private struct TAMSyncWebView: UIViewRepresentable {
    let initialURL: URL?
    let schoolSlug: String
    let vocational: Bool
    let tamIntranetService: TAMIntranetService
    let reloadTrigger: UUID
    let importCurrentPageTrigger: UUID
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?
    let onSyncStarted: @MainActor () -> Void
    let onSyncCompleted: @MainActor (TAMSyncPayload) -> Void
    let onSyncFailed: @MainActor (String) -> Void

    static func accountDataStore(vocational: Bool) -> WKWebsiteDataStore {
        WKWebsiteDataStore(forIdentifier: UUID(uuidString: vocational
            ? "D9196C5B-79D0-4345-920C-000000000002"
            : "D9196C5B-79D0-4345-920C-000000000001")!)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            schoolSlug: schoolSlug,
            tamIntranetService: tamIntranetService,
            isLoading: $isLoading,
            currentURL: $currentURL,
            onSyncStarted: onSyncStarted,
            onSyncCompleted: onSyncCompleted,
            onSyncFailed: onSyncFailed
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = Self.accountDataStore(vocational: vocational)
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.lastReloadTrigger = reloadTrigger
        context.coordinator.lastImportTrigger = importCurrentPageTrigger
        if let initialURL {
            webView.load(URLRequest(url: initialURL))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastReloadTrigger != reloadTrigger {
            context.coordinator.lastReloadTrigger = reloadTrigger
            uiView.reload()
        }
        if context.coordinator.lastImportTrigger != importCurrentPageTrigger {
            context.coordinator.lastImportTrigger = importCurrentPageTrigger
            context.coordinator.startManualImport(from: uiView)
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.cancelPendingWork()
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
        uiView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let schoolSlug: String
        let tamIntranetService: TAMIntranetService
        @Binding var isLoading: Bool
        @Binding var currentURL: URL?
        let onSyncStarted: @MainActor () -> Void
        let onSyncCompleted: @MainActor (TAMSyncPayload) -> Void
        let onSyncFailed: @MainActor (String) -> Void

        var lastReloadTrigger: UUID?
        var lastImportTrigger: UUID?
        private var hasAutoSynced = false
        private var isExtracting = false
        private var requestedGradePages = Set<String>()
        private var autoSyncTask: Task<Void, Never>?
        private var manualImportTask: Task<Void, Never>?

        init(
            schoolSlug: String,
            tamIntranetService: TAMIntranetService,
            isLoading: Binding<Bool>,
            currentURL: Binding<URL?>,
            onSyncStarted: @escaping @MainActor () -> Void,
            onSyncCompleted: @escaping @MainActor (TAMSyncPayload) -> Void,
            onSyncFailed: @escaping @MainActor (String) -> Void
        ) {
            self.schoolSlug = schoolSlug
            self.tamIntranetService = tamIntranetService
            self._isLoading = isLoading
            self._currentURL = currentURL
            self.onSyncStarted = onSyncStarted
            self.onSyncCompleted = onSyncCompleted
            self.onSyncFailed = onSyncFailed
        }

        func cancelPendingWork() {
            autoSyncTask?.cancel()
            autoSyncTask = nil
            manualImportTask?.cancel()
            manualImportTask = nil
            isExtracting = false
        }

        func startManualImport(from webView: WKWebView) {
            manualImportTask?.cancel()
            manualImportTask = Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, !Task.isCancelled else { return }
                await self.extractAndReport(from: webView, includeRemoteFetches: true)
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            let url = webView.url
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoading = true
                if let url {
                    self.currentURL = url
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let url = webView.url
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoading = false
                if let url {
                    self.currentURL = url
                }
            }

            guard let url else { return }
            let host = url.host?.lowercased() ?? ""
            let path = url.path.lowercased()
            let isTAMHost = host == "intranet.tam.ch" || host.hasSuffix(".intranet.tam.ch")
            let isTAMPortal = isTAMHost
                && !path.contains("/login")
                && !path.contains("/oauth")
                && !path.contains("/saml")

            let isGradePage = path.contains("grade") || path.contains("mark") || path.contains("noten")
            guard isTAMPortal, (!hasAutoSynced || isGradePage), !isExtracting else { return }

            autoSyncTask?.cancel()
            autoSyncTask = Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, !Task.isCancelled else { return }
                let authenticated = await self.checkAuthenticatedSession(in: webView)
                guard !Task.isCancelled else { return }
                if authenticated && (!self.hasAutoSynced || isGradePage) {
                    await self.extractAndReport(from: webView, includeRemoteFetches: true)
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleNavigationError(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleNavigationError(error)
        }

        private func handleNavigationError(_ error: Error) {
            let nsError = error as NSError
            let shouldIgnore = (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
                || (nsError.domain == "WebKitErrorDomain" && nsError.code == 102)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoading = false
                if !shouldIgnore {
                    self.onSyncFailed(error.localizedDescription)
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        private func checkAuthenticatedSession(in webView: WKWebView) async -> Bool {
            let script = """
            (() => {
                const textLen = (document.body && document.body.innerText || '').trim().length;
                const visiblePassword = Array.from(document.querySelectorAll('input[type="password"]')).some(el => el.getClientRects().length > 0);
                return !visiblePassword && textLen > 0;
            })();
            """
            do {
                let raw = try await webView.evaluateJavaScript(script)
                return (raw as? Bool) ?? false
            } catch {
                return false
            }
        }

        func extractAndReport(from webView: WKWebView, includeRemoteFetches: Bool) async {
            guard !isExtracting else { return }
            isExtracting = true
            defer { isExtracting = false }

            onSyncStarted()

            do {
                let raw = try await webView.callAsyncJavaScript(
                    TAMPageExtractor.javaScript,
                    arguments: [
                        "schoolSlug": schoolSlug,
                        "includeRemoteFetches": includeRemoteFetches
                    ],
                    in: nil,
                    contentWorld: .page
                )

                guard !Task.isCancelled else { return }
                guard let dict = raw as? [String: Any] else {
                    onSyncCompleted(TAMSyncPayload())
                    return
                }

                let rawDetectedSlug = (dict["detectedSlug"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let detectedSlug = (rawDetectedSlug?.isEmpty == false)
                    ? TAMIntranetService.normalizeSlug(rawDetectedSlug ?? schoolSlug)
                    : TAMIntranetService.normalizeSlug(schoolSlug)
                let discoveredICS = (dict["discoveredICSURL"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanICS = (discoveredICS?.isEmpty == false) ? discoveredICS : nil

                var events: [ICSEvent] = []
                if let timetableJSON = dict["timetableJSON"] as? String,
                   !timetableJSON.isEmpty {
                    events = TAMIntranetService.parseAjaxTimetableResponse(
                        Data(timetableJSON.utf8),
                        schoolSlug: detectedSlug
                    )
                }

                if let cleanICS {
                    if let feedEvents = try? await tamIntranetService.fetchStundenplan(icsURL: cleanICS), !feedEvents.isEmpty {
                        events = feedEvents.map { item in
                            ICSEvent(id: "tam-\(detectedSlug)-\(item.id)", title: item.title, location: item.location,
                                     notes: item.notes, startDate: item.startDate, endDate: item.endDate,
                                     isAllDay: item.isAllDay, isCancelled: item.isCancelled)
                        }
                    }
                    guard !Task.isCancelled else { return }
                }

                var grades: [ExtranetGrade] = []
                if let gradesJSON = dict["gradesJSON"] as? String,
                   !gradesJSON.isEmpty {
                    grades = TAMIntranetService.parseExtractedGradesJSON(
                        Data(gradesJSON.utf8),
                        schoolSlug: detectedSlug
                    )
                }

                hasAutoSynced = !events.isEmpty || !grades.isEmpty || cleanICS != nil
                onSyncCompleted(
                    TAMSyncPayload(
                        events: events,
                        grades: grades,
                        discoveredICSURL: cleanICS,
                        schoolSlug: detectedSlug
                    )
                )
                // A fetched grade-book shell has no course rows until its scripts execute in WebKit.
                if grades.isEmpty, let text = dict["gradePageURL"] as? String,
                   let url = URL(string: text), url.scheme == "https",
                   url.host == webView.url?.host, url.path.hasPrefix("/\(detectedSlug)/"),
                   url != webView.url, requestedGradePages.insert(url.absoluteString).inserted {
                    webView.load(URLRequest(url: url))
                }
            } catch {
                if error is CancellationError || Task.isCancelled {
                    return
                }
                if let urlError = error as? URLError, urlError.code == .cancelled {
                    return
                }
                onSyncFailed(error.localizedDescription)
            }
        }


    }
}

enum TAMPageExtractor {
        static let javaScript: String = #"""
        const slugFromPath = (() => {
            const parts = (location.pathname || "").split("/").filter(Boolean);
            if (location.hostname.endsWith("intranet.tam.ch") && parts.length > 0) {
                const candidate = parts[0].toLowerCase();
                if (!["login", "rest", "api", "assets", "static", "css", "js"].includes(candidate)) {
                    return candidate;
                }
            }
            return (schoolSlug || "bmz").toLowerCase();
        })();

        const isTamHost = location.hostname.endsWith("intranet.tam.ch");
        const baseOrigin = isTamHost ? location.origin : "";

        const result = {
            detectedSlug: slugFromPath,
            discoveredICSURL: null,
            timetableJSON: null,
            gradesJSON: null,
            gradePageURL: null
        };

        const findICSInString = (text) => {
            if (!text) return null;
            const match = text.match(/https?:\/\/[^\s"'<>]+\/rest\/ics\/[^\s"'<>]+?\.ics(?:\?[^\s"'<>]*)?/i);
            if (match) return match[0];
            const relMatch = text.match(/\/[a-z0-9_-]+\/rest\/ics\/[^\s"'<>]+?\.ics(?:\?[^\s"'<>]*)?/i);
            if (relMatch && baseOrigin) return baseOrigin + relMatch[0];
            return null;
        };

        const findICSInDoc = (doc) => {
            if (!doc) return null;
            const links = doc.querySelectorAll('a[href*="rest/ics"], input[value*="rest/ics"], textarea');
            for (const el of links) {
                const candidate = el.getAttribute("href") || el.value || el.textContent || "";
                const found = findICSInString(candidate);
                if (found) return found;
            }
            return findICSInString(doc.documentElement ? doc.documentElement.innerHTML : "");
        };

        const extractGradesFromDoc = (doc) => {
            if (!doc) return [];
            const rows = [];
            const seenKeys = new Set();

            const clean = (s) => (s || "").replace(/\s+/g, " ").trim();
            const parseGradeToken = (txt) => {
                const t = clean(txt).replace(",", ".");
                const m = t.match(/^([1-6](?:\.\d{1,3})?)(?:\s*[*])?$/);
                if (!m) return null;
                const n = parseFloat(m[1]);
                return (!Number.isNaN(n) && n >= 1.0 && n <= 6.0) ? n : null;
            };

            const headingForTable = (tbl) => {
                const detail = tbl.closest("tr.k-detail-row");
                if (detail) {
                    const master = detail.previousElementSibling;
                    const cells = master ? Array.from(master.cells || []).filter(cell => !cell.classList.contains("k-hierarchy-cell")) : [];
                    const label = clean(cells.map(cell => cell.textContent).join(" "));
                    if (label) return label;
                }
                let prev = tbl.previousElementSibling;
                while (prev) {
                    if (/^H[1-5]$/.test(prev.tagName) || prev.classList.contains("card-title") || prev.classList.contains("subject-title")) {
                        const txt = clean(prev.textContent);
                        if (txt.length > 0 && txt.length < 80) return txt;
                    }
                    prev = prev.previousElementSibling;
                }
                for (let parent = tbl.parentElement; parent && parent !== doc.body; parent = parent.parentElement) {
                    for (const sibling of Array.from(parent.children)) {
                        if (sibling === tbl || sibling.contains(tbl) || sibling.querySelector("table")) continue;
                        const label = clean(sibling.textContent);
                        if (label && label.length < 80 && /^(H[1-6]|LEGEND)$/.test(sibling.tagName)) return label;
                    }
                    if (parent.tagName === "TD") {
                        const row = parent.closest("tr");
                        if (row) {
                            const labelCell = Array.from(row.cells).find(cell => cell !== parent && !cell.querySelector("table"));
                            const label = clean(labelCell?.textContent);
                            if (label && label.length < 80 && !/^\d/.test(label)) return label;
                        }
                    }
                }
                const card = tbl.closest("section, article, .card, .panel, .box");
                if (card) {
                    const h = card.querySelector("h1, h2, h3, h4, .card-title, .panel-title, .box-title");
                    if (h) {
                        const txt = clean(h.textContent);
                        if (txt.length > 0 && txt.length < 80) return txt;
                    }
                }
                const section = tbl.closest("fieldset, [data-subject], .subject, .accordion-item");
                if (section) {
                    const label = section.getAttribute("data-subject") || section.querySelector("legend, .accordion-header, .subject-title")?.textContent;
                    if (label) return clean(label);
                }
                return "";
            };

            const tables = doc.querySelectorAll("table");
            for (const table of tables) {
                if (table.querySelector("table")) continue;
                if (table.closest(".k-grid-header")) continue;
                const grid = table.closest(".k-grid");
                const headerTable = grid ? Array.from(grid.querySelectorAll(".k-grid-header table")).find(el => el.closest(".k-grid") === grid) : null;
                const headerRow = Array.from((headerTable || table).rows).find(row => Array.from(row.cells).some(cell => /^(note|notenwert|wert|grade|bewertung|prüfungsnote)$/i.test(clean(cell.textContent))));
                if (!headerRow) continue;
                const headerCells = Array.from(headerRow.cells);
                const headers = headerCells.map(th => clean(th.textContent).toLowerCase());

                const idxSubject = headers.findIndex(h => /fach|subject|modul|kurs|course/.test(h));
                const idxTitle = headers.findIndex(h => /titel|title|prüfung|pruefung|beschreibung|thema|exam|name|kommentar/.test(h));
                const idxGrade = headers.findIndex(h => /^(note|notenwert|wert|grade|bewertung|prüfungsnote)$/.test(h));
                if (idxGrade < 0) continue;
                const idxWeight = headers.findIndex(h => /gewicht|weight|faktor|factor/.test(h));
                const idxDate = headers.findIndex(h => /datum|date/.test(h));

                const tableHeading = headingForTable(table);
                const bodyRows = Array.from(table.rows).filter(tr => tr.closest("table") === table);
                for (const tr of bodyRows) {
                    if (tr.querySelectorAll("th").length > 0 && tr.querySelectorAll("td").length === 0) continue;
                    const cells = Array.from(tr.cells);
                    if (cells.length === 0) continue;
                    const texts = cells.map(td => clean(td.textContent));

                    let gradeVal = null;
                    let resolvedGradeIdx = idxGrade;
                    if (resolvedGradeIdx >= 0 && resolvedGradeIdx < texts.length) {
                        gradeVal = parseGradeToken(texts[resolvedGradeIdx]);
                    }
                    if (gradeVal === null) continue;

                    const rowJoined = texts.join(" ").toLowerCase();
                    if (/^\s*(durchschnitt|schnitt|average|total)\b/.test(rowJoined)) continue;

                    let subject = (idxSubject >= 0 && idxSubject < texts.length) ? texts[idxSubject] : "";
                    let title = (idxTitle >= 0 && idxTitle < texts.length) ? texts[idxTitle] : "";
                    let weight = (idxWeight >= 0 && idxWeight < texts.length) ? texts[idxWeight] : "";
                    let date = (idxDate >= 0 && idxDate < texts.length) ? texts[idxDate] : "";

                    if (!date) {
                        date = texts.find(t => /^\d{1,2}\.\d{1,2}\.\d{2,4}$/.test(t) || /^\d{4}-\d{2}-\d{2}$/.test(t)) || "";
                    }

                    if (!subject) {
                        if (tableHeading && !/noten|grades|übersicht|overview/i.test(tableHeading)) {
                            subject = tableHeading;
                        } else {
                            subject = clean(table.getAttribute("data-subject") || "");
                        }
                    }
                    if (!title) {
                        const textCols = texts.filter((t, i) => i !== resolvedGradeIdx && t !== subject && t !== date && t !== weight && t.length > 0);
                        title = textCols[0] || "";
                    }

                    if (!subject) subject = "Nicht zugeordnet";
                    const key = `${subject.toLowerCase()}|${title.toLowerCase()}|${gradeVal}|${date}|${weight}`;
                    if (seenKeys.has(key)) continue;
                    seenKeys.add(key);

                    rows.push({
                        subject,
                        title,
                        grade: gradeVal,
                        weight: weight || null,
                        date
                    });
                }
            }
            return rows;
        };

        const extractVisibleTimetableFromDoc = (doc) => {
            if (!doc) return [];
            const items = [];
            const clean = (s) => (s || "").replace(/\s+/g, " ").trim();
            const nodes = doc.querySelectorAll("[data-timetable-event], .fc-event, .timetable-entry, .timetable-lesson, .lesson-item");
            for (const el of nodes) {
                const title = clean(el.getAttribute("data-subject") || el.getAttribute("data-title") || el.textContent);
                if (!title) continue;
                const start = el.getAttribute("data-start") || el.getAttribute("data-date") || "";
                const end = el.getAttribute("data-end") || "";
                const room = clean(el.getAttribute("data-room") || el.getAttribute("data-location") || "");
                const className = typeof el.className === "string" ? el.className : "";
                if (start) {
                    items.push({ title, start, end, room, className });
                }
            }
            return items;
        };

        const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
        if (isTamHost && /grade|mark|noten/i.test(location.pathname)) {
            for (let attempt = 0; attempt < 40 && !document.querySelector(".k-master-row"); attempt++) await wait(150);
            const masters = Array.from(document.querySelectorAll(".k-master-row"));
            for (const row of masters) {
                const gridElement = row.closest(".k-grid");
                const grid = window.jQuery && gridElement ? window.jQuery(gridElement).data("kendoGrid") : null;
                if (grid && typeof grid.expandRow === "function") grid.expandRow(row);
            }
            let previous = "";
            let stable = 0;
            for (let attempt = 0; attempt < 60; attempt++) {
                const details = document.querySelectorAll(".k-detail-row .k-grid-content tbody");
                const fingerprint = Array.from(details).map(el => el.textContent).join("|");
                stable = fingerprint && fingerprint === previous ? stable + 1 : 0;
                previous = fingerprint;
                const busy = document.querySelector('.k-loading-mask:not([style*="display: none"])');
                if (details.length >= masters.length && stable >= 3 && !busy) break;
                await wait(150);
            }
        }
        result.discoveredICSURL = findICSInDoc(document);
        let extractedGrades = extractGradesFromDoc(document);
        const visibleLessons = extractVisibleTimetableFromDoc(document);

        if (isTamHost && includeRemoteFetches) {
            const pad = (n) => String(n).padStart(2, "0");
            const fmtDate = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
            const now = new Date();
            const startDt = new Date(now.getTime() - 7 * 86400000);
            const endDt = new Date(now.getTime() + 42 * 86400000);
            const params = new URLSearchParams({
                startDate: fmtDate(startDt),
                endDate: fmtDate(endDt),
                start: String(Math.floor(startDt.getTime() / 1000)),
                end: String(Math.floor(endDt.getTime() / 1000))
            });

            try {
                const ttRes = await fetch(`/${slugFromPath}/timetable/ajax-get-timetable`, {
                    method: "POST",
                    credentials: "include",
                    headers: {
                        "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
                        "X-Requested-With": "XMLHttpRequest",
                        "Accept": "application/json, text/javascript, */*; q=0.01"
                    },
                    body: params.toString()
                });
                if (ttRes.ok) {
                    const ttText = await ttRes.text();
                    if (ttText && (ttText.trim().startsWith("[") || ttText.trim().startsWith("{"))) {
                        result.timetableJSON = ttText;
                    }
                }
            } catch (_) {}

            if (!result.discoveredICSURL) {
                try {
                    const ttPageRes = await fetch(`/${slugFromPath}/timetable`, { credentials: "include" });
                    if (ttPageRes.ok) {
                        const html = await ttPageRes.text();
                        result.discoveredICSURL = findICSInString(html);
                    }
                } catch (_) {}
            }

            if (extractedGrades.length === 0) {
                const candidateURLs = [];
                const links = document.querySelectorAll('a[href]');
                for (const a of links) {
                    const href = a.getAttribute("href") || "";
                    const txt = (a.textContent || "").toLowerCase();
                    if (/noten|grade|gradebook|zeugnis|marks/i.test(href) || /noten|grade|zeugnis|marks/i.test(txt)) {
                        try {
                            const resolved = new URL(href, location.href);
                            if (resolved.origin === location.origin && resolved.protocol === "https:"
                                && (resolved.pathname !== location.pathname || resolved.search !== location.search)
                                && !candidateURLs.includes(resolved.href)) {
                                candidateURLs.push(resolved.href);
                                if (!result.gradePageURL) result.gradePageURL = resolved.href;
                            }
                        } catch (_) {}
                    }
                }

                for (const url of candidateURLs.slice(0, 3)) {
                    try {
                        const res = await fetch(url, { credentials: "include" });
                        if (!res.ok) continue;
                        const html = await res.text();
                        const doc = new DOMParser().parseFromString(html, "text/html");
                        const found = extractGradesFromDoc(doc);
                        if (found.length > 0) {
                            extractedGrades = extractedGrades.concat(found);
                        }
                        if (!result.discoveredICSURL) {
                            result.discoveredICSURL = findICSInDoc(doc);
                        }
                    } catch (_) {}
                }
            }
        }

        if (!result.timetableJSON && visibleLessons.length > 0) {
            result.timetableJSON = JSON.stringify(visibleLessons);
        }
        if (extractedGrades.length > 0) {
            result.gradesJSON = JSON.stringify(extractedGrades);
        }

        return result;
        """#
}

struct TAMConnectionsView: View {
    @Bindable var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
            account(vocational: false)
            Divider()
            account(vocational: true)
            if let error = store.tamSync.lastError { Text(error).foregroundStyle(.red) }
        }
    }

    private func account(vocational: Bool) -> some View {
        let l10n = L10n(store.preferences.language)
        let connected = vocational ? store.preferences.tam.vocationalIsConnected : store.preferences.tam.isConnected
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(vocational ? "Berufsschule" : "BMS").font(BBCTypography.cardTitle)
                Spacer()
                Text(connected ? l10n.connected : l10n.notConnected).font(BBCTypography.caption)
            }
            Picker(l10n.tamSchoolPickerLabel, selection: Binding(
                get: { vocational ? store.preferences.tam.vocationalSchoolSlug : store.preferences.tam.schoolSlug },
                set: { slug in store.updatePreferences {
                    if vocational { $0.tam.vocationalSchoolSlug = slug; $0.tam.vocationalIsConnected = false }
                    else { $0.tam.schoolSlug = slug; $0.tam.isConnected = false }
                } }
            )) {
                ForEach(TAMSchoolCatalog.allSchools) { Text($0.name).tag($0.slug) }
            }
            Button(l10n.tamSignInAndSync) { store.openTAMLoginAndSync(vocational: vocational) }
                .buttonStyle(.borderedProminent)
            TextField(l10n.tamICSPlaceholder, text: Binding(
                get: { vocational ? store.preferences.tam.vocationalICSURL : store.preferences.tam.stundenplanICSURL },
                set: { value in store.updatePreferences {
                    if vocational { $0.tam.vocationalICSURL = value } else { $0.tam.stundenplanICSURL = value }
                } }
            ))
            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            Button(l10n.saveAndSync) { Task { await store.refreshTAMStundenplan() } }
            if connected {
                Button(l10n.signOut) { Task { await store.disconnectTAMAccount(vocational: vocational) } }
            }
        }
    }
}
