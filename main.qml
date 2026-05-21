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

    function workflowDirty() {
        return root.workflowManager ? root.workflowManager.dirty : false
    }

    function workflowDisplayTitle() {
        const name = root.workflowDisplayName(root.workflowManager ? root.workflowManager.currentFileUrl : "")
        return root.workflowDirty() ? name + " *" : name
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
    }

    function newWorkflow() {
        if (!root.workflowManager || root.executionRunning) {
            return
        }
        root.workflowManager.newWorkflow()
        root.resetCanvasForWorkflow(1)
        statusLabel.text = "New workflow"
    }

    function saveWorkflowTo(fileUrl) {
        if (!root.workflowManager || !fileUrl || String(fileUrl) === "") {
            return false
        }
        if (root.workflowManager.saveWorkflow(String(fileUrl))) {
            statusLabel.text = "Saved: " + root.workflowDisplayName(root.workflowManager.currentFileUrl)
            return true
        }
        statusLabel.text = "Save failed"
        return false
    }

    function saveCurrentWorkflow() {
        if (!root.workflowManager) {
            return
        }
        if (!root.workflowManager.hasCurrentFile()) {
            saveDialog.open()
            return
        }
        if (root.workflowManager.saveCurrentWorkflow()) {
            statusLabel.text = "Saved: " + root.workflowDisplayName(root.workflowManager.currentFileUrl)
        } else {
            statusLabel.text = "Save failed"
        }
    }

    function loadWorkflowFrom(fileUrl) {
        if (!root.workflowManager || !fileUrl || String(fileUrl) === "") {
            return
        }
        const maxNodeId = root.workflowManager.loadWorkflow(String(fileUrl))
        if (maxNodeId >= 0) {
            root.resetCanvasForWorkflow(maxNodeId + 1)
            statusLabel.text = "Loaded: " + root.workflowDisplayName(root.workflowManager.currentFileUrl)
        } else {
            statusLabel.text = "Load failed"
        }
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

    width: 1280
    height: 960
    visible: true
    title: qsTr("Workflow Editor") + " - " + root.workflowDisplayTitle()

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
                        root.graphExecutor.executeGraph()
                    }
                }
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
                    Layout.fillHeight: true
                    model: ["Assets", "Workflows", "Queue", "History"]
                    clip: true

                    delegate: Rectangle {
                        id: workspaceRow

                        required property string modelData

                        width: ListView.view ? ListView.view.width : 0
                        height: 32
                        radius: 4
                        color: workspaceMouse.containsMouse ? "#333333" : "transparent"

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            text: workspaceRow.modelData
                            color: "#aaaaaa"
                        }

                        MouseArea {
                            id: workspaceMouse
                            anchors.fill: parent
                            hoverEnabled: true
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

                color: "#2d2d2d"
                border.color: "#3e3e3e"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Label {
                        text: nodePropertyPanel.nodeData ? nodePropertyPanel.nodeData.title : ""
                        color: "#ffffff"
                        font.bold: true
                        font.pixelSize: 14
                    }

                    Label {
                        text: "Type: " + (nodePropertyPanel.nodeData ? nodePropertyPanel.nodeData.nodeType : "")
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
                        model: nodePropertyPanel.nodeData ? nodePropertyPanel.nodeData.params : []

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
            root.saveWorkflowTo(selectedFile)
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

    Component.onCompleted: {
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
            root.suppressNextExecutionError = false
            root.clearRuntimeDiagnostics()
            statusLabel.text = "Executing workflow..."
        }

        function onExecutionValidationFailed(issues) {
            root.suppressNextExecutionError = true
            root.setRuntimeDiagnostics("Validation", issues)
            statusLabel.text = "Validation failed. Issues: " + issues.length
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
            root.openDiagnostics("Execution Error")
        }

        function onExecutionFinished(order) {
            root.executionRunning = false
            statusLabel.text = "Executed successfully. Nodes run: " + order.length
        }

        function onExecutionCanceled() {
            root.executionRunning = false
            statusLabel.text = "Execution canceled"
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

    footer: Label {
        id: statusLabel
        text: "Ready"
        leftPadding: 12
        bottomPadding: 4
    }
}
