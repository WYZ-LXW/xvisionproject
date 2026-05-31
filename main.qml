pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

ApplicationWindow {
    id: root

    required property var nodeRegistry
    required property var dataTypeRegistry
    required property var documentManager
    required property var modelCatalog
    required property var workflowTemplates
    required property var nodeModel
    required property var connectionModel
    required property var workflowManager
    required property var graphExecutor

    property bool executionRunning: root.graphExecutor ? root.graphExecutor.running : false
    property bool anyExecutionRunning: root.documentManager ? root.documentManager.anyRuntimeRunning : root.executionRunning
    property var schemaDiagnostics: []
    property var modelDiagnostics: []
    property var runtimeDiagnostics: []
    property var backendStatuses: []
    property var diagnostics: []
    property var selectedNodeData: null
    property string diagnosticsTitle: "Diagnostics"
    property bool suppressNextExecutionError: false
    property string activeWorkspaceSection: "Queue"
    property var executionQueue: []
    property var executionHistory: []
    property string assetSearchText: ""
    property string assetCategoryFilter: ""
    property string pendingModelRootCategory: ""
    property string workflowTemplateSearchText: ""
    property string workflowTemplateCategoryFilter: ""
    property var historyDiagnosticPreview: []
    property string historyDiagnosticTitle: "Run Diagnostics"
    property string lastFailedNodeId: ""
    property string lastFailedNodeMessage: ""
    property int nextExecutionRequestId: 1
    property var activeExecutionItem: null
    property var activeExecutionStartedAt: null
    property bool activeExecutionRecorded: false
    property var pendingSnapshotRunItem: null
    property string pendingSnapshotRunSource: ""
    property bool runPendingSnapshotAfterSave: false
    property string transientWorkflowSnapshot: ""
    property bool allowCloseWithoutPrompt: false
    property bool shutdownPrepared: false
    property int pendingCloseTabId: 0
    property bool pendingCloseAfterSave: false

    readonly property int diagnosticCount: root.diagnostics.length
    readonly property int diagnosticErrorCount: {
        let count = 0
        for (let i = 0; i < root.diagnostics.length; ++i) {
            if ((root.diagnostics[i].severity || "error") === "error") {
                ++count
            }
        }
        return count
    }
    readonly property int diagnosticWarningCount: {
        let count = 0
        for (let i = 0; i < root.diagnostics.length; ++i) {
            if ((root.diagnostics[i].severity || "error") === "warning") {
                ++count
            }
        }
        return count
    }
    readonly property int diagnosticInfoCount: Math.max(0, root.diagnosticCount - root.diagnosticErrorCount - root.diagnosticWarningCount)
    readonly property bool diagnosticsHaveErrors: root.diagnosticErrorCount > 0

    function diagnosticCategory(issue) {
        const source = String(issue && issue.source ? issue.source : "").toLowerCase()
        const code = String(issue && issue.code ? issue.code : "").toLowerCase()
        const message = String(issue && issue.message ? issue.message : "").toLowerCase()
        if (source === "schema") {
            return "Schema"
        }
        if (code.indexOf("memory") >= 0
                || code.indexOf("cuda") >= 0
                || message.indexOf("out of memory") >= 0
                || message.indexOf("page file") >= 0) {
            return "Memory"
        }
        if (code.indexOf("dependency") >= 0
                || message.indexOf("dependency") >= 0
                || message.indexOf("package") >= 0
                || message.indexOf("install") >= 0) {
            return "Dependency"
        }
        if (code.indexOf("model") >= 0
                || code.indexOf("checkpoint") >= 0
                || code.indexOf("vae") >= 0
                || code.indexOf("clip") >= 0
                || code.indexOf("lora") >= 0
                || code.indexOf("controlnet") >= 0
                || code.indexOf("resource") >= 0) {
            return "Model"
        }
        if (code.indexOf("mismatch") >= 0
                || code.indexOf("connection") >= 0
                || code.indexOf("port") >= 0
                || code.indexOf("terminal") >= 0
                || code.indexOf("input") >= 0) {
            return "Graph"
        }
        if (code.indexOf("backend") >= 0
                || code.indexOf("runtime") >= 0
                || code.indexOf("cache") >= 0) {
            return "Runtime"
        }
        return source === "" ? "General" : source.charAt(0).toUpperCase() + source.slice(1)
    }

    function diagnosticAction(issue) {
        const code = String(issue && issue.code ? issue.code : "").toLowerCase()
        const message = String(issue && issue.message ? issue.message : "").toLowerCase()
        if (code === "flux_system_memory_guard") {
            return "Use a lighter Flux workflow, close memory-heavy apps, or increase Windows page file before running."
        }
        if (code === "cuda_out_of_memory" || message.indexOf("out of memory") >= 0) {
            return "Release backend memory, reduce image size/steps/batch, or use CPU/offload memory mode."
        }
        if (code.indexOf("auto_model_unresolved") >= 0 || code.indexOf("model_resource_missing") >= 0) {
            return "Select an existing local model file or put a compatible model under the expected models folder."
        }
        if (code.indexOf("model_family_mismatch") >= 0 || code.indexOf("family_mismatch") >= 0) {
            return "Keep SD and Flux loaders, encoders, LoRA, ControlNet, and sampler nodes in the same model family."
        }
        if (code.indexOf("controlnet_aux_dependency") >= 0) {
            return "Install the optional preprocessor dependency and keep annotator weights in the configured aux folder."
        }
        if (code.indexOf("file_selector") >= 0) {
            return "Choose a real local image file before running this workflow."
        }
        if (code.indexOf("port_type_mismatch") >= 0 || code.indexOf("missing_input") >= 0) {
            return "Reconnect the node ports so every required input receives the expected data type."
        }
        return ""
    }

    function diagnosticSeverityColor(severity) {
        if (severity === "error") {
            return "#ff8f8f"
        }
        if (severity === "warning") {
            return "#fbbf24"
        }
        return "#9ca3af"
    }

    function diagnosticRowColor(severity) {
        if (severity === "error") {
            return "#332020"
        }
        if (severity === "warning") {
            return "#302f22"
        }
        return "#252a30"
    }

    function diagnosticBorderColor(severity) {
        if (severity === "error") {
            return "#7a3030"
        }
        if (severity === "warning") {
            return "#6f6226"
        }
        return "#3f4a5a"
    }

    function normalizeDiagnostic(source, issue) {
        const portIndex = issue && issue.portIndex !== undefined ? issue.portIndex : -1
        let location = issue && issue.location ? issue.location : ""
        if (location === "" && portIndex >= 0) {
            location = "port " + portIndex
        }

        let message = issue && issue.message ? issue.message : String(issue)
        if (issue && issue.traceback) {
            message += "\n\n" + issue.traceback
        }

        return {
            source: source,
            severity: issue && issue.severity ? issue.severity : "error",
            code: issue && issue.code ? issue.code : "",
            nodeId: issue && issue.nodeId ? issue.nodeId : "",
            nodeType: issue && issue.nodeType ? issue.nodeType : "",
            location: location,
            message: message,
            category: issue && issue.category ? issue.category : root.diagnosticCategory({
                source: source,
                severity: issue && issue.severity ? issue.severity : "error",
                code: issue && issue.code ? issue.code : "",
                message: message
            }),
            action: issue && issue.action ? issue.action : root.diagnosticAction({
                code: issue && issue.code ? issue.code : "",
                message: message
            })
        }
    }

    function rebuildDiagnostics() {
        root.diagnostics = root.schemaDiagnostics.concat(root.modelDiagnostics).concat(root.runtimeDiagnostics)
    }

    function refreshSchemaDiagnostics() {
        const issues = root.nodeRegistry ? root.nodeRegistry.getSchemaIssues() : []
        const normalized = []
        for (let i = 0; i < issues.length; ++i) {
            normalized.push(root.normalizeDiagnostic("Schema", issues[i]))
        }
        root.schemaDiagnostics = normalized
        root.rebuildDiagnostics()
    }

    function refreshModelDiagnostics() {
        const issues = root.modelCatalog ? root.modelCatalog.diagnostics : []
        const normalized = []
        for (let i = 0; i < issues.length; ++i) {
            normalized.push(root.normalizeDiagnostic("Models", issues[i]))
        }
        root.modelDiagnostics = normalized
        root.rebuildDiagnostics()
    }

    function rescanModels() {
        if (!root.modelCatalog) {
            return
        }
        root.modelCatalog.reload()
        root.refreshModelDiagnostics()
        statusLabel.text = "Model catalog refreshed"
    }

    function modelCategoryLabel(categoryId) {
        if (!root.modelCatalog) {
            return categoryId || "All"
        }
        const categories = root.modelCatalog.categories || []
        for (let i = 0; i < categories.length; ++i) {
            if (categories[i].id === categoryId) {
                return categories[i].label
            }
        }
        return categoryId || "All"
    }

    function filteredModelResources() {
        const rows = root.modelCatalog ? (root.modelCatalog.resourceRows || []) : []
        const query = root.assetSearchText.toLowerCase()
        const category = root.assetCategoryFilter
        const result = []
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i]
            if (category !== "" && row.categoryId !== category) {
                continue
            }
            const text = [
                row.name || "",
                row.categoryLabel || "",
                row.family || "",
                row.role || "",
                row.format || "",
                row.path || ""
            ].join(" ").toLowerCase()
            if (query === "" || text.indexOf(query) >= 0) {
                result.push(row)
            }
        }
        return result
    }

    function addModelRoot(categoryId, folderUrl) {
        if (!root.modelCatalog || !folderUrl || String(folderUrl) === "") {
            return
        }
        let path = String(folderUrl)
        if (path.startsWith("file:///")) {
            path = path.length > 9 && path.charAt(9) === ":" ? path.substring(8) : path.substring(7)
        }
        path = decodeURIComponent(path)
        const ok = categoryId === ""
                ? root.modelCatalog.addExternalRoot(path)
                : root.modelCatalog.addCategoryRoot(categoryId, path)
        statusLabel.text = ok ? "Model root added" : "Model root was not added"
        if (ok) {
            root.refreshModelDiagnostics()
        }
    }

    function removeModelRoot(rootInfo) {
        if (!root.modelCatalog || !rootInfo || !rootInfo.path) {
            return
        }
        const categoryId = rootInfo.categoryId || ""
        const ok = categoryId === ""
                ? root.modelCatalog.removeExternalRoot(rootInfo.path)
                : root.modelCatalog.removeCategoryRoot(categoryId, rootInfo.path)
        statusLabel.text = ok ? "Model root removed" : "Model root was not removed"
        if (ok) {
            root.refreshModelDiagnostics()
        }
    }

    function modelRootCategoryOptions() {
        return [
            { label: "All model families", id: "" },
            { label: "Flux", id: "flux_model" },
            { label: "Flux LoRA", id: "flux_lora" },
            { label: "Flux ControlNet", id: "flux_controlnet" },
            { label: "ControlNet Aux", id: "controlnet_aux" },
            { label: "Vision Models", id: "vision_model" },
            { label: "YOLO", id: "yolo" },
            { label: "SAM", id: "sam" },
            { label: "OCR", id: "ocr" }
        ]
    }

    function reloadWorkflowTemplates() {
        if (root.workflowTemplates) {
            root.workflowTemplates.reload()
            statusLabel.text = "Workflow templates refreshed"
        }
    }

    function workflowTemplateCategoryLabel(categoryId) {
        if (!root.workflowTemplates || categoryId === "") {
            return "All template groups"
        }
        const categories = root.workflowTemplates.categories || []
        for (let i = 0; i < categories.length; ++i) {
            if (categories[i].id === categoryId) {
                return categories[i].label
            }
        }
        return categoryId
    }

    function loadWorkflowTemplate(templateItem) {
        if (!templateItem || !templateItem.fileUrl) {
            statusLabel.text = "Template is missing its workflow file"
            return
        }
        root.loadWorkflowFrom(templateItem.fileUrl)
        root.activeWorkspaceSection = "Workflows"
    }

    function filteredWorkflowTemplates() {
        return root.workflowTemplates
                ? root.workflowTemplates.filteredTemplates(root.workflowTemplateSearchText, root.workflowTemplateCategoryFilter)
                : []
    }

    function templateReadiness(templateItem) {
        const requirements = templateItem && templateItem.requirements ? templateItem.requirements : []
        let missing = 0
        let warnings = templateItem && templateItem.heavy ? 1 : 0
        for (let i = 0; i < requirements.length; ++i) {
            const req = requirements[i]
            if (!req || req.optional === true) {
                continue
            }
            const value = req.value || "auto"
            let ready = false
            if (root.modelCatalog) {
                const info = root.modelCatalog.resourceInfo(req.categoryId, value)
                ready = info && (info.status === "ready"
                                 || info.status === "manual_ready"
                                 || info.status === "auto_ready")
            }
            if (!ready) {
                missing += 1
            }
        }
        const status = missing > 0 ? "missing" : (warnings > 0 ? "warning" : "ready")
        return {
            status: status,
            missing: missing,
            warnings: warnings,
            text: missing > 0
                  ? missing + " required model slot(s) need attention"
                  : (warnings > 0 ? "Heavy workflow, run deliberately" : "Ready to load")
        }
    }

    function templateReadinessColor(status) {
        if (status === "missing") {
            return "#ff8f8f"
        }
        if (status === "warning") {
            return "#fbbf24"
        }
        return "#5fbf7a"
    }

    function shouldKeepRuntimeDiagnostic(issue) {
        const severity = issue && issue.severity ? issue.severity : "info"
        if (severity !== "info") {
            return true
        }
        const code = issue && issue.code ? issue.code : ""
        return code === "runtime_info"
                || code === "model_catalog"
                || code === "plugin_diagnostic"
                || code === "memory_released"
                || code === "backend_memory_released"
                || code === "backend_memory_released_after_run"
    }

    function clearRuntimeDiagnostics() {
        root.runtimeDiagnostics = []
        root.rebuildDiagnostics()
    }

    function setRuntimeDiagnostics(source, issues) {
        const normalized = []
        for (let i = 0; i < issues.length; ++i) {
            normalized.push(root.normalizeDiagnostic(source, issues[i]))
        }
        root.runtimeDiagnostics = normalized
        root.rebuildDiagnostics()
    }

    function appendRuntimeDiagnostic(source, issue) {
        if (!root.shouldKeepRuntimeDiagnostic(issue)) {
            return
        }
        const normalized = root.normalizeDiagnostic(source, issue)
        const nextDiagnostics = root.runtimeDiagnostics.slice()
        nextDiagnostics.push(normalized)
        root.runtimeDiagnostics = nextDiagnostics
        root.rebuildDiagnostics()
    }

    function setExecutionDiagnostic(message) {
        const oom = root.isOutOfMemoryMessage(message)
        root.appendRuntimeDiagnostic("Execution", {
            severity: "error",
            code: oom ? "cuda_out_of_memory" : "execution_error",
            message: message
        })
    }

    function isOutOfMemoryMessage(message) {
        const text = String(message || "").toLowerCase()
        return text.indexOf("out of memory") >= 0
                || text.indexOf("outofmemoryerror") >= 0
                || text.indexOf("cublas_status_alloc_failed") >= 0
                || (text.indexOf("cuda") >= 0 && text.indexOf("memory") >= 0)
    }

    function openDiagnostics(title) {
        root.diagnosticsTitle = title || "Diagnostics"
        diagnosticsDialog.open()
    }

    function bindCurrentDocumentObjects() {
        if (!root.documentManager) {
            return
        }

        root.nodeModel = root.documentManager.currentNodeModel
        root.connectionModel = root.documentManager.currentConnectionModel
        root.workflowManager = root.documentManager.currentWorkflowManager
        root.graphExecutor = root.documentManager.currentGraphExecutor
        root.executionRunning = root.graphExecutor ? root.graphExecutor.running : false
        root.refreshSelectedNodeData()
    }

    function detachCurrentDocumentObjects() {
        canvas.selectedNodeId = ""
        canvas.selectedNodeX = 0
        canvas.selectedNodeY = 0
        canvas.hoveredPort = null
        canvas.isConnecting = false
        canvas.connectStartPort = null
        canvas.connectCurrentPos = Qt.point(0, 0)
        canvas.nodeUIItems = ({})
        root.selectedNodeData = null
        root.nodeModel = null
        root.connectionModel = null
        root.workflowManager = null
        root.graphExecutor = null
        root.executionRunning = false
    }

    function prepareApplicationShutdown() {
        if (root.shutdownPrepared) {
            return
        }
        root.shutdownPrepared = true
        root.captureActiveWorkflowTab()
        root.detachCurrentDocumentObjects()
        if (root.documentManager) {
            root.documentManager.shutdownRuntimes()
        }
    }

    function workflowDisplayName(fileUrl) {
        if (!fileUrl || fileUrl === "") {
            return "Untitled"
        }
        const normalized = decodeURIComponent(String(fileUrl)).replace(/\\/g, "/")
        return normalized.substring(normalized.lastIndexOf("/") + 1)
    }

    function normalizedWorkflowFileKey(fileUrl) {
        if (!fileUrl || String(fileUrl) === "") {
            return ""
        }

        let key = decodeURIComponent(String(fileUrl)).replace(/\\/g, "/")
        if (key.startsWith("file:///")) {
            key = key.substring(8)
        } else if (key.startsWith("file://")) {
            key = key.substring(7)
        }
        return key.toLowerCase()
    }

    function workflowTabForFile(fileUrl) {
        return root.documentManager ? root.documentManager.tabForFile(fileUrl) : 0
    }

    function workflowDirty() {
        return root.workflowManager ? root.workflowManager.dirty : false
    }

    function workflowTabById(tabId) {
        return root.documentManager && root.documentManager.hasTab(tabId) ? tabId : 0
    }

    function activeWorkflowTab() {
        return root.documentManager ? root.documentManager.currentTabId : 0
    }

    function workflowTabTitle(tabId) {
        return root.documentManager ? root.documentManager.tabTitle(tabId) : "Untitled"
    }

    function workflowDocumentId(tabId) {
        return tabId > 0 ? "tab_" + tabId : "tab_default"
    }

    function activeWorkflowDocumentId() {
        return root.documentManager ? root.documentManager.currentDocumentId() : "tab_default"
    }

    function syncRuntimeDocumentId() {
        if (root.graphExecutor) {
            root.graphExecutor.documentId = root.activeWorkflowDocumentId()
        }
    }

    function workflowTabDirty(tabId) {
        if (!tabId || !root.documentManager) {
            return false
        }
        return root.documentManager.tabDirty(tabId)
    }

    function anyWorkflowRunning() {
        return root.anyExecutionRunning
    }

    function currentWorkflowSnapshot() {
        return root.workflowManager ? root.workflowManager.currentWorkflowJson() : ""
    }

    function syncAfterWorkflowHistoryChange() {
        if (root.documentManager && canvas) {
            canvas.nodeIdCounter = Math.max(1, root.documentManager.currentNextNodeId())
        }
        if (canvas.selectedNodeId !== "" && root.nodeModel) {
            const selected = root.nodeModel.getNode(canvas.selectedNodeId)
            if (!selected || selected.nodeId === undefined || selected.nodeId === "") {
                canvas.selectedNodeId = ""
                canvas.selectedNodeX = 0
                canvas.selectedNodeY = 0
            }
        }
        root.refreshSelectedNodeData()
        root.captureActiveWorkflowTab()
    }

    function commitWorkflowEdit(label, beforeSnapshot) {
        if (!root.documentManager || !beforeSnapshot || beforeSnapshot === "") {
            return false
        }

        const changed = root.documentManager.commitCurrentWorkflowSnapshot(label, beforeSnapshot)
        if (changed) {
            root.syncAfterWorkflowHistoryChange()
        }
        return changed
    }

    function undoWorkflowEdit() {
        if (!root.documentManager || root.anyWorkflowRunning() || !root.documentManager.canUndo) {
            return
        }
        if (root.documentManager.undo()) {
            root.syncAfterWorkflowHistoryChange()
            statusLabel.text = "Undo"
        }
    }

    function redoWorkflowEdit() {
        if (!root.documentManager || root.anyWorkflowRunning() || !root.documentManager.canRedo) {
            return
        }
        if (root.documentManager.redo()) {
            root.syncAfterWorkflowHistoryChange()
            statusLabel.text = "Redo"
        }
    }

    function updateNodeParamWithUndo(nodeId, paramName, value) {
        if (!root.nodeModel || nodeId === "" || paramName === "") {
            return
        }

        const before = root.currentWorkflowSnapshot()
        root.nodeModel.updateNodeParam(nodeId, paramName, value)
        root.commitWorkflowEdit("Edit " + paramName, before)
    }

    function deleteNodeWithUndo(nodeId) {
        if (!root.nodeModel || !root.connectionModel || nodeId === "") {
            return
        }

        const before = root.currentWorkflowSnapshot()
        if (canvas.selectedNodeId === nodeId) {
            canvas.selectedNodeId = ""
        }
        root.connectionModel.removeConnectionsByNode(nodeId)
        root.nodeModel.removeNode(nodeId)
        root.commitWorkflowEdit("Delete Node", before)
    }

    function disconnectPortWithUndo(nodeId, portIndex, isInput) {
        if (!root.connectionModel || nodeId === "") {
            return
        }

        const before = root.currentWorkflowSnapshot()
        root.connectionModel.removeConnectionByPort(nodeId, portIndex, isInput)
        root.commitWorkflowEdit("Disconnect Port", before)
    }

    function addConnectionWithUndo(fromNodeId, fromPortIndex, toNodeId, toPortIndex) {
        if (!root.connectionModel || fromNodeId === "" || toNodeId === "") {
            return
        }

        const before = root.currentWorkflowSnapshot()
        root.connectionModel.addConnection(fromNodeId, fromPortIndex, toNodeId, toPortIndex)
        root.commitWorkflowEdit("Connect Nodes", before)
    }

    function workflowDisplayTitle() {
        const name = root.documentManager ? root.documentManager.currentTitle
                                          : root.workflowDisplayName(root.workflowManager ? root.workflowManager.currentFileUrl : "")
        return root.workflowDirty() ? name + " *" : name
    }

    function captureActiveWorkflowTab() {
        if (root.documentManager) {
            root.documentManager.refreshCurrentTabMetadata()
        }
    }

    function ensureWorkflowTabs() {
        root.bindCurrentDocumentObjects()
    }

    function createNewWorkflowTab() {
        if (!root.documentManager || root.anyWorkflowRunning()) {
            return
        }

        root.documentManager.createNewTab()
        root.bindCurrentDocumentObjects()
        root.transientWorkflowSnapshot = ""
        root.resetCanvasForWorkflow(1)
        statusLabel.text = "New workflow tab"
    }

    function switchWorkflowTab(tabId) {
        if (!root.documentManager || root.anyWorkflowRunning() || tabId === root.documentManager.currentTabId) {
            return
        }

        root.captureActiveWorkflowTab()
        if (!root.documentManager.switchToTab(tabId)) {
            statusLabel.text = "Workflow tab failed to switch"
            return
        }

        root.bindCurrentDocumentObjects()
        root.transientWorkflowSnapshot = ""
        root.resetCanvasForWorkflow(root.documentManager.currentNextNodeId())
        statusLabel.text = "Switched: " + root.workflowTabTitle(tabId)
    }

    function refreshSelectedNodeData() {
        root.selectedNodeData = canvas.selectedNodeId !== "" && root.nodeModel
                ? root.nodeModel.getNode(canvas.selectedNodeId)
                : null
    }

    function resetCanvasForWorkflow(nextNodeId) {
        canvas.selectedNodeId = ""
        canvas.selectedNodeX = 0
        canvas.selectedNodeY = 0
        root.selectedNodeData = null
        canvas.hoveredPort = null
        canvas.isConnecting = false
        canvas.connectStartPort = null
        canvas.connectCurrentPos = Qt.point(0, 0)
        canvas.nodeIdCounter = Math.max(1, nextNodeId)
        canvas.scaleFactor = 1.0
        canvas.contentX = 0
        canvas.contentY = 0
        canvas.updateStatus()
        root.clearRuntimeDiagnostics()
        root.syncRuntimeDocumentId()
    }

    function newWorkflow() {
        if (!root.workflowManager || root.anyWorkflowRunning()) {
            return
        }
        root.createNewWorkflowTab()
    }

    function closeWorkflowTab(tabId) {
        if (!root.documentManager || root.anyWorkflowRunning()) {
            return false
        }

        const title = root.workflowTabTitle(tabId)
        const closingCurrentTab = tabId === root.documentManager.currentTabId
        if (closingCurrentTab) {
            root.detachCurrentDocumentObjects()
        }
        if (!root.documentManager.closeTab(tabId)) {
            if (closingCurrentTab) {
                root.bindCurrentDocumentObjects()
            }
            statusLabel.text = "Workflow tab failed to close"
            return false
        }

        root.bindCurrentDocumentObjects()
        root.transientWorkflowSnapshot = ""
        root.resetCanvasForWorkflow(root.documentManager.currentNextNodeId())
        statusLabel.text = "Closed: " + title
        return true
    }

    function requestCloseWorkflowTab(tabId) {
        if (!root.documentManager || root.anyWorkflowRunning() || !root.documentManager.hasTab(tabId)) {
            return
        }

        if (tabId !== root.documentManager.currentTabId) {
            root.switchWorkflowTab(tabId)
        }

        if (root.workflowTabDirty(tabId)) {
            root.pendingCloseTabId = tabId
            closeWorkflowDialog.open()
            return
        }

        root.closeWorkflowTab(tabId)
    }

    function clearPendingCloseWorkflowTab() {
        root.pendingCloseTabId = 0
        root.pendingCloseAfterSave = false
    }

    function saveAndClosePendingWorkflowTab() {
        const tabId = root.pendingCloseTabId
        if (!tabId || !root.documentManager || !root.documentManager.hasTab(tabId)) {
            root.clearPendingCloseWorkflowTab()
            closeWorkflowDialog.close()
            return
        }

        if (tabId !== root.documentManager.currentTabId) {
            root.switchWorkflowTab(tabId)
        }

        root.pendingCloseAfterSave = true
        closeWorkflowDialog.close()
        if (!root.workflowManager.hasCurrentFile()) {
            saveDialog.open()
            return
        }

        if (root.saveCurrentWorkflow()) {
            root.clearPendingCloseWorkflowTab()
            root.closeWorkflowTab(tabId)
        } else {
            root.clearPendingCloseWorkflowTab()
            statusLabel.text = "Save failed"
        }
    }

    function discardAndClosePendingWorkflowTab() {
        const tabId = root.pendingCloseTabId
        root.clearPendingCloseWorkflowTab()
        closeWorkflowDialog.close()
        if (tabId) {
            root.closeWorkflowTab(tabId)
        }
    }

    function saveWorkflowTo(fileUrl) {
        if (!root.workflowManager || !fileUrl || String(fileUrl) === "") {
            return false
        }
        if (root.workflowManager.saveWorkflow(String(fileUrl))) {
            root.transientWorkflowSnapshot = ""
            root.captureActiveWorkflowTab()
            statusLabel.text = "Saved: " + root.workflowDisplayName(root.workflowManager.currentFileUrl)
            return true
        }
        statusLabel.text = "Save failed"
        return false
    }

    function saveCurrentWorkflow() {
        if (!root.workflowManager) {
            return false
        }
        if (!root.workflowManager.hasCurrentFile()) {
            saveDialog.open()
            return false
        }
        if (root.workflowManager.saveCurrentWorkflow()) {
            root.transientWorkflowSnapshot = ""
            root.captureActiveWorkflowTab()
            statusLabel.text = "Saved: " + root.workflowDisplayName(root.workflowManager.currentFileUrl)
            return true
        }
        statusLabel.text = "Save failed"
        return false
    }

    function loadWorkflowFrom(fileUrl) {
        if (!root.workflowManager || !fileUrl || String(fileUrl) === "") {
            return
        }
        root.ensureWorkflowTabs()
        root.captureActiveWorkflowTab()

        const existingTab = root.workflowTabForFile(fileUrl)
        if (existingTab) {
            root.switchWorkflowTab(existingTab)
            statusLabel.text = "Switched to open workflow: " + root.workflowTabTitle(existingTab)
            return
        }

        if (!root.workflowIsEmptyScratch()) {
            root.createNewWorkflowTab()
        }

        const maxNodeId = root.workflowManager.loadWorkflow(String(fileUrl))
        if (maxNodeId >= 0) {
            if (root.documentManager) {
                root.documentManager.clearCurrentUndoStack()
            }
            root.transientWorkflowSnapshot = ""
            root.resetCanvasForWorkflow(maxNodeId + 1)
            root.captureActiveWorkflowTab()
            statusLabel.text = "Loaded: " + root.workflowDisplayName(root.workflowManager.currentFileUrl)
        } else {
            statusLabel.text = "Load failed"
        }
    }

    function workflowIsEmptyScratch() {
        return root.workflowManager
                && !root.workflowManager.hasCurrentFile()
                && root.workflowManager.nodeCount() === 0
                && root.workflowManager.connectionCount() === 0
    }

    function dirtyWorkflowTabs() {
        return []
    }

    function hasDirtyWorkflowTabs() {
        return root.documentManager ? root.documentManager.hasDirtyTabs() : false
    }

    function dirtyWorkflowSummary() {
        return root.documentManager ? root.documentManager.dirtySummary() : "No unsaved workflows."
    }

    function clearExecutionCache() {
        if (!root.graphExecutor || root.anyWorkflowRunning()) {
            return
        }
        root.graphExecutor.clearExecutionCache()
        statusLabel.text = "Execution cache cleared"
    }

    function freeGpuMemory() {
        if (!root.documentManager || root.anyWorkflowRunning()) {
            return
        }

        const ok = root.documentManager.freeAllPythonBackendMemory()
        statusLabel.text = ok ? "Python backend GPU memory released" : "GPU memory release failed"
        root.refreshBackendStatusDiagnostics(false)
    }

    function formatBytes(bytes) {
        const value = Number(bytes || 0)
        if (value <= 0) {
            return "0 MB"
        }
        const mb = value / (1024 * 1024)
        if (mb < 1024) {
            return mb.toFixed(0) + " MB"
        }
        return (mb / 1024).toFixed(2) + " GB"
    }

    function backendPolicyLabel(policy) {
        return policy === "release_after_run" ? "Release After Run" : "Keep Models"
    }

    function backendStateLabel(status) {
        if (!status) {
            return "Unknown"
        }
        if (status.statusError) {
            return "Error"
        }
        if (status.statusUnavailable) {
            return status.running ? "Running" : "Unavailable"
        }
        if (status.running) {
            return "Running"
        }
        return status.backendStarted ? "Started" : "Idle"
    }

    function backendStateColor(status) {
        if (!status) {
            return "#9ca3af"
        }
        if (status.statusError) {
            return "#ff8f8f"
        }
        if (status.running || status.statusUnavailable) {
            return "#fbbf24"
        }
        return status.backendStarted ? "#5fbf7a" : "#9ca3af"
    }

    function backendCacheSummary(status) {
        if (!status) {
            return "cache: 0, objects: 0"
        }
        if (!status.backendStarted) {
            return "cache: 0, objects: 0"
        }
        return "cache: " + (status.cacheEntries || 0) + ", objects: " + (status.objectEntries || 0)
    }

    function backendCudaSummary(status) {
        if (!status) {
            return "runtime status unavailable"
        }
        if (status.statusUnavailable) {
            return status.message || "Backend status is unavailable while this workflow is running."
        }
        if (status.statusError) {
            return "error: " + status.statusError
        }
        if (!status.backendStarted) {
            return "backend process is not started"
        }
        if (status.cudaError) {
            return "CUDA status error: " + status.cudaError
        }
        if (!status.cudaAvailable) {
            return "CUDA unavailable"
        }

        let summary = "CUDA available"
        if (status.cudaDevice) {
            summary += ": " + status.cudaDevice
        }
        if (status.backendPid) {
            summary += " | pid: " + status.backendPid
        }
        return summary
    }

    function backendMemorySummary(status) {
        if (!status) {
            return "allocated: 0 MB, reserved: 0 MB"
        }
        if (!status.backendStarted || !status.cudaAvailable) {
            return "allocated: 0 MB, reserved: 0 MB"
        }

        let summary = "allocated: " + root.formatBytes(status.cudaAllocatedBytes)
                + ", reserved: " + root.formatBytes(status.cudaReservedBytes)
        if (status.cudaFreeBytes) {
            summary += ", free: " + root.formatBytes(status.cudaFreeBytes)
        }
        if (status.cudaTotalBytes) {
            summary += ", total: " + root.formatBytes(status.cudaTotalBytes)
        }
        return summary
    }

    function refreshBackendStatusDiagnostics(openPanel) {
        if (!root.documentManager) {
            return
        }

        const statuses = root.documentManager.pythonBackendStatuses()
        root.backendStatuses = statuses
        const diagnostics = []
        let startedCount = 0
        let runningCount = 0
        for (let i = 0; i < statuses.length; ++i) {
            const status = statuses[i]
            const started = status.backendStarted === true
            const running = status.running === true
            if (started) {
                startedCount += 1
            }
            if (running) {
                runningCount += 1
            }

            let message = "tab " + status.tabId + ": " + status.title
                    + "\nstate: " + root.backendStateLabel(status)
                    + "\npolicy: " + root.backendPolicyLabel(status.releasePolicy)
                    + "\n" + root.backendCudaSummary(status)
                    + "\n" + root.backendMemorySummary(status)
                    + "\n" + root.backendCacheSummary(status)

            diagnostics.push({
                severity: status.statusError ? "warning" : "info",
                code: "backend_status",
                message: message
            })
        }

        root.setRuntimeDiagnostics("Runtime", diagnostics)
        statusLabel.text = "Backend status: " + startedCount + " started, " + runningCount + " running"
        if (openPanel) {
            backendStatusDialog.open()
        }
    }

    function restartPythonBackend() {
        if (!root.graphExecutor || root.anyWorkflowRunning()) {
            return
        }
        root.graphExecutor.restartPythonBackend()
        statusLabel.text = "Python backend restarted"
    }

    function timeLabel(date) {
        return Qt.formatDateTime(date || new Date(), "hh:mm:ss")
    }

    function workflowSummaryTitle() {
        const tab = root.activeWorkflowTab()
        if (tab) {
            return root.workflowTabTitle(tab)
        }
        const name = root.workflowDisplayName(root.workflowManager ? root.workflowManager.currentFileUrl : "")
        return name === "Untitled" ? "Untitled workflow" : name
    }

    function buildExecutionItem(source) {
        if (!root.workflowManager) {
            return null
        }

        const id = root.nextExecutionRequestId++
        return {
            id: id,
            source: source || "Run",
            title: root.workflowSummaryTitle(),
            tabId: root.documentManager ? root.documentManager.currentTabId : 0,
            snapshot: root.workflowManager.currentWorkflowJson(),
            nodeCount: root.workflowManager.nodeCount(),
            connectionCount: root.workflowManager.connectionCount(),
            createdAt: root.timeLabel(new Date())
        }
    }

    function prepareExecution(item) {
        root.activeExecutionItem = item
        root.activeExecutionStartedAt = new Date()
        root.activeExecutionRecorded = false
    }

    function recordExecutionResult(status, message, nodesRun) {
        if (!root.activeExecutionItem || root.activeExecutionRecorded) {
            return
        }

        const shouldContinueQueue = root.activeExecutionItem.source === "Queue"
        const completedAt = new Date()
        const startedAt = root.activeExecutionStartedAt || completedAt
        const durationMs = Math.max(0, completedAt - startedAt)
        const failureTarget = status === "failed" ? root.currentFailureTarget() : null
        const diagnosticSnapshot = root.runtimeDiagnostics.slice(0, 12)
        const record = {
            id: root.activeExecutionItem.id,
            title: root.activeExecutionItem.title,
            source: root.activeExecutionItem.source,
            tabId: root.activeExecutionItem.tabId || 0,
            snapshot: root.activeExecutionItem.snapshot,
            nodeCount: root.activeExecutionItem.nodeCount,
            connectionCount: root.activeExecutionItem.connectionCount,
            createdAt: root.activeExecutionItem.createdAt,
            completedAt: root.timeLabel(completedAt),
            durationText: (durationMs / 1000).toFixed(1) + "s",
            status: status,
            message: message || "",
            nodesRun: nodesRun || 0,
            diagnosticCount: root.runtimeDiagnostics.length,
            diagnostics: diagnosticSnapshot,
            failedNodeId: failureTarget && failureTarget.nodeId ? failureTarget.nodeId : "",
            failedNodeTitle: failureTarget && failureTarget.title ? failureTarget.title : "",
            failedNodeMessage: failureTarget && failureTarget.message ? failureTarget.message : ""
        }

        const nextHistory = root.executionHistory.slice()
        nextHistory.unshift(record)
        if (nextHistory.length > 50) {
            nextHistory.length = 50
        }
        root.executionHistory = nextHistory
        root.activeExecutionRecorded = true
        root.activeExecutionItem = null
        root.activeExecutionStartedAt = null

        if (shouldContinueQueue && root.executionQueue.length > 0) {
            Qt.callLater(root.processNextQueueItem)
        }
    }

    function statusColor(status) {
        switch (status) {
        case "succeeded": return "#5fbf7a"
        case "failed": return "#ff8f8f"
        case "canceled": return "#fbbf24"
        default: return "#cccccc"
        }
    }

    function nodeTitleById(nodeId) {
        if (!root.nodeModel || !nodeId) {
            return ""
        }
        const node = root.nodeModel.getNode(nodeId)
        return node && node.title ? node.title : ""
    }

    function focusNode(nodeId) {
        if (!root.nodeModel || !nodeId) {
            return false
        }

        const node = root.nodeModel.getNode(nodeId)
        if (!node || !node.nodeId) {
            statusLabel.text = "Node is not in the active workflow: " + nodeId
            return false
        }

        canvas.selectedNodeId = nodeId
        canvas.selectedNodeX = Number(node.x || 0)
        canvas.selectedNodeY = Number(node.y || 0)
        const visibleWidth = Math.max(1, canvas.width / canvas.scaleFactor)
        const visibleHeight = Math.max(1, canvas.height / canvas.scaleFactor)
        canvas.contentX = canvas.selectedNodeX - visibleWidth * 0.45
        canvas.contentY = canvas.selectedNodeY - visibleHeight * 0.35
        canvas.updateStatus()
        root.refreshSelectedNodeData()
        statusLabel.text = "Selected node: " + (node.title || nodeId)
        return true
    }

    function firstDiagnosticNode() {
        const diagnostics = root.runtimeDiagnostics || []
        for (let i = 0; i < diagnostics.length; ++i) {
            const item = diagnostics[i]
            if (item && item.nodeId && item.severity === "error") {
                return item
            }
        }
        for (let j = 0; j < diagnostics.length; ++j) {
            const item = diagnostics[j]
            if (item && item.nodeId) {
                return item
            }
        }
        return null
    }

    function currentFailureTarget() {
        if (root.lastFailedNodeId !== "") {
            return {
                nodeId: root.lastFailedNodeId,
                title: root.nodeTitleById(root.lastFailedNodeId),
                message: root.lastFailedNodeMessage
            }
        }

        const diagnostic = root.firstDiagnosticNode()
        if (diagnostic) {
            return {
                nodeId: diagnostic.nodeId,
                title: root.nodeTitleById(diagnostic.nodeId) || diagnostic.nodeType || diagnostic.nodeId,
                message: diagnostic.message || ""
            }
        }
        return null
    }

    function focusFirstFailedNode(openPanel) {
        const target = root.currentFailureTarget()
        if (target && target.nodeId) {
            root.focusNode(target.nodeId)
            if (openPanel) {
                root.openDiagnostics("Execution Diagnostics")
            }
            return true
        }
        if (openPanel) {
            root.openDiagnostics("Execution Diagnostics")
        }
        return false
    }

    function showHistoryDiagnostics(item) {
        root.historyDiagnosticPreview = item && item.diagnostics ? item.diagnostics : []
        root.historyDiagnosticTitle = item && item.title ? "Run Diagnostics - " + item.title : "Run Diagnostics"
        historyDiagnosticsDialog.open()
    }

    function latestExecutionRecord() {
        return root.executionHistory.length > 0 ? root.executionHistory[0] : null
    }

    function runCurrentWorkflow() {
        if (!root.graphExecutor || root.anyWorkflowRunning()) {
            return
        }

        const item = root.buildExecutionItem("Run")
        if (!item) {
            return
        }

        root.prepareExecution(item)
        root.syncRuntimeDocumentId()
        root.graphExecutor.executeGraph()
    }

    function enqueueCurrentWorkflow(autoStart) {
        if (!root.workflowManager) {
            return
        }

        root.ensureWorkflowTabs()
        root.captureActiveWorkflowTab()
        if (root.workflowManager.nodeCount() === 0) {
            statusLabel.text = "Empty workflow cannot be queued"
            return
        }
        const item = root.buildExecutionItem("Queue")
        if (!item) {
            return
        }

        const nextQueue = root.executionQueue.slice()
        nextQueue.push(item)
        root.executionQueue = nextQueue
        root.activeWorkspaceSection = "Queue"
        statusLabel.text = "Queued: " + item.title

        if (autoStart) {
            Qt.callLater(root.processNextQueueItem)
        }
    }

    function removeQueueItem(itemId) {
        const nextQueue = []
        for (let i = 0; i < root.executionQueue.length; ++i) {
            if (root.executionQueue[i].id !== itemId) {
                nextQueue.push(root.executionQueue[i])
            }
        }
        root.executionQueue = nextQueue
    }

    function clearExecutionQueue() {
        root.executionQueue = []
        statusLabel.text = "Queue cleared"
    }

    function setPendingSnapshotRun(item, source) {
        root.pendingSnapshotRunItem = item
        root.pendingSnapshotRunSource = source || "Run"
    }

    function clearPendingSnapshotRun() {
        root.pendingSnapshotRunItem = null
        root.pendingSnapshotRunSource = ""
        root.runPendingSnapshotAfterSave = false
    }

    function requeuePendingSnapshotRun() {
        if (root.pendingSnapshotRunItem && root.pendingSnapshotRunSource === "Queue") {
            const nextQueue = root.executionQueue.slice()
            nextQueue.unshift(root.pendingSnapshotRunItem)
            root.executionQueue = nextQueue
        }
        root.clearPendingSnapshotRun()
    }

    function requestSnapshotRunConflict(item, source) {
        root.setPendingSnapshotRun(item, source)
        statusLabel.text = "Current workflow has unsaved changes"
        snapshotConflictDialog.open()
    }

    function saveAndRunPendingSnapshot() {
        if (!root.pendingSnapshotRunItem || !root.workflowManager) {
            root.clearPendingSnapshotRun()
            return
        }

        if (!root.workflowManager.hasCurrentFile()) {
            root.runPendingSnapshotAfterSave = true
            snapshotConflictDialog.close()
            saveDialog.open()
            return
        }

        if (root.saveCurrentWorkflow()) {
            root.runPendingSnapshotAfterSave = false
            root.continuePendingSnapshotRun()
        }
    }

    function discardAndRunPendingSnapshot() {
        snapshotConflictDialog.close()
        root.continuePendingSnapshotRun()
    }

    function cancelPendingSnapshotRun() {
        snapshotConflictDialog.close()
        root.requeuePendingSnapshotRun()
        statusLabel.text = "Queued run canceled"
    }

    function continuePendingSnapshotRun() {
        const item = root.pendingSnapshotRunItem
        const source = root.pendingSnapshotRunSource
        root.clearPendingSnapshotRun()
        root.loadAndRunSnapshotItem(item, source)
    }

    function loadAndRunSnapshotItem(item, source) {
        if (!item || root.anyWorkflowRunning() || !root.workflowManager || !root.graphExecutor) {
            return
        }

        const currentSnapshot = root.workflowManager.currentWorkflowJson()
        let maxNodeId = canvas.nodeIdCounter - 1
        if (currentSnapshot !== item.snapshot) {
            maxNodeId = root.workflowManager.loadWorkflowJson(item.snapshot)
            if (maxNodeId < 0) {
                statusLabel.text = "Queued workflow failed to load"
                return
            }
            if (root.documentManager) {
                root.documentManager.clearCurrentUndoStack()
            }
            root.transientWorkflowSnapshot = item.snapshot
            root.resetCanvasForWorkflow(maxNodeId + 1)
        }

        const runItem = {
            id: root.nextExecutionRequestId++,
            source: source || item.source || "Run",
            title: item.title,
            tabId: item.tabId || 0,
            snapshot: item.snapshot,
            nodeCount: item.nodeCount,
            connectionCount: item.connectionCount,
            createdAt: root.timeLabel(new Date())
        }
        root.prepareExecution(runItem)
        root.syncRuntimeDocumentId()
        root.graphExecutor.executeGraph()
    }

    function runSnapshotItem(item, source) {
        if (!item || root.anyWorkflowRunning() || !root.workflowManager || !root.graphExecutor) {
            return
        }

        const currentTabId = root.documentManager ? root.documentManager.currentTabId : 0
        if (item.tabId && item.tabId !== currentTabId && root.workflowTabById(item.tabId)) {
            root.switchWorkflowTab(item.tabId)
            if (!root.documentManager || item.tabId !== root.documentManager.currentTabId) {
                return
            }
        }

        const currentSnapshot = root.workflowManager.currentWorkflowJson()
        const hasUnsavedUserContent = root.workflowDirty()
                && currentSnapshot !== item.snapshot
                && currentSnapshot !== root.transientWorkflowSnapshot
                && !root.workflowIsEmptyScratch()
        if (hasUnsavedUserContent) {
            root.requestSnapshotRunConflict(item, source)
            return
        }

        root.loadAndRunSnapshotItem(item, source)
    }

    function processNextQueueItem() {
        if (root.anyWorkflowRunning() || root.executionQueue.length === 0) {
            return
        }

        const nextQueue = root.executionQueue.slice()
        const item = nextQueue.shift()
        root.executionQueue = nextQueue
        root.activeWorkspaceSection = "Queue"
        root.runSnapshotItem(item, "Queue")
    }

    function rerunHistoryItem(item) {
        root.runSnapshotItem(item, "History")
    }

    width: 1280
    height: 960
    visible: true
    title: qsTr("Workflow Editor") + " - " + root.workflowDisplayTitle()

    onClosing: function(closeEvent) {
        if (root.allowCloseWithoutPrompt) {
            root.prepareApplicationShutdown()
            return
        }

        if (root.anyWorkflowRunning()) {
            closeEvent.accepted = false
            statusLabel.text = "Cancel execution before closing"
            return
        }

        root.ensureWorkflowTabs()
        root.captureActiveWorkflowTab()
        if (root.hasDirtyWorkflowTabs()) {
            closeEvent.accepted = false
            closeUnsavedDialog.open()
            return
        }

        root.prepareApplicationShutdown()
    }

    Shortcut {
        sequence: "Ctrl+Z"
        enabled: root.documentManager && root.documentManager.canUndo && !root.anyWorkflowRunning()
        onActivated: root.undoWorkflowEdit()
    }

    Shortcut {
        sequence: "Ctrl+Y"
        enabled: root.documentManager && root.documentManager.canRedo && !root.anyWorkflowRunning()
        onActivated: root.redoWorkflowEdit()
    }

    Shortcut {
        sequence: "Ctrl+Shift+Z"
        enabled: root.documentManager && root.documentManager.canRedo && !root.anyWorkflowRunning()
        onActivated: root.redoWorkflowEdit()
    }

    Shortcut {
        sequence: "Ctrl+Space"
        enabled: !root.anyWorkflowRunning()
        onActivated: canvas.openNodeSearchAt(canvas.width * 0.5, canvas.height * 0.45)
    }

    header: ToolBar {
        RowLayout {
            anchors.fill: parent

            Label {
                text: "Workflow Editor"
                font.bold: true
                Layout.leftMargin: 12
                Layout.rightMargin: 8
            }

            Label {
                text: root.workflowDisplayTitle()
                color: root.workflowDirty() ? "#ffffff" : "#aaaaaa"
                font.pixelSize: 11
                Layout.rightMargin: 12
            }

            Flickable {
                id: workflowTabStrip

                Layout.preferredWidth: Math.min(420, root.width * 0.34)
                Layout.preferredHeight: 32
                clip: true
                contentWidth: workflowTabRow.implicitWidth
                contentHeight: height
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: workflowTabRow

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Repeater {
                        model: root.documentManager

                        delegate: Rectangle {
                            id: workflowTabItem

                            required property int tabId
                            required property string title
                            required property bool dirty

                            property bool tabActive: root.documentManager
                                                     && workflowTabItem.tabId === root.documentManager.currentTabId
                            property bool tabDirty: workflowTabItem.dirty

                            width: Math.max(112, Math.min(190, tabTitle.implicitWidth + 48))
                            height: 26
                            radius: 4
                            color: workflowTabItem.tabActive ? "#3a3a3a" : (tabMouse.containsMouse ? "#303030" : "#252526")
                            border.color: workflowTabItem.tabActive ? "#5a5a5a" : "#3a3a3a"

                            Text {
                                id: tabTitle

                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: tabClose.left
                                anchors.leftMargin: 8
                                anchors.rightMargin: 4
                                text: workflowTabItem.title
                                      + (workflowTabItem.tabDirty ? " *" : "")
                                color: workflowTabItem.tabActive ? "#ffffff" : "#bbbbbb"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                id: tabMouse

                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.right: tabClose.left
                                hoverEnabled: true
                                enabled: !root.anyWorkflowRunning()
                                onClicked: root.switchWorkflowTab(workflowTabItem.tabId)
                            }

                            ToolButton {
                                id: tabClose

                                anchors.right: parent.right
                                anchors.rightMargin: 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22
                                height: 22
                                text: "\u00d7"
                                enabled: !root.anyWorkflowRunning()
                                onClicked: root.requestCloseWorkflowTab(workflowTabItem.tabId)

                                contentItem: Text {
                                    text: tabClose.text
                                    color: tabClose.hovered ? "#ffffff" : "#aaaaaa"
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    font.pixelSize: 14
                                }

                                background: Rectangle {
                                    radius: 3
                                    color: tabClose.hovered ? "#4a3030" : "transparent"
                                }
                            }
                        }
                    }
                }
            }

            Button {
                text: "New"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.newWorkflow()
            }

            Button {
                text: root.workflowDirty() ? "Save *" : "Save"
                enabled: !root.anyWorkflowRunning()
                font.bold: root.workflowDirty()
                onClicked: root.saveCurrentWorkflow()
            }

            Button {
                text: "Save As"
                enabled: !root.anyWorkflowRunning()
                onClicked: saveDialog.open()
            }

            Button {
                text: "Load"
                enabled: !root.anyWorkflowRunning()
                onClicked: loadDialog.open()
            }

            Button {
                text: "Undo"
                enabled: root.documentManager && root.documentManager.canUndo && !root.anyWorkflowRunning()
                onClicked: root.undoWorkflowEdit()
            }

            Button {
                text: "Redo"
                enabled: root.documentManager && root.documentManager.canRedo && !root.anyWorkflowRunning()
                onClicked: root.redoWorkflowEdit()
            }

            Button {
                text: root.executionRunning ? "Cancel" : "Run"
                palette.button: root.executionRunning ? "#8b3a3a" : "#4a9eff"
                palette.buttonText: "#ffffff"
                font.bold: true
                onClicked: {
                    if (root.executionRunning) {
                        root.graphExecutor.cancelExecution()
                    } else {
                        root.runCurrentWorkflow()
                    }
                }
            }

            Button {
                text: "Enqueue"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.enqueueCurrentWorkflow(false)
            }

            Button {
                text: "Clear Cache"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.clearExecutionCache()
            }

            Button {
                text: "Free GPU"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.freeGpuMemory()
            }

            ComboBox {
                id: backendPolicyCombo

                Layout.preferredWidth: 142
                enabled: !root.anyWorkflowRunning()
                model: ["Keep Models", "Release After Run"]
                currentIndex: root.documentManager
                              && root.documentManager.backendReleasePolicy === "release_after_run" ? 1 : 0
                onActivated: function(index) {
                    if (root.documentManager) {
                        root.documentManager.backendReleasePolicy = index === 1 ? "release_after_run" : "keep_loaded"
                    }
                }
            }

            Button {
                text: "Runtime"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.refreshBackendStatusDiagnostics(true)
            }

            Button {
                text: "Restart Backend"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.restartPythonBackend()
            }

            Button {
                text: "Rescan Models"
                enabled: !root.anyWorkflowRunning()
                onClicked: root.rescanModels()
            }

            Button {
                text: root.diagnosticCount > 0 ? "Diagnostics (" + root.diagnosticCount + ")" : "Diagnostics"
                enabled: root.diagnosticCount > 0
                palette.button: root.diagnosticsHaveErrors ? "#7a3030" : "#3e3e3e"
                palette.buttonText: "#ffffff"
                onClicked: root.openDiagnostics("Diagnostics")
            }

            Item {
                Layout.fillWidth: true
            }

            Label {
                text: Math.round(canvas.scaleFactor * 100) + "%"
                Layout.rightMargin: 12
            }
        }
    }

    SplitView {
        anchors.fill: parent

        Rectangle {
            SplitView.preferredWidth: 240
            SplitView.minimumWidth: 180
            color: "#252526"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Label {
                    text: "Workspace"
                    color: "#cccccc"
                    font.bold: true
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 132
                    model: ["Assets", "Workflows", "Queue", "History", "Results"]
                    clip: true

                    delegate: Rectangle {
                        id: workspaceRow

                        required property string modelData

                        width: ListView.view ? ListView.view.width : 0
                        height: 32
                        radius: 4
                        color: root.activeWorkspaceSection === workspaceRow.modelData
                               ? "#3a3a3a"
                               : (workspaceMouse.containsMouse ? "#333333" : "transparent")

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            text: workspaceRow.modelData
                            color: root.activeWorkspaceSection === workspaceRow.modelData ? "#ffffff" : "#aaaaaa"
                        }

                        MouseArea {
                            id: workspaceMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.activeWorkspaceSection = workspaceRow.modelData
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: "#3e3e3e"
                }

                Loader {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    sourceComponent: {
                        switch (root.activeWorkspaceSection) {
                        case "Queue": return queuePanelComponent
                        case "History": return historyPanelComponent
                        case "Results": return resultsPanelComponent
                        case "Workflows": return workflowsPanelComponent
                        default: return assetsPanelComponent
                        }
                    }
                }
            }

            Component {
                id: assetsPanelComponent

                ColumnLayout {
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true

                        Label {
                            text: "Model Assets"
                            color: "#cccccc"
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Button {
                            text: "Rescan"
                            enabled: !root.executionRunning
                            implicitHeight: 24
                            onClicked: root.rescanModels()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 58
                        radius: 4
                        color: "#2d2d2d"
                        border.color: "#3e3e3e"

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Label {
                                    text: (root.modelCatalog ? root.modelCatalog.summary.resourceCount || 0 : 0) + " resources"
                                    color: "#ffffff"
                                    font.bold: true
                                    font.pixelSize: 13
                                }

                                Label {
                                    text: (root.modelCatalog ? root.modelCatalog.summary.externalCount || 0 : 0) + " external, "
                                          + (root.modelCatalog ? root.modelCatalog.summary.directoryCount || 0 : 0) + " directories"
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                }
                            }

                            Label {
                                text: (root.modelCatalog ? root.modelCatalog.summary.errorCount || 0 : 0) + "E / "
                                      + (root.modelCatalog ? root.modelCatalog.summary.warningCount || 0 : 0) + "W"
                                color: root.modelCatalog && root.modelCatalog.summary.errorCount > 0 ? "#ff8f8f" : "#fbbf24"
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ComboBox {
                            id: modelRootCategoryCombo
                            Layout.fillWidth: true
                            model: root.modelRootCategoryOptions()
                            textRole: "label"
                            valueRole: "id"
                            implicitHeight: 26
                            onActivated: root.pendingModelRootCategory = currentValue || ""
                        }

                        Button {
                            text: "Add Root"
                            enabled: !root.executionRunning
                            implicitHeight: 26
                            onClicked: {
                                root.pendingModelRootCategory = modelRootCategoryCombo.currentValue || ""
                                modelRootDialog.open()
                            }
                        }
                    }

                    ListView {
                        id: modelRootList

                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(108, contentHeight)
                        clip: true
                        model: root.modelCatalog ? root.modelCatalog.roots : []

                        delegate: Rectangle {
                            id: modelRootRow

                            required property var modelData

                            width: modelRootList.width
                            height: 34
                            radius: 4
                            color: modelRootRow.modelData.exists ? "#252a30" : "#332020"
                            border.color: modelRootRow.modelData.exists ? "#3e3e3e" : "#7a3030"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 4
                                spacing: 6

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Label {
                                        Layout.fillWidth: true
                                        text: (modelRootRow.modelData.categoryId !== "" ? modelRootRow.modelData.categoryId : modelRootRow.modelData.label)
                                        color: "#ffffff"
                                        font.pixelSize: 10
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: modelRootRow.modelData.path
                                        color: modelRootRow.modelData.exists ? "#9fb5d8" : "#ffb4b4"
                                        font.pixelSize: 9
                                        elide: Text.ElideMiddle
                                    }
                                }

                                Button {
                                    text: "Remove"
                                    visible: modelRootRow.modelData.label !== "Project models"
                                    enabled: !root.executionRunning
                                    implicitHeight: 22
                                    onClicked: root.removeModelRoot(modelRootRow.modelData)
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }

                    TextField {
                        id: assetSearchField

                        Layout.fillWidth: true
                        placeholderText: "Search assets"
                        text: root.assetSearchText
                        color: "#ffffff"
                        font.pixelSize: 12
                        selectByMouse: true
                        onTextChanged: root.assetSearchText = text

                        background: Rectangle {
                            color: "#1e1e1e"
                            radius: 4
                            border.color: assetSearchField.activeFocus ? "#4a9eff" : "#404040"
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Label {
                            text: root.assetCategoryFilter === "" ? "All categories" : root.modelCategoryLabel(root.assetCategoryFilter)
                            color: "#aaaaaa"
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Button {
                            text: "All"
                            implicitHeight: 24
                            enabled: root.assetCategoryFilter !== ""
                            onClicked: root.assetCategoryFilter = ""
                        }
                    }

                    ListView {
                        id: modelAssetList

                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(180, contentHeight)
                        clip: true
                        model: root.modelCatalog ? root.modelCatalog.categories : []

                        delegate: Rectangle {
                            id: modelCategoryRow

                            required property var modelData

                            width: modelAssetList.width
                            height: categoryLayout.implicitHeight + 14
                            radius: 4
                            color: root.assetCategoryFilter === modelCategoryRow.modelData.id ? "#343a46" : "#2d2d2d"
                            border.color: root.assetCategoryFilter === modelCategoryRow.modelData.id ? "#4a9eff" : "#3e3e3e"

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.assetCategoryFilter = modelCategoryRow.modelData.id
                            }

                            ColumnLayout {
                                id: categoryLayout

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true

                                    Label {
                                        text: modelCategoryRow.modelData.label
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                        font.bold: true
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    Label {
                                        text: modelCategoryRow.modelData.count
                                        color: modelCategoryRow.modelData.count > 0 ? "#5fbf7a" : "#777777"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: {
                                        const resources = modelCategoryRow.modelData.resources || []
                                        if (resources.length === 0) {
                                            return "No local models found"
                                        }
                                        const names = []
                                        const limit = Math.min(resources.length, 2)
                                        for (let i = 0; i < limit; ++i) {
                                            names.push(resources[i].name)
                                        }
                                        return names.join(", ") + (resources.length > limit ? " +" + (resources.length - limit) : "")
                                    }
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }

                    RowLayout {
                        Layout.fillWidth: true

                        Label {
                            text: root.filteredModelResources().length + " matching assets"
                            color: "#cccccc"
                            font.pixelSize: 11
                            font.bold: true
                            Layout.fillWidth: true
                        }
                    }

                    ListView {
                        id: modelResourceList

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: root.filteredModelResources()

                        delegate: Rectangle {
                            id: modelResourceRow

                            required property var modelData

                            width: modelResourceList.width
                            height: resourceLayout.implicitHeight + 14
                            radius: 4
                            color: "#252a30"
                            border.color: modelResourceRow.modelData.external ? "#4f5d75" : "#3e3e3e"

                            ColumnLayout {
                                id: resourceLayout

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true

                                    Label {
                                        text: modelResourceRow.modelData.name
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Label {
                                        text: modelResourceRow.modelData.family
                                        color: modelResourceRow.modelData.family === "vision" ? "#7dd3fc" : "#a7f3d0"
                                        font.pixelSize: 10
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: modelResourceRow.modelData.categoryLabel + " | "
                                          + modelResourceRow.modelData.format + " | "
                                          + modelResourceRow.modelData.sizeText
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: modelResourceRow.modelData.path
                                    color: modelResourceRow.modelData.external ? "#9fb5d8" : "#777777"
                                    font.pixelSize: 10
                                    elide: Text.ElideMiddle
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }
                }
            }

            Component {
                id: workflowsPanelComponent

                ColumnLayout {
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true

                        Label {
                            text: "Workflow Templates"
                            color: "#cccccc"
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Button {
                            text: "Reload"
                            enabled: !root.executionRunning
                            implicitHeight: 24
                            onClicked: root.reloadWorkflowTemplates()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        radius: 4
                        color: "#2d2d2d"
                        border.color: "#3e3e3e"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 2

                            Label {
                                text: (root.workflowTemplates ? root.workflowTemplates.summary.templateCount || 0 : 0) + " templates"
                                color: "#ffffff"
                                font.bold: true
                                font.pixelSize: 13
                            }

                            Label {
                                text: (root.workflowTemplates ? root.workflowTemplates.summary.heavyCount || 0 : 0) + " heavy workflows are marked for deliberate testing"
                                color: "#aaaaaa"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    TextField {
                        id: workflowTemplateSearchField

                        Layout.fillWidth: true
                        placeholderText: "Search templates"
                        text: root.workflowTemplateSearchText
                        color: "#ffffff"
                        font.pixelSize: 12
                        selectByMouse: true
                        onTextChanged: root.workflowTemplateSearchText = text

                        background: Rectangle {
                            color: "#1e1e1e"
                            radius: 4
                            border.color: workflowTemplateSearchField.activeFocus ? "#4a9eff" : "#404040"
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Label {
                            text: root.workflowTemplateCategoryLabel(root.workflowTemplateCategoryFilter)
                            color: "#aaaaaa"
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Button {
                            text: "All"
                            implicitHeight: 24
                            enabled: root.workflowTemplateCategoryFilter !== ""
                            onClicked: root.workflowTemplateCategoryFilter = ""
                        }
                    }

                    ListView {
                        id: workflowTemplateCategoryList

                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(132, contentHeight)
                        clip: true
                        model: root.workflowTemplates ? root.workflowTemplates.categories : []

                        delegate: Rectangle {
                            id: templateCategoryRow

                            required property var modelData

                            width: workflowTemplateCategoryList.width
                            height: 30
                            radius: 4
                            color: root.workflowTemplateCategoryFilter === templateCategoryRow.modelData.id ? "#343a46" : "#2d2d2d"
                            border.color: root.workflowTemplateCategoryFilter === templateCategoryRow.modelData.id ? "#4a9eff" : "#3e3e3e"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8

                                Label {
                                    text: templateCategoryRow.modelData.label
                                    color: "#ffffff"
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                Label {
                                    text: templateCategoryRow.modelData.count
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.workflowTemplateCategoryFilter = templateCategoryRow.modelData.id
                            }
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        text: root.filteredWorkflowTemplates().length + " matching templates"
                        color: "#cccccc"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    ListView {
                        id: workflowTemplateList

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: root.filteredWorkflowTemplates()

                        delegate: Rectangle {
                            id: workflowTemplateRow

                            required property var modelData
                            property var readiness: root.templateReadiness(workflowTemplateRow.modelData)

                            width: workflowTemplateList.width
                            height: templateLayout.implicitHeight + 16
                            radius: 4
                            color: workflowTemplateRow.readiness.status === "missing" ? "#332020"
                                   : (workflowTemplateRow.readiness.status === "warning" ? "#302a22" : "#2d2d2d")
                            border.color: workflowTemplateRow.readiness.status === "missing" ? "#7a3030"
                                          : (workflowTemplateRow.readiness.status === "warning" ? "#6f6226" : "#3e3e3e")

                            ColumnLayout {
                                id: templateLayout

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Label {
                                        text: workflowTemplateRow.modelData.title
                                        color: "#ffffff"
                                        font.bold: true
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Label {
                                        text: workflowTemplateRow.readiness.status === "missing" ? "needs models"
                                              : (workflowTemplateRow.modelData.heavy ? "heavy" : workflowTemplateRow.modelData.family)
                                        color: root.templateReadinessColor(workflowTemplateRow.readiness.status)
                                        font.pixelSize: 10
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: workflowTemplateRow.modelData.description
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                    wrapMode: Text.Wrap
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Label {
                                        text: workflowTemplateRow.readiness.text + " | "
                                              + workflowTemplateRow.modelData.nodeCount + " nodes, "
                                              + workflowTemplateRow.modelData.connectionCount + " links"
                                        color: "#777777"
                                        font.pixelSize: 10
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    Button {
                                        text: "Load"
                                        enabled: !root.executionRunning
                                        implicitHeight: 24
                                        onClicked: root.loadWorkflowTemplate(workflowTemplateRow.modelData)
                                    }
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }
                }
            }

            Component {
                id: queuePanelComponent

                ColumnLayout {
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Button {
                            text: "Add"
                            enabled: !root.executionRunning
                            Layout.fillWidth: true
                            onClicked: root.enqueueCurrentWorkflow(false)
                        }

                        Button {
                            text: "Start"
                            enabled: !root.executionRunning && root.executionQueue.length > 0
                            Layout.fillWidth: true
                            onClicked: root.processNextQueueItem()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Label {
                            text: root.executionQueue.length + " pending"
                            color: "#aaaaaa"
                            font.pixelSize: 11
                            Layout.fillWidth: true
                        }

                        Button {
                            text: "Clear"
                            enabled: root.executionQueue.length > 0
                            onClicked: root.clearExecutionQueue()
                        }
                    }

                    ListView {
                        id: queueList

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: root.executionQueue
                        clip: true

                        delegate: Rectangle {
                            id: queueRow

                            required property var modelData

                            width: queueList.width
                            height: 72
                            radius: 4
                            color: "#2d2d2d"
                            border.color: "#3e3e3e"

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true

                                    Label {
                                        text: queueRow.modelData.title
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Button {
                                        text: "x"
                                        enabled: !root.executionRunning
                                        implicitWidth: 24
                                        implicitHeight: 22
                                        onClicked: root.removeQueueItem(queueRow.modelData.id)
                                    }
                                }

                                Label {
                                    text: queueRow.modelData.nodeCount + " nodes, "
                                          + queueRow.modelData.connectionCount + " links"
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                }

                                Label {
                                    text: "Queued " + queueRow.modelData.createdAt
                                    color: "#777777"
                                    font.pixelSize: 10
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }
                }
            }

            Component {
                id: historyPanelComponent

                ColumnLayout {
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true

                        Label {
                            text: root.executionHistory.length + " runs"
                            color: "#aaaaaa"
                            font.pixelSize: 11
                            Layout.fillWidth: true
                        }

                        Button {
                            text: "Clear"
                            enabled: root.executionHistory.length > 0
                            onClicked: root.executionHistory = []
                        }
                    }

                    ListView {
                        id: historyList

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: root.executionHistory
                        clip: true

                        delegate: Rectangle {
                            id: historyRow

                            required property var modelData

                            width: historyList.width
                            height: historyLayout.implicitHeight + 16
                            radius: 4
                            color: historyRow.modelData.status === "failed" ? "#332020" : "#2d2d2d"
                            border.color: historyRow.modelData.status === "failed" ? "#7a3030" : "#3e3e3e"

                            ColumnLayout {
                                id: historyLayout

                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true

                                    Label {
                                        text: historyRow.modelData.status
                                        color: root.statusColor(historyRow.modelData.status)
                                        font.pixelSize: 11
                                        font.bold: true
                                    }

                                    Label {
                                        text: historyRow.modelData.completedAt
                                        color: "#777777"
                                        font.pixelSize: 10
                                        Layout.fillWidth: true
                                    }

                                    Button {
                                        text: "Run"
                                        enabled: !root.executionRunning
                                        implicitHeight: 22
                                        onClicked: root.rerunHistoryItem(historyRow.modelData)
                                    }
                                }

                                Label {
                                    text: historyRow.modelData.title
                                    color: "#ffffff"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Label {
                                    text: historyRow.modelData.nodesRun + " run nodes, "
                                          + historyRow.modelData.durationText
                                          + ", " + historyRow.modelData.diagnosticCount + " diagnostics"
                                    color: "#aaaaaa"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: historyRow.modelData.failedNodeId !== ""
                                    spacing: 6

                                    Label {
                                        text: "Failed: "
                                              + (historyRow.modelData.failedNodeTitle !== ""
                                                 ? historyRow.modelData.failedNodeTitle
                                                 : historyRow.modelData.failedNodeId)
                                        color: "#ffb4b4"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Button {
                                        text: "Focus"
                                        enabled: !root.executionRunning
                                        implicitHeight: 22
                                        onClicked: root.focusNode(historyRow.modelData.failedNodeId)
                                    }
                                }

                                Label {
                                    text: historyRow.modelData.message
                                    visible: historyRow.modelData.message !== ""
                                    color: "#888888"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Button {
                                    text: "Diagnostics"
                                    visible: historyRow.modelData.diagnosticCount > 0
                                    enabled: historyRow.modelData.diagnostics && historyRow.modelData.diagnostics.length > 0
                                    implicitHeight: 22
                                    Layout.fillWidth: true
                                    onClicked: root.showHistoryDiagnostics(historyRow.modelData)
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }
                }
            }

            Component {
                id: resultsPanelComponent

                ColumnLayout {
                    spacing: 8

                    Label {
                        text: "Latest Result"
                        color: "#cccccc"
                        font.bold: true
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: resultLayout.implicitHeight + 18
                        radius: 4
                        color: root.latestExecutionRecord() && root.latestExecutionRecord().status === "failed" ? "#332020" : "#2d2d2d"
                        border.color: root.latestExecutionRecord() && root.latestExecutionRecord().status === "failed" ? "#7a3030" : "#3e3e3e"

                        ColumnLayout {
                            id: resultLayout

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 5

                            Label {
                                Layout.fillWidth: true
                                text: root.latestExecutionRecord() ? root.latestExecutionRecord().title : "No runs yet"
                                color: "#ffffff"
                                font.bold: true
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }

                            Label {
                                Layout.fillWidth: true
                                text: root.latestExecutionRecord()
                                      ? root.latestExecutionRecord().status + " | " + root.latestExecutionRecord().durationText
                                        + " | " + root.latestExecutionRecord().diagnosticCount + " diagnostics"
                                      : "Run a workflow to see the latest result."
                                color: root.latestExecutionRecord() ? root.statusColor(root.latestExecutionRecord().status) : "#777777"
                                font.pixelSize: 11
                            }

                            Label {
                                Layout.fillWidth: true
                                visible: root.latestExecutionRecord() && root.latestExecutionRecord().failedNodeId !== ""
                                text: root.latestExecutionRecord()
                                      ? "Failed node: " + (root.latestExecutionRecord().failedNodeTitle !== ""
                                                          ? root.latestExecutionRecord().failedNodeTitle
                                                          : root.latestExecutionRecord().failedNodeId)
                                      : ""
                                color: "#ffb4b4"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                visible: root.latestExecutionRecord() !== null

                                Button {
                                    text: "Rerun"
                                    enabled: !root.executionRunning && root.latestExecutionRecord() !== null
                                    Layout.fillWidth: true
                                    onClicked: root.rerunHistoryItem(root.latestExecutionRecord())
                                }

                                Button {
                                    text: "Focus"
                                    enabled: !root.executionRunning
                                             && root.latestExecutionRecord() !== null
                                             && root.latestExecutionRecord().failedNodeId !== ""
                                    Layout.fillWidth: true
                                    onClicked: root.focusNode(root.latestExecutionRecord().failedNodeId)
                                }
                            }

                            Button {
                                Layout.fillWidth: true
                                text: "Open Diagnostics"
                                visible: root.latestExecutionRecord() && root.latestExecutionRecord().diagnosticCount > 0
                                enabled: root.latestExecutionRecord()
                                         && root.latestExecutionRecord().diagnostics
                                         && root.latestExecutionRecord().diagnostics.length > 0
                                onClicked: root.showHistoryDiagnostics(root.latestExecutionRecord())
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: canvas

            SplitView.fillWidth: true

            property real scaleFactor: 1.0
            property real contentX: 0
            property real contentY: 0
            property string selectedNodeId: ""
            property real selectedNodeX: 0
            property real selectedNodeY: 0
            property int nodeIdCounter: 4
            property var nodeUIItems: ({})
            property var hoveredPort: null
            property bool isConnecting: false
            property var connectStartPort: null
            property point connectStartPos: Qt.point(0, 0)
            property point connectCurrentPos: Qt.point(0, 0)
            property var nodeTypes: root.nodeRegistry ? root.nodeRegistry.getNodeTypes() : []
            property alias sceneItem: sceneContent

            onSelectedNodeIdChanged: root.refreshSelectedNodeData()

            function startConnection(portData, pos) {
                canvas.connectStartPort = portData
                canvas.connectStartPos = pos
                canvas.connectCurrentPos = pos
                canvas.isConnecting = true
            }

            function updateConnection(pos) {
                if (!canvas.isConnecting || !canvas.connectStartPort) {
                    return
                }

                canvas.connectCurrentPos = pos
                let closestPort = null
                let minDist = 25

                for (let nodeId in canvas.nodeUIItems) {
                    if (canvas.connectStartPort && nodeId === canvas.connectStartPort.nodeId) {
                        continue
                    }

                    const nodeItem = canvas.nodeUIItems[nodeId]
                    if (!nodeItem) {
                        continue
                    }

                    for (let i = 0; i < nodeItem.inputs.length; ++i) {
                        const targetType = nodeItem.inputs[i].type || "ANY"
                        if (!canvas.canConnectTypes(canvas.connectStartPort.portType, targetType)) {
                            continue
                        }

                        const posIn = nodeItem.getPortScenePos(true, i)
                        const distIn = Math.hypot(posIn.x - pos.x, posIn.y - pos.y)
                        if (distIn < minDist) {
                            closestPort = { nodeId: nodeId, isInput: true, portIndex: i }
                            minDist = distIn
                        }
                    }

                    for (let j = 0; j < nodeItem.outputs.length; ++j) {
                        const targetType = nodeItem.outputs[j].type || "ANY"
                        if (!canvas.canConnectTypes(canvas.connectStartPort.portType, targetType)) {
                            continue
                        }

                        const posOut = nodeItem.getPortScenePos(false, j)
                        const distOut = Math.hypot(posOut.x - pos.x, posOut.y - pos.y)
                        if (distOut < minDist) {
                            closestPort = { nodeId: nodeId, isInput: false, portIndex: j }
                            minDist = distOut
                        }
                    }
                }

                canvas.hoveredPort = closestPort
            }

            function finishConnection() {
                canvas.isConnecting = false

                if (canvas.hoveredPort
                        && canvas.connectStartPort
                        && canvas.hoveredPort.nodeId !== canvas.connectStartPort.nodeId
                        && canvas.hoveredPort.isInput !== canvas.connectStartPort.isInput) {
                    const fromPort = canvas.connectStartPort.isInput ? canvas.hoveredPort : canvas.connectStartPort
                    const toPort = canvas.connectStartPort.isInput ? canvas.connectStartPort : canvas.hoveredPort
                    root.addConnectionWithUndo(fromPort.nodeId, fromPort.portIndex, toPort.nodeId, toPort.portIndex)
                }

                canvas.connectStartPort = null
                canvas.hoveredPort = null
            }

            function beginEditSnapshot() {
                return root.currentWorkflowSnapshot()
            }

            function commitEditSnapshot(label, beforeSnapshot) {
                root.commitWorkflowEdit(label, beforeSnapshot)
            }

            function deleteNodeWithUndo(nodeId) {
                root.deleteNodeWithUndo(nodeId)
            }

            function disconnectPortWithUndo(nodeId, portIndex, isInput) {
                root.disconnectPortWithUndo(nodeId, portIndex, isInput)
            }

            function updateNodeParamWithUndo(nodeId, paramName, value) {
                root.updateNodeParamWithUndo(nodeId, paramName, value)
            }

            function canConnectTypes(sourceType, targetType) {
                if (root.dataTypeRegistry) {
                    return root.dataTypeRegistry.canConnect(sourceType, targetType)
                }
                return sourceType === targetType || sourceType === "ANY" || targetType === "ANY"
            }

            function getPortColor(portType) {
                if (root.dataTypeRegistry) {
                    return root.dataTypeRegistry.colorForType(portType)
                }
                switch (portType) {
                case "IMAGE": return "#ff6b6b"
                case "LATENT": return "#a78bfa"
                case "CONDITIONING": return "#fbbf24"
                case "MODEL": return "#34d399"
                case "VISION_MODEL": return "#2dd4bf"
                case "CLIP": return "#60a5fa"
                case "VAE": return "#f472b6"
                case "MASK": return "#9ca3af"
                case "DETECTION_LIST": return "#38bdf8"
                case "SEGMENTATION": return "#22c55e"
                case "MASK_LIST": return "#86efac"
                case "POSE_KEYPOINTS": return "#f97316"
                case "TEXT_RESULT": return "#c084fc"
                case "EMBEDDING": return "#14b8a6"
                case "NUMBER": return "#e5e7eb"
                case "STRING": return "#d1d5db"
                default: return "#ffffff"
                }
            }

            function viewToScene(vx, vy) {
                return Qt.point(vx / canvas.scaleFactor + canvas.contentX,
                                vy / canvas.scaleFactor + canvas.contentY)
            }

            function sceneToView(sx, sy) {
                return Qt.point((sx - canvas.contentX) * canvas.scaleFactor,
                                (sy - canvas.contentY) * canvas.scaleFactor)
            }

            function zoomAt(viewX, viewY, newScale) {
                const scenePosBefore = canvas.viewToScene(viewX, viewY)
                canvas.scaleFactor = Math.max(0.1, Math.min(5.0, newScale))
                canvas.contentX = scenePosBefore.x - viewX / canvas.scaleFactor
                canvas.contentY = scenePosBefore.y - viewY / canvas.scaleFactor
                canvas.updateStatus()
            }

            function updateStatus() {
                statusLabel.text = "Scale: " + Math.round(canvas.scaleFactor * 100) + "% | Offset: ("
                        + Math.round(canvas.contentX) + ", " + Math.round(canvas.contentY) + ")"
            }

            function createNode(typeDef, scenePos) {
                if (!typeDef || !typeDef.id) {
                    return
                }

                const newNodeId = "node_" + canvas.nodeIdCounter++
                const before = root.currentWorkflowSnapshot()
                root.nodeModel.addNodeFromDefinition(newNodeId, typeDef.id, scenePos.x, scenePos.y)
                root.commitWorkflowEdit("Add Node", before)
                canvas.selectedNodeId = newNodeId
                canvas.selectedNodeX = scenePos.x
                canvas.selectedNodeY = scenePos.y
            }

            function openNodeSearchAt(viewX, viewY) {
                const scenePos = canvas.viewToScene(viewX, viewY)
                nodeSearchPopup.popupAt(viewX, viewY, scenePos, canvas.nodeTypes)
            }

            Component.onCompleted: canvas.updateStatus()

            NodeMenu {
                id: nodeSearchPopup
                parent: canvas
                onNodeSelected: function(typeDef, scenePos) {
                    canvas.createNode(typeDef, scenePos)
                }
            }

            Menu {
                id: canvasContextMenu
                parent: canvas

                property point clickScenePos: Qt.point(0, 0)
                property int menuWidth: 180

                width: canvasContextMenu.menuWidth

                function groupsForCategory(categoryData) {
                    if (categoryData && categoryData.groups && categoryData.groups.length > 0) {
                        return categoryData.groups
                    }
                    return []
                }

                function flatTypesForCategory(categoryData) {
                    if (canvasContextMenu.groupsForCategory(categoryData).length > 0) {
                        return []
                    }
                    return categoryData && categoryData.types ? categoryData.types : []
                }

                background: Rectangle {
                    color: "#2d2d2d"
                    border.color: "#404040"
                    radius: 4
                }

                MenuItem {
                    text: "Search Nodes..."
                    width: canvasContextMenu.menuWidth
                    implicitHeight: 28
                    onTriggered: canvas.openNodeSearchAt(
                                     Math.max(0, Math.min(canvas.width - 20, (canvasContextMenu.clickScenePos.x - canvas.contentX) * canvas.scaleFactor)),
                                     Math.max(0, Math.min(canvas.height - 20, (canvasContextMenu.clickScenePos.y - canvas.contentY) * canvas.scaleFactor)))
                }

                Component {
                    id: nodeMenuItemComponent

                    MenuItem {
                        id: nodeMenuItem

                        required property var modelData

                        text: nodeMenuItem.modelData.title || nodeMenuItem.modelData.id || "Node"
                        width: canvasContextMenu.menuWidth
                        implicitWidth: canvasContextMenu.menuWidth
                        implicitHeight: 28

                        contentItem: Text {
                            text: nodeMenuItem.text
                            color: nodeMenuItem.hovered ? "#ffffff" : "#cccccc"
                            font.pixelSize: 12
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 10
                            rightPadding: 10
                            elide: Text.ElideRight
                        }

                        background: Rectangle {
                            color: nodeMenuItem.hovered ? "#3e3e3e" : "transparent"
                            radius: 2
                        }

                        onTriggered: {
                            canvas.createNode(nodeMenuItem.modelData, canvasContextMenu.clickScenePos)
                        }
                    }
                }

                Menu {
                    id: addNodeMenu
                    title: "Add Node"
                    width: canvasContextMenu.menuWidth

                    background: Rectangle {
                        color: "#2d2d2d"
                        border.color: "#404040"
                        radius: 4
                    }

                    Instantiator {
                        model: canvas.nodeTypes

                        delegate: Menu {
                            id: categoryMenu

                            required property var modelData

                            title: categoryMenu.modelData.category || "Other"
                            width: canvasContextMenu.menuWidth

                            background: Rectangle {
                                color: "#2d2d2d"
                                border.color: "#404040"
                                radius: 4
                            }

                            Instantiator {
                                model: canvasContextMenu.groupsForCategory(categoryMenu.modelData)

                                delegate: Menu {
                                    id: groupMenu

                                    required property var modelData

                                    title: groupMenu.modelData.group || "Other"
                                    width: canvasContextMenu.menuWidth

                                    background: Rectangle {
                                        color: "#2d2d2d"
                                        border.color: "#404040"
                                        radius: 4
                                    }

                                    Instantiator {
                                        model: groupMenu.modelData.types || []
                                        delegate: nodeMenuItemComponent

                                        onObjectAdded: function(index, object) {
                                            groupMenu.insertItem(index, object)
                                        }

                                        onObjectRemoved: function(index, object) {
                                            groupMenu.removeItem(object)
                                        }
                                    }
                                }

                                onObjectAdded: function(index, object) {
                                    categoryMenu.insertMenu(index, object)
                                }

                                onObjectRemoved: function(index, object) {
                                    categoryMenu.removeMenu(object)
                                }
                            }

                            Instantiator {
                                model: canvasContextMenu.flatTypesForCategory(categoryMenu.modelData)
                                delegate: nodeMenuItemComponent

                                onObjectAdded: function(index, object) {
                                    categoryMenu.insertItem(index, object)
                                }

                                onObjectRemoved: function(index, object) {
                                    categoryMenu.removeItem(object)
                                }
                            }
                        }

                        onObjectAdded: function(index, object) {
                            addNodeMenu.insertMenu(index, object)
                        }

                        onObjectRemoved: function(index, object) {
                            addNodeMenu.removeMenu(object)
                        }
                    }
                }
            }

            Canvas {
                id: gridCanvas
                anchors.fill: parent
                z: 0

                property real visualGridSize: 40

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.fillStyle = "#3e3e3e"

                    const sceneGridSize = gridCanvas.visualGridSize / canvas.scaleFactor
                    const topLeft = canvas.viewToScene(0, 0)
                    const bottomRight = canvas.viewToScene(width, height)
                    const startX = Math.floor(topLeft.x / sceneGridSize) * sceneGridSize
                    const startY = Math.floor(topLeft.y / sceneGridSize) * sceneGridSize
                    const endX = Math.ceil(bottomRight.x / sceneGridSize) * sceneGridSize
                    const endY = Math.ceil(bottomRight.y / sceneGridSize) * sceneGridSize

                    for (let x = startX; x < endX; x += sceneGridSize) {
                        for (let y = startY; y < endY; y += sceneGridSize) {
                            const viewPos = canvas.sceneToView(x, y)
                            ctx.fillRect(viewPos.x, viewPos.y, 1, 1)
                        }
                    }
                }

                Connections {
                    target: canvas
                    function onScaleFactorChanged() { gridCanvas.requestPaint() }
                    function onContentXChanged() { gridCanvas.requestPaint() }
                    function onContentYChanged() { gridCanvas.requestPaint() }
                }
            }

            MouseArea {
                id: backgroundMouseArea
                anchors.fill: parent
                z: 0.5
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true

                property bool isPanning: false
                property real panStartX: 0
                property real panStartY: 0
                property real panContentStartX: 0
                property real panContentStartY: 0

                onPressed: function(mouse) {
                    if (mouse.button === Qt.LeftButton) {
                        isPanning = true
                        panStartX = mouse.x
                        panStartY = mouse.y
                        panContentStartX = canvas.contentX
                        panContentStartY = canvas.contentY
                        canvas.selectedNodeId = ""
                        mouse.accepted = true
                    } else if (mouse.button === Qt.RightButton) {
                        canvasContextMenu.clickScenePos = canvas.viewToScene(mouse.x, mouse.y)
                        canvasContextMenu.popup(mouse.x, mouse.y)
                        mouse.accepted = true
                    }
                }

                onPositionChanged: function(mouse) {
                    if (!isPanning) {
                        return
                    }

                    const dx = mouse.x - panStartX
                    const dy = mouse.y - panStartY
                    canvas.contentX = panContentStartX - dx / canvas.scaleFactor
                    canvas.contentY = panContentStartY - dy / canvas.scaleFactor
                    canvas.updateStatus()
                    mouse.accepted = true
                }

                onReleased: function(mouse) {
                    if (mouse.button === Qt.LeftButton) {
                        isPanning = false
                        mouse.accepted = true
                    }
                }

                onWheel: function(wheel) {
                    let zoomFactor = 1.1
                    if (wheel.angleDelta.y < 0) {
                        zoomFactor = 1.0 / zoomFactor
                    }
                    canvas.zoomAt(wheel.x, wheel.y, canvas.scaleFactor * zoomFactor)
                    wheel.accepted = true
                }
            }

            Item {
                id: sceneContent
                z: 1
                x: -canvas.contentX * canvas.scaleFactor
                y: -canvas.contentY * canvas.scaleFactor
                scale: canvas.scaleFactor
                transformOrigin: Item.TopLeft
                width: Math.max(canvas.width / canvas.scaleFactor, childrenRect.width + 10000)
                height: Math.max(canvas.height / canvas.scaleFactor, childrenRect.height + 10000)

                ConnectionCurve {
                    visible: canvas.isConnecting
                    startPos: canvas.connectStartPos
                    endPos: canvas.connectCurrentPos
                    isActive: true
                    lineColor: canvas.connectStartPort ? canvas.getPortColor(canvas.connectStartPort.portType) : "#ffffff"
                }

                Repeater {
                    model: root.connectionModel

                    delegate: ConnectionCurve {
                        id: connectionDelegate

                        required property string fromNodeId
                        required property int fromPortIndex
                        required property string toNodeId
                        required property int toPortIndex

                        property var fromNode: canvas.nodeUIItems[connectionDelegate.fromNodeId]
                        property var toNode: canvas.nodeUIItems[connectionDelegate.toNodeId]
                        property bool nodeSelected: canvas.selectedNodeId === connectionDelegate.fromNodeId
                                                    || canvas.selectedNodeId === connectionDelegate.toNodeId
                        property string portType: connectionDelegate.fromNode
                                                  && connectionDelegate.fromNode.outputs[connectionDelegate.fromPortIndex]
                                                  ? (connectionDelegate.fromNode.outputs[connectionDelegate.fromPortIndex].type || "ANY")
                                                  : "ANY"

                        lineColor: connectionDelegate.nodeSelected ? "#ffffff" : canvas.getPortColor(connectionDelegate.portType)
                        isActive: connectionDelegate.nodeSelected

                        startPos: {
                            if (connectionDelegate.fromNode) {
                                const trigger = connectionDelegate.fromNode.x + connectionDelegate.fromNode.y
                                return connectionDelegate.fromNode.getPortScenePos(false, connectionDelegate.fromPortIndex)
                            }
                            return Qt.point(0, 0)
                        }

                        endPos: {
                            if (connectionDelegate.toNode) {
                                const trigger = connectionDelegate.toNode.x + connectionDelegate.toNode.y
                                return connectionDelegate.toNode.getPortScenePos(true, connectionDelegate.toPortIndex)
                            }
                            return Qt.point(0, 0)
                        }
                    }
                }

                Repeater {
                    model: root.nodeModel

                    delegate: Node {
                        id: nodeDelegate

                        required property var model

                        nodeId: nodeDelegate.model.nodeId
                        nodeType: nodeDelegate.model.nodeType
                        title: nodeDelegate.model.title
                        x: nodeDelegate.model.x
                        y: nodeDelegate.model.y
                        inputs: nodeDelegate.model.inputs
                        outputs: nodeDelegate.model.outputs
                        params: nodeDelegate.model.params
                        runtime: nodeDelegate.model.runtime
                        executionState: nodeDelegate.model.executionState
                        executionMessage: nodeDelegate.model.executionMessage
                        canvasContext: canvas
                        dataTypeRegistry: root.dataTypeRegistry
                        modelCatalog: root.modelCatalog
                        nodeModel: root.nodeModel
                        connectionModel: root.connectionModel
                        graphExecutor: root.graphExecutor
                        previewDocumentId: root.activeWorkflowDocumentId()
                        selected: canvas.selectedNodeId === nodeDelegate.model.nodeId

                        onNodeClicked: function(id) {
                            canvas.selectedNodeId = id
                            canvas.selectedNodeX = nodeDelegate.x
                            canvas.selectedNodeY = nodeDelegate.y
                        }

                        onNodeDragged: function(newX, newY) {
                            root.nodeModel.moveNode(nodeDelegate.nodeId, newX, newY)
                            if (canvas.selectedNodeId === nodeDelegate.nodeId) {
                                canvas.selectedNodeX = newX
                                canvas.selectedNodeY = newY
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            SplitView.preferredWidth: 280
            SplitView.minimumWidth: 200
            color: "#252526"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Label {
                    text: "Properties"
                    color: "#cccccc"
                    font.bold: true
                }

                Loader {
                    id: propertyLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    sourceComponent: canvas.selectedNodeId === "" ? emptyPanelComponent : nodePropertyPanelComponent
                }
            }
        }

        Component {
            id: emptyPanelComponent

            Rectangle {
                color: "#2d2d2d"
                border.color: "#3e3e3e"

                Label {
                    anchors.centerIn: parent
                    text: "Select a node..."
                    color: "#666666"
                }
            }
        }

        Component {
            id: nodePropertyPanelComponent

            Rectangle {
                id: nodePropertyPanel

                property var nodeData: root.selectedNodeData
                readonly property string nodeTitle: nodePropertyPanel.nodeData
                        && nodePropertyPanel.nodeData.title !== undefined
                        ? String(nodePropertyPanel.nodeData.title)
                        : ""
                readonly property string nodeTypeName: nodePropertyPanel.nodeData
                        && nodePropertyPanel.nodeData.nodeType !== undefined
                        ? String(nodePropertyPanel.nodeData.nodeType)
                        : ""
                readonly property var nodeParams: nodePropertyPanel.nodeData
                        && nodePropertyPanel.nodeData.params !== undefined
                        ? nodePropertyPanel.nodeData.params
                        : []

                color: "#2d2d2d"
                border.color: "#3e3e3e"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Label {
                        text: nodePropertyPanel.nodeTitle
                        color: "#ffffff"
                        font.bold: true
                        font.pixelSize: 14
                    }

                    Label {
                        text: "Type: " + nodePropertyPanel.nodeTypeName
                        color: "#aaaaaa"
                        font.pixelSize: 11
                    }

                    Label {
                        text: "Position: (" + Math.round(canvas.selectedNodeX) + ", " + Math.round(canvas.selectedNodeY) + ")"
                        color: "#aaaaaa"
                        font.pixelSize: 11
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: "#3e3e3e"
                    }

                    Label {
                        text: "Parameters"
                        color: "#cccccc"
                        font.bold: true
                        font.pixelSize: 12
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: nodePropertyPanel.nodeParams

                        delegate: ParamEditor {
                            id: paramRow

                            required property var modelData

                            width: ListView.view ? ListView.view.width : 0
                            nodeId: canvas.selectedNodeId
                            param: paramRow.modelData
                            showLabel: true
                            modelCatalog: root.modelCatalog

                            onValueEdited: function(editedNodeId, paramName, value) {
                                root.updateNodeParamWithUndo(editedNodeId, paramName, value)
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
                    }
                }
            }
        }
    }

    FileDialog {
        id: saveDialog
        title: "Save Workflow"
        fileMode: FileDialog.SaveFile
        nameFilters: ["JSON Files (*.json)"]
        defaultSuffix: "json"

        onAccepted: {
            const saved = root.saveWorkflowTo(selectedFile)
            if (saved && root.pendingCloseAfterSave) {
                const tabId = root.pendingCloseTabId
                root.clearPendingCloseWorkflowTab()
                Qt.callLater(function() { root.closeWorkflowTab(tabId) })
            } else if (!saved && root.pendingCloseAfterSave) {
                root.clearPendingCloseWorkflowTab()
                statusLabel.text = "Save failed"
            } else if (saved && root.runPendingSnapshotAfterSave) {
                root.runPendingSnapshotAfterSave = false
                Qt.callLater(root.continuePendingSnapshotRun)
            } else if (!saved && root.runPendingSnapshotAfterSave) {
                root.requeuePendingSnapshotRun()
            }
        }

        onRejected: {
            if (root.pendingCloseAfterSave) {
                root.clearPendingCloseWorkflowTab()
                statusLabel.text = "Close canceled"
            } else if (root.runPendingSnapshotAfterSave) {
                root.requeuePendingSnapshotRun()
                statusLabel.text = "Save canceled"
            }
        }
    }

    FileDialog {
        id: loadDialog
        title: "Load Workflow"
        fileMode: FileDialog.OpenFile
        nameFilters: ["JSON Files (*.json)"]

        onAccepted: {
            root.loadWorkflowFrom(selectedFile)
        }
    }

    FolderDialog {
        id: modelRootDialog
        title: "Select Model Folder"

        onAccepted: {
            root.addModelRoot(root.pendingModelRootCategory, selectedFolder)
        }
    }

    Dialog {
        id: closeWorkflowDialog

        title: "Close Workflow"
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 440)
        modal: true
        closePolicy: Popup.NoAutoClose
        standardButtons: Dialog.NoButton

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                Layout.fillWidth: true
                text: "Save changes to " + root.workflowTabTitle(root.pendingCloseTabId) + " before closing?"
                color: "#ffffff"
                font.bold: true
                wrapMode: Text.Wrap
            }

            Label {
                Layout.fillWidth: true
                text: "Unsaved workflow changes will be lost if you discard them."
                color: "#bbbbbb"
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true

                Item {
                    Layout.fillWidth: true
                }

                Button {
                    text: "Cancel"
                    onClicked: {
                        root.clearPendingCloseWorkflowTab()
                        closeWorkflowDialog.close()
                    }
                }

                Button {
                    text: "Discard"
                    palette.button: "#7a3030"
                    palette.buttonText: "#ffffff"
                    onClicked: root.discardAndClosePendingWorkflowTab()
                }

                Button {
                    text: "Save"
                    palette.button: "#4a9eff"
                    palette.buttonText: "#ffffff"
                    onClicked: root.saveAndClosePendingWorkflowTab()
                }
            }
        }
    }

    Dialog {
        id: snapshotConflictDialog

        title: "Unsaved Workflow"
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 460)
        modal: true
        closePolicy: Popup.NoAutoClose

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                Layout.fillWidth: true
                text: "The current workflow has unsaved changes."
                color: "#ffffff"
                font.bold: true
                wrapMode: Text.Wrap
            }

            Label {
                Layout.fillWidth: true
                text: "Save it before loading the queued snapshot, discard the current changes and run, or cancel this queued run."
                color: "#bbbbbb"
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Button {
                    text: "Save"
                    Layout.fillWidth: true
                    onClicked: root.saveAndRunPendingSnapshot()
                }

                Button {
                    text: "Discard and Run"
                    Layout.fillWidth: true
                    onClicked: root.discardAndRunPendingSnapshot()
                }

                Button {
                    text: "Cancel"
                    Layout.fillWidth: true
                    onClicked: root.cancelPendingSnapshotRun()
                }
            }
        }
    }

    Component.onCompleted: {
        root.bindCurrentDocumentObjects()
        root.syncRuntimeDocumentId()
        root.refreshSchemaDiagnostics()
        root.refreshModelDiagnostics()
        if (root.diagnosticCount > 0) {
            statusLabel.text = "Diagnostics available: " + root.diagnosticCount
        }
    }

    Connections {
        target: root.documentManager

        function onCurrentDocumentChanged() {
            root.bindCurrentDocumentObjects()
        }

        function onUndoStateChanged() {
            root.syncAfterWorkflowHistoryChange()
        }
    }

    Connections {
        target: root.modelCatalog

        function onCatalogChanged() {
            root.refreshModelDiagnostics()
        }
    }

    Connections {
        target: root.graphExecutor

        function onRunningChanged() {
            root.executionRunning = root.graphExecutor.running
        }

        function onExecutionStarted() {
            root.executionRunning = true
            if (!root.activeExecutionItem) {
                root.prepareExecution(root.buildExecutionItem("Run"))
            }
            root.suppressNextExecutionError = false
            root.lastFailedNodeId = ""
            root.lastFailedNodeMessage = ""
            root.clearRuntimeDiagnostics()
            statusLabel.text = "Executing workflow..."
        }

        function onExecutionValidationFailed(issues) {
            root.suppressNextExecutionError = true
            root.setRuntimeDiagnostics("Validation", issues)
            statusLabel.text = "Validation failed. Issues: " + issues.length
            root.recordExecutionResult("failed", "Validation failed. Issues: " + issues.length, 0)
            root.focusFirstFailedNode(false)
            root.openDiagnostics("Validation Issues")
        }

        function onExecutionError(errorMsg) {
            root.executionRunning = false
            if (root.suppressNextExecutionError) {
                root.suppressNextExecutionError = false
                return
            }
            root.setExecutionDiagnostic(errorMsg)
            const oom = root.isOutOfMemoryMessage(errorMsg)
            statusLabel.text = oom ? "Execution failed: GPU out of memory" : "Execution failed"
            root.recordExecutionResult("failed", errorMsg, 0)
            if (oom) {
                root.refreshBackendStatusDiagnostics(false)
                root.openDiagnostics("GPU Memory Error")
            } else {
                root.openDiagnostics("Execution Error")
            }
            root.focusFirstFailedNode(false)
        }

        function onExecutionFinished(order) {
            root.executionRunning = false
            statusLabel.text = "Executed successfully. Nodes run: " + order.length
            root.recordExecutionResult("succeeded", "Executed successfully", order.length)
        }

        function onExecutionCanceled() {
            root.executionRunning = false
            statusLabel.text = "Execution canceled"
            root.recordExecutionResult("canceled", "Execution canceled", 0)
        }

        function onRuntimeDiagnostic(diagnostic) {
            const source = diagnostic && diagnostic.source ? diagnostic.source : "Runtime"
            root.appendRuntimeDiagnostic(source, diagnostic)
        }

        function onNodeStateChanged(nodeId, state, message) {
            if (state === "failed") {
                root.lastFailedNodeId = nodeId || ""
                root.lastFailedNodeMessage = message || ""
            }
        }
    }

    Connections {
        target: root.nodeModel

        function onNodeContentChanged(nodeId) {
            if (nodeId === "" || nodeId === canvas.selectedNodeId) {
                root.refreshSelectedNodeData()
            }
        }
    }

    Dialog {
        id: backendStatusDialog

        title: "Runtime"
        standardButtons: Dialog.Ok
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 820)
        height: Math.min(root.height - 120, 560)
        modal: true

        contentItem: ColumnLayout {
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        Layout.fillWidth: true
                        text: "Backend policy: " + root.backendPolicyLabel(root.documentManager ? root.documentManager.backendReleasePolicy : "keep_loaded")
                        color: "#ffffff"
                        font.bold: true
                    }

                    Label {
                        Layout.fillWidth: true
                        text: root.backendStatuses.length + " workflow runtime(s)"
                        color: "#aaaaaa"
                        font.pixelSize: 11
                    }
                }

                Button {
                    text: "Refresh"
                    enabled: !root.anyWorkflowRunning()
                    onClicked: root.refreshBackendStatusDiagnostics(false)
                }

                Button {
                    text: "Free GPU"
                    enabled: !root.anyWorkflowRunning()
                    onClicked: root.freeGpuMemory()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#3e3e3e"
            }

            ListView {
                id: backendStatusList

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.backendStatuses

                delegate: Rectangle {
                    id: backendStatusRow

                    required property var modelData

                    width: backendStatusList.width
                    height: backendStatusLayout.implicitHeight + 18
                    radius: 4
                    color: "#282828"
                    border.color: "#454545"

                    ColumnLayout {
                        id: backendStatusLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Label {
                                text: "tab " + backendStatusRow.modelData.tabId
                                color: "#888888"
                                font.pixelSize: 11
                            }

                            Label {
                                Layout.fillWidth: true
                                text: backendStatusRow.modelData.title || "Untitled"
                                color: "#ffffff"
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Label {
                                text: root.backendStateLabel(backendStatusRow.modelData)
                                color: root.backendStateColor(backendStatusRow.modelData)
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.backendCudaSummary(backendStatusRow.modelData)
                            color: "#cccccc"
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.backendMemorySummary(backendStatusRow.modelData)
                            color: "#bbbbbb"
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Label {
                                Layout.fillWidth: true
                                text: root.backendCacheSummary(backendStatusRow.modelData)
                                color: "#999999"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }

                            Label {
                                text: root.backendPolicyLabel(backendStatusRow.modelData.releasePolicy)
                                color: "#999999"
                                font.pixelSize: 10
                            }
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar {}
            }
        }
    }

    Dialog {
        id: diagnosticsDialog

        title: root.diagnosticsTitle
        standardButtons: Dialog.Ok
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 720)
        height: Math.min(root.height - 120, 520)
        modal: true

        contentItem: ColumnLayout {
            spacing: 10

            Label {
                Layout.fillWidth: true
                text: root.diagnosticCount + " issue(s)"
                      + "  |  " + root.diagnosticErrorCount + " error"
                      + ", " + root.diagnosticWarningCount + " warning"
                      + ", " + root.diagnosticInfoCount + " info"
                color: root.diagnosticsHaveErrors ? "#ff8f8f" : "#cccccc"
                font.bold: true
            }

            ListView {
                id: diagnosticsList

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.diagnostics

                delegate: Rectangle {
                    id: diagnosticRow

                    required property var modelData

                    width: diagnosticsList.width
                    height: diagnosticLayout.implicitHeight + 16
                    radius: 4
                    color: root.diagnosticRowColor(diagnosticRow.modelData.severity)
                    border.color: root.diagnosticBorderColor(diagnosticRow.modelData.severity)

                    ColumnLayout {
                        id: diagnosticLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Label {
                                text: diagnosticRow.modelData.source
                                color: "#ffffff"
                                font.bold: true
                                font.pixelSize: 12
                            }

                            Label {
                                text: diagnosticRow.modelData.severity
                                color: root.diagnosticSeverityColor(diagnosticRow.modelData.severity)
                                font.pixelSize: 11
                            }

                            Label {
                                text: diagnosticRow.modelData.category
                                visible: diagnosticRow.modelData.category !== ""
                                color: "#cccccc"
                                font.pixelSize: 11
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            Label {
                                text: diagnosticRow.modelData.code
                                visible: diagnosticRow.modelData.code !== ""
                                color: "#888888"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }

                            Button {
                                text: "Select"
                                visible: diagnosticRow.modelData.nodeId !== ""
                                enabled: !root.executionRunning
                                implicitHeight: 22
                                onClicked: root.focusNode(diagnosticRow.modelData.nodeId)
                            }
                        }

                        TextArea {
                            Layout.fillWidth: true
                            text: diagnosticRow.modelData.message
                            readOnly: true
                            selectByMouse: true
                            color: "#dddddd"
                            font.pixelSize: 12
                            wrapMode: TextEdit.Wrap
                            padding: 0
                            implicitHeight: Math.max(24, contentHeight + 4)

                            background: Rectangle {
                                color: "transparent"
                            }
                        }

                        TextArea {
                            Layout.fillWidth: true
                            visible: diagnosticRow.modelData.action !== ""
                            readOnly: true
                            selectByMouse: true
                            text: "Next: " + diagnosticRow.modelData.action
                            color: "#c7d2fe"
                            font.pixelSize: 11
                            wrapMode: TextEdit.Wrap
                            padding: 0
                            implicitHeight: visible ? Math.max(20, contentHeight + 4) : 0

                            background: Rectangle {
                                color: "transparent"
                            }
                        }

                        TextArea {
                            Layout.fillWidth: true
                            visible: diagnosticRow.modelData.nodeId !== ""
                                     || diagnosticRow.modelData.nodeType !== ""
                                     || diagnosticRow.modelData.location !== ""
                            readOnly: true
                            selectByMouse: true
                            text: {
                                const parts = []
                                if (diagnosticRow.modelData.nodeId !== "") {
                                    parts.push("node: " + diagnosticRow.modelData.nodeId)
                                }
                                if (diagnosticRow.modelData.nodeType !== "") {
                                    parts.push("type: " + diagnosticRow.modelData.nodeType)
                                }
                                if (diagnosticRow.modelData.location !== "") {
                                    parts.push("at: " + diagnosticRow.modelData.location)
                                }
                                return parts.join(" | ")
                            }
                            color: "#999999"
                            font.pixelSize: 10
                            wrapMode: TextEdit.Wrap
                            padding: 0
                            implicitHeight: visible ? Math.max(18, contentHeight + 4) : 0

                            background: Rectangle {
                                color: "transparent"
                            }
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar {}
            }
        }
    }

    Dialog {
        id: historyDiagnosticsDialog

        title: root.historyDiagnosticTitle
        standardButtons: Dialog.Ok
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 720)
        height: Math.min(root.height - 120, 500)
        modal: true

        contentItem: ColumnLayout {
            spacing: 10

            Label {
                Layout.fillWidth: true
                text: root.historyDiagnosticPreview.length + " captured issue(s)"
                color: "#cccccc"
                font.bold: true
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.historyDiagnosticPreview

                delegate: Rectangle {
                    id: historyDiagnosticRow

                    required property var modelData

                    width: ListView.view ? ListView.view.width : 0
                    height: historyDiagnosticLayout.implicitHeight + 16
                    radius: 4
                    color: root.diagnosticRowColor(historyDiagnosticRow.modelData.severity)
                    border.color: root.diagnosticBorderColor(historyDiagnosticRow.modelData.severity)

                    ColumnLayout {
                        id: historyDiagnosticLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Label {
                                text: historyDiagnosticRow.modelData.source
                                color: "#ffffff"
                                font.bold: true
                                font.pixelSize: 12
                            }

                            Label {
                                text: historyDiagnosticRow.modelData.severity
                                color: root.diagnosticSeverityColor(historyDiagnosticRow.modelData.severity)
                                font.pixelSize: 11
                            }

                            Label {
                                text: historyDiagnosticRow.modelData.nodeId
                                visible: historyDiagnosticRow.modelData.nodeId !== ""
                                color: "#aaaaaa"
                                font.pixelSize: 10
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Button {
                                text: "Select"
                                visible: historyDiagnosticRow.modelData.nodeId !== ""
                                enabled: !root.executionRunning
                                implicitHeight: 22
                                onClicked: root.focusNode(historyDiagnosticRow.modelData.nodeId)
                            }
                        }

                        TextArea {
                            Layout.fillWidth: true
                            text: historyDiagnosticRow.modelData.message
                            readOnly: true
                            selectByMouse: true
                            color: "#dddddd"
                            font.pixelSize: 12
                            wrapMode: TextEdit.Wrap
                            padding: 0
                            implicitHeight: Math.max(24, contentHeight + 4)

                            background: Rectangle {
                                color: "transparent"
                            }
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar {}
            }
        }
    }

    Dialog {
        id: closeUnsavedDialog

        title: "Unsaved Workflows"
        modal: true
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 440)
        standardButtons: Dialog.NoButton

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                Layout.fillWidth: true
                text: root.dirtyWorkflowSummary()
                color: "#dddddd"
                wrapMode: Text.Wrap
            }

            Label {
                Layout.fillWidth: true
                text: "Save the workflows you want to keep, or discard changes and quit."
                color: "#999999"
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true

                Item {
                    Layout.fillWidth: true
                }

                Button {
                    text: "Cancel"
                    onClicked: closeUnsavedDialog.close()
                }

                Button {
                    text: "Discard and Quit"
                    palette.button: "#7a3030"
                    palette.buttonText: "#ffffff"
                    onClicked: {
                        root.allowCloseWithoutPrompt = true
                        closeUnsavedDialog.close()
                        root.close()
                    }
                }
            }
        }
    }

    footer: Label {
        id: statusLabel
        text: "Ready"
        leftPadding: 12
        bottomPadding: 4
    }
}
