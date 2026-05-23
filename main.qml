pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

ApplicationWindow {
    id: root

    required property var nodeRegistry
    required property var dataTypeRegistry
    required property var nodeModel
    required property var connectionModel
    required property var workflowManager
    required property var graphExecutor

    property bool executionRunning: root.graphExecutor ? root.graphExecutor.running : false
    property var schemaDiagnostics: []
    property var runtimeDiagnostics: []
    property var diagnostics: []
    property var selectedNodeData: null
    property string diagnosticsTitle: "Diagnostics"
    property bool suppressNextExecutionError: false
    property string activeWorkspaceSection: "Queue"
    property var executionQueue: []
    property var executionHistory: []
    property int nextExecutionRequestId: 1
    property var activeExecutionItem: null
    property var activeExecutionStartedAt: null
    property bool activeExecutionRecorded: false
    property var pendingSnapshotRunItem: null
    property string pendingSnapshotRunSource: ""
    property bool runPendingSnapshotAfterSave: false
    property string transientWorkflowSnapshot: ""
    property var workflowTabs: []
    property int activeWorkflowTabId: 0
    property int nextWorkflowTabId: 1
    property bool allowCloseWithoutPrompt: false

    readonly property int diagnosticCount: root.diagnostics.length
    readonly property bool diagnosticsHaveErrors: {
        for (let i = 0; i < root.diagnostics.length; ++i) {
            if ((root.diagnostics[i].severity || "error") === "error") {
                return true
            }
        }
        return false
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
            message: message
        }
    }

    function rebuildDiagnostics() {
        root.diagnostics = root.schemaDiagnostics.concat(root.runtimeDiagnostics)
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
        const normalized = root.normalizeDiagnostic(source, issue)
        const nextDiagnostics = root.runtimeDiagnostics.slice()
        nextDiagnostics.push(normalized)
        root.runtimeDiagnostics = nextDiagnostics
        root.rebuildDiagnostics()
    }

    function setExecutionDiagnostic(message) {
        root.appendRuntimeDiagnostic("Execution", {
            severity: "error",
            code: "execution_error",
            message: message
        })
    }

    function openDiagnostics(title) {
        root.diagnosticsTitle = title || "Diagnostics"
        diagnosticsDialog.open()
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
        const targetKey = root.normalizedWorkflowFileKey(fileUrl)
        if (targetKey === "") {
            return null
        }

        for (let i = 0; i < root.workflowTabs.length; ++i) {
            const tab = root.workflowTabs[i]
            if (root.normalizedWorkflowFileKey(tab.fileUrl) === targetKey) {
                return tab
            }
        }
        return null
    }

    function workflowDirty() {
        return root.workflowManager ? root.workflowManager.dirty : false
    }

    function workflowTabById(tabId) {
        for (let i = 0; i < root.workflowTabs.length; ++i) {
            if (root.workflowTabs[i].id === tabId) {
                return root.workflowTabs[i]
            }
        }
        return null
    }

    function activeWorkflowTab() {
        return root.workflowTabById(root.activeWorkflowTabId)
    }

    function workflowTabTitle(tab) {
        if (!tab) {
            return "Untitled"
        }
        if (tab.id === root.activeWorkflowTabId && root.workflowManager) {
            const currentName = root.workflowDisplayName(root.workflowManager.currentFileUrl)
            return currentName === "Untitled" ? tab.title : currentName
        }
        return tab.title || "Untitled"
    }

    function workflowDocumentId(tabId) {
        return tabId > 0 ? "tab_" + tabId : "tab_default"
    }

    function activeWorkflowDocumentId() {
        return root.workflowDocumentId(root.activeWorkflowTabId)
    }

    function syncRuntimeDocumentId() {
        if (root.graphExecutor) {
            root.graphExecutor.documentId = root.activeWorkflowDocumentId()
        }
    }

    function workflowTabDirty(tab) {
        if (!tab) {
            return false
        }
        if (tab.id === root.activeWorkflowTabId) {
            return root.workflowDirty()
        }
        if (tab.cleanSnapshot !== undefined) {
            return tab.snapshot !== tab.cleanSnapshot
        }
        return !!tab.dirty
    }

    function workflowDisplayTitle() {
        const tab = root.activeWorkflowTab()
        const name = tab ? root.workflowTabTitle(tab)
                         : root.workflowDisplayName(root.workflowManager ? root.workflowManager.currentFileUrl : "")
        return root.workflowDirty() ? name + " *" : name
    }

    function replaceWorkflowTab(updatedTab) {
        const nextTabs = []
        let replaced = false
        for (let i = 0; i < root.workflowTabs.length; ++i) {
            if (root.workflowTabs[i].id === updatedTab.id) {
                nextTabs.push(updatedTab)
                replaced = true
            } else {
                nextTabs.push(root.workflowTabs[i])
            }
        }
        if (!replaced) {
            nextTabs.push(updatedTab)
        }
        root.workflowTabs = nextTabs
    }

    function captureActiveWorkflowTab() {
        if (!root.workflowManager || root.activeWorkflowTabId === 0) {
            return
        }

        const tab = root.activeWorkflowTab()
        if (!tab) {
            return
        }

        const currentName = root.workflowDisplayName(root.workflowManager.currentFileUrl)
        const title = currentName === "Untitled" ? (tab.title || "Untitled") : currentName
        root.replaceWorkflowTab({
            id: tab.id,
            title: title,
            fileUrl: root.workflowManager.currentFileUrl,
            snapshot: root.workflowManager.currentWorkflowJson(),
            cleanSnapshot: root.workflowManager.cleanWorkflowJson(),
            dirty: root.workflowDirty(),
            transientSnapshot: root.transientWorkflowSnapshot
        })
    }

    function ensureWorkflowTabs() {
        if (!root.workflowManager || root.workflowTabs.length > 0) {
            return
        }

        const id = root.nextWorkflowTabId++
        root.activeWorkflowTabId = id
        root.workflowTabs = [{
            id: id,
            title: "Untitled " + id,
            fileUrl: root.workflowManager.currentFileUrl,
            snapshot: root.workflowManager.currentWorkflowJson(),
            cleanSnapshot: root.workflowManager.cleanWorkflowJson(),
            dirty: root.workflowDirty(),
            transientSnapshot: root.transientWorkflowSnapshot
        }]
    }

    function createNewWorkflowTab() {
        if (!root.workflowManager || root.executionRunning) {
            return
        }

        root.ensureWorkflowTabs()
        root.captureActiveWorkflowTab()

        const id = root.nextWorkflowTabId++
        root.workflowManager.newWorkflow()
        root.transientWorkflowSnapshot = ""
        root.resetCanvasForWorkflow(1)
        root.activeWorkflowTabId = id
        root.workflowTabs = root.workflowTabs.concat([{
            id: id,
            title: "Untitled " + id,
            fileUrl: "",
            snapshot: root.workflowManager.currentWorkflowJson(),
            cleanSnapshot: root.workflowManager.cleanWorkflowJson(),
            dirty: false,
            transientSnapshot: ""
        }])
        root.syncRuntimeDocumentId()
        statusLabel.text = "New workflow tab"
    }

    function switchWorkflowTab(tabId) {
        if (!root.workflowManager || root.executionRunning || tabId === root.activeWorkflowTabId) {
            return
        }

        root.ensureWorkflowTabs()
        root.captureActiveWorkflowTab()

        let targetTab = null
        for (let i = 0; i < root.workflowTabs.length; ++i) {
            if (root.workflowTabs[i].id === tabId) {
                targetTab = root.workflowTabs[i]
                break
            }
        }
        if (!targetTab) {
            return
        }

        const maxNodeId = root.workflowManager.restoreWorkflowJsonWithCleanSnapshot(
                    targetTab.snapshot,
                    targetTab.fileUrl || "",
                    targetTab.cleanSnapshot || "")
        if (maxNodeId < 0) {
            statusLabel.text = "Workflow tab failed to load"
            return
        }

        root.activeWorkflowTabId = targetTab.id
        root.transientWorkflowSnapshot = targetTab.transientSnapshot || ""
        root.resetCanvasForWorkflow(maxNodeId + 1)
        root.syncRuntimeDocumentId()
        statusLabel.text = "Switched: " + root.workflowTabTitle(targetTab)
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
        canvas.nodeIdCounter = Math.max(1, nextNodeId)
        canvas.scaleFactor = 1.0
        canvas.contentX = 0
        canvas.contentY = 0
        canvas.updateStatus()
        root.clearRuntimeDiagnostics()
        root.syncRuntimeDocumentId()
    }

    function newWorkflow() {
        if (!root.workflowManager || root.executionRunning) {
            return
        }
        root.createNewWorkflowTab()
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
            root.switchWorkflowTab(existingTab.id)
            statusLabel.text = "Switched to open workflow: " + root.workflowTabTitle(existingTab)
            return
        }

        const maxNodeId = root.workflowManager.loadWorkflow(String(fileUrl))
        if (maxNodeId >= 0) {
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
        const dirtyTabs = []
        for (let i = 0; i < root.workflowTabs.length; ++i) {
            const tab = root.workflowTabs[i]
            if (root.workflowTabDirty(tab)) {
                dirtyTabs.push(tab)
            }
        }
        return dirtyTabs
    }

    function hasDirtyWorkflowTabs() {
        return root.dirtyWorkflowTabs().length > 0
    }

    function dirtyWorkflowSummary() {
        const dirtyTabs = root.dirtyWorkflowTabs()
        if (dirtyTabs.length === 0) {
            return "No unsaved workflows."
        }

        const names = []
        for (let i = 0; i < dirtyTabs.length && i < 4; ++i) {
            names.push(root.workflowTabTitle(dirtyTabs[i]))
        }
        const suffix = dirtyTabs.length > names.length ? "\n..." : ""
        return dirtyTabs.length + " unsaved workflow(s):\n" + names.join("\n") + suffix
    }

    function clearExecutionCache() {
        if (!root.graphExecutor || root.executionRunning) {
            return
        }
        root.graphExecutor.clearExecutionCache()
        statusLabel.text = "Execution cache cleared"
    }

    function restartPythonBackend() {
        if (!root.graphExecutor || root.executionRunning) {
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
            tabId: root.activeWorkflowTabId,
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
            diagnosticCount: root.runtimeDiagnostics.length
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

    function runCurrentWorkflow() {
        if (!root.graphExecutor || root.executionRunning) {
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
        if (!item || root.executionRunning || !root.workflowManager || !root.graphExecutor) {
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
        if (!item || root.executionRunning || !root.workflowManager || !root.graphExecutor) {
            return
        }

        if (item.tabId && item.tabId !== root.activeWorkflowTabId && root.workflowTabById(item.tabId)) {
            root.switchWorkflowTab(item.tabId)
            if (item.tabId !== root.activeWorkflowTabId) {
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
        if (root.executionRunning || root.executionQueue.length === 0) {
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
            return
        }

        if (root.executionRunning) {
            closeEvent.accepted = false
            statusLabel.text = "Cancel execution before closing"
            return
        }

        root.ensureWorkflowTabs()
        root.captureActiveWorkflowTab()
        if (root.hasDirtyWorkflowTabs()) {
            closeEvent.accepted = false
            closeUnsavedDialog.open()
        }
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
                        model: root.workflowTabs

                        delegate: Rectangle {
                            id: workflowTabItem

                            required property var modelData

                            property bool tabActive: workflowTabItem.modelData.id === root.activeWorkflowTabId
                            property bool tabDirty: root.workflowTabDirty(workflowTabItem.modelData)

                            width: Math.max(96, Math.min(180, tabTitle.implicitWidth + 24))
                            height: 26
                            radius: 4
                            color: workflowTabItem.tabActive ? "#3a3a3a" : (tabMouse.containsMouse ? "#303030" : "#252526")
                            border.color: workflowTabItem.tabActive ? "#5a5a5a" : "#3a3a3a"

                            Text {
                                id: tabTitle

                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                text: root.workflowTabTitle(workflowTabItem.modelData)
                                      + (workflowTabItem.tabDirty ? " *" : "")
                                color: workflowTabItem.tabActive ? "#ffffff" : "#bbbbbb"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                id: tabMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.executionRunning
                                onClicked: root.switchWorkflowTab(workflowTabItem.modelData.id)
                            }
                        }
                    }
                }
            }

            Button {
                text: "New"
                enabled: !root.executionRunning
                onClicked: root.newWorkflow()
            }

            Button {
                text: root.workflowDirty() ? "Save *" : "Save"
                enabled: !root.executionRunning
                font.bold: root.workflowDirty()
                onClicked: root.saveCurrentWorkflow()
            }

            Button {
                text: "Save As"
                enabled: !root.executionRunning
                onClicked: saveDialog.open()
            }

            Button {
                text: "Load"
                enabled: !root.executionRunning
                onClicked: loadDialog.open()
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
                enabled: !root.executionRunning
                onClicked: root.enqueueCurrentWorkflow(false)
            }

            Button {
                text: "Clear Cache"
                enabled: !root.executionRunning
                onClicked: root.clearExecutionCache()
            }

            Button {
                text: "Restart Backend"
                enabled: !root.executionRunning
                onClicked: root.restartPythonBackend()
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
                    model: ["Assets", "Workflows", "Queue", "History"]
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
                        case "Workflows": return workflowsPanelComponent
                        default: return assetsPanelComponent
                        }
                    }
                }
            }

            Component {
                id: assetsPanelComponent

                Rectangle {
                    color: "transparent"

                    Text {
                        anchors.fill: parent
                        text: "Assets panel is reserved for generated images, input media, and model assets."
                        color: "#777777"
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
            }

            Component {
                id: workflowsPanelComponent

                Rectangle {
                    color: "transparent"

                    Text {
                        anchors.fill: parent
                        text: "Workflow browser will live here after multi-document and project-library support are ready."
                        color: "#777777"
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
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
                            height: 92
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

                                Label {
                                    text: historyRow.modelData.message
                                    visible: historyRow.modelData.message !== ""
                                    color: "#888888"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {}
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
                    root.connectionModel.addConnection(fromPort.nodeId, fromPort.portIndex, toPort.nodeId, toPort.portIndex)
                }

                canvas.connectStartPort = null
                canvas.hoveredPort = null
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
                case "CLIP": return "#60a5fa"
                case "VAE": return "#f472b6"
                case "MASK": return "#9ca3af"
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
                root.nodeModel.addNodeFromDefinition(newNodeId, typeDef.id, scenePos.x, scenePos.y)
                canvas.selectedNodeId = newNodeId
                canvas.selectedNodeX = scenePos.x
                canvas.selectedNodeY = scenePos.y
            }

            Component.onCompleted: canvas.updateStatus()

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

                            onValueEdited: function(editedNodeId, paramName, value) {
                                if (root.nodeModel && editedNodeId !== "") {
                                    root.nodeModel.updateNodeParam(editedNodeId, paramName, value)
                                }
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
            if (saved && root.runPendingSnapshotAfterSave) {
                root.runPendingSnapshotAfterSave = false
                Qt.callLater(root.continuePendingSnapshotRun)
            } else if (!saved && root.runPendingSnapshotAfterSave) {
                root.requeuePendingSnapshotRun()
            }
        }

        onRejected: {
            if (root.runPendingSnapshotAfterSave) {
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
        root.ensureWorkflowTabs()
        root.syncRuntimeDocumentId()
        root.refreshSchemaDiagnostics()
        if (root.diagnosticCount > 0) {
            statusLabel.text = "Diagnostics available: " + root.diagnosticCount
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
            root.clearRuntimeDiagnostics()
            statusLabel.text = "Executing workflow..."
        }

        function onExecutionValidationFailed(issues) {
            root.suppressNextExecutionError = true
            root.setRuntimeDiagnostics("Validation", issues)
            statusLabel.text = "Validation failed. Issues: " + issues.length
            root.recordExecutionResult("failed", "Validation failed. Issues: " + issues.length, 0)
            root.openDiagnostics("Validation Issues")
        }

        function onExecutionError(errorMsg) {
            root.executionRunning = false
            if (root.suppressNextExecutionError) {
                root.suppressNextExecutionError = false
                return
            }
            root.setExecutionDiagnostic(errorMsg)
            statusLabel.text = "Execution failed"
            root.recordExecutionResult("failed", errorMsg, 0)
            root.openDiagnostics("Execution Error")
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
                    color: diagnosticRow.modelData.severity === "error" ? "#332020" : "#302f22"
                    border.color: diagnosticRow.modelData.severity === "error" ? "#7a3030" : "#6f6226"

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
                                color: diagnosticRow.modelData.severity === "error" ? "#ff8f8f" : "#fbbf24"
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
