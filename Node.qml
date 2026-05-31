pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: nodeRoot

    property string nodeId: ""
    property string nodeType: ""
    property string title: "Node"
    property var inputs: []
    property var outputs: []
    property var params: []
    property var runtime: ({})
    property var canvasContext: null
    property var dataTypeRegistry: null
    property var modelCatalog: null
    property var nodeModel: null
    property var connectionModel: null
    property var graphExecutor: null
    property string previewDocumentId: "tab_default"
    property bool selected: false
    property string executionState: "idle"
    property string executionMessage: ""
    property int nodeWidth: 220
    property int portSlotWidth: 108

    signal nodeClicked(string nodeId)
    signal nodeDragged(real newX, real newY)

    readonly property color stateColor: {
        switch (nodeRoot.executionState) {
        case "queued": return "#6b7280"
        case "running": return "#fbbf24"
        case "success": return "#34d399"
        case "cached": return "#60a5fa"
        case "failed": return "#ff6b6b"
        case "skipped": return "#555555"
        default: return "#3e3e3e"
        }
    }

    readonly property string stateLabel: {
        switch (nodeRoot.executionState) {
        case "queued": return "Queued"
        case "running": return "Running"
        case "success": return "Done"
        case "cached": return "Cached"
        case "failed": return "Failed"
        case "skipped": return "Skipped"
        default: return ""
        }
    }

    readonly property bool previewEnabled: nodeRoot.runtime && nodeRoot.runtime.preview === true

    z: nodeRoot.selected ? 2 : 1
    width: nodeRoot.nodeWidth
    height: mainLayout.implicitHeight
    radius: 6
    antialiasing: true
    color: "#1e1e1e"
    border.color: nodeRoot.selected ? "#4a9eff" : nodeRoot.stateColor
    border.width: nodeRoot.selected || nodeRoot.executionState !== "idle" ? 2 : 1

    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        radius: nodeRoot.radius + 2
        color: "transparent"
        border.color: nodeRoot.selected ? "#4a9eff" : (nodeRoot.executionState !== "idle" ? nodeRoot.stateColor : "transparent")
        border.width: 2
        opacity: nodeRoot.selected ? 0.2 : (nodeRoot.executionState === "running" ? 0.35 : 0.18)
        z: -1
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        property real dragStartSceneX: 0
        property real dragStartSceneY: 0
        property real dragStartNodeX: 0
        property real dragStartNodeY: 0
        property bool dragMoved: false
        property string dragBeforeSnapshot: ""

        Menu {
            id: nodeContextMenu
            width: 150

            background: Rectangle {
                color: "#2d2d2d"
                border.color: "#404040"
                radius: 4
            }

            MenuItem {
                id: deleteNodeMenuItem
                text: "Delete Node"
                implicitHeight: 28

                contentItem: Text {
                    text: deleteNodeMenuItem.text
                    color: deleteNodeMenuItem.hovered ? "#ff6b6b" : "#cccccc"
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 10
                }

                background: Rectangle {
                    color: deleteNodeMenuItem.hovered ? "#3e1e1e" : "transparent"
                    radius: 2
                    anchors.fill: parent
                    anchors.margins: 2
                }

                onTriggered: {
                    if (nodeRoot.canvasContext) {
                        nodeRoot.canvasContext.deleteNodeWithUndo(nodeRoot.nodeId)
                    }
                }
            }
        }

        onPressed: function(mouse) {
            if (mouse.button === Qt.LeftButton) {
                dragArea.dragStartSceneX = nodeRoot.x + mouse.x
                dragArea.dragStartSceneY = nodeRoot.y + mouse.y
                dragArea.dragStartNodeX = nodeRoot.x
                dragArea.dragStartNodeY = nodeRoot.y
                dragArea.dragMoved = false
                dragArea.dragBeforeSnapshot = nodeRoot.canvasContext
                        ? nodeRoot.canvasContext.beginEditSnapshot()
                        : ""
                nodeRoot.nodeClicked(nodeRoot.nodeId)
                mouse.accepted = true
            } else if (mouse.button === Qt.RightButton) {
                nodeRoot.nodeClicked(nodeRoot.nodeId)
                nodeContextMenu.popup(mouse.x, mouse.y)
                mouse.accepted = true
            }
        }

        onPositionChanged: function(mouse) {
            if (!(mouse.buttons & Qt.LeftButton)) {
                return
            }

            const sceneX = nodeRoot.x + mouse.x
            const sceneY = nodeRoot.y + mouse.y
            const dx = sceneX - dragArea.dragStartSceneX
            const dy = sceneY - dragArea.dragStartSceneY

            if (Math.sqrt(dx * dx + dy * dy) > 3) {
                nodeRoot.x = dragArea.dragStartNodeX + dx
                nodeRoot.y = dragArea.dragStartNodeY + dy
                dragArea.dragMoved = true
                nodeRoot.nodeDragged(nodeRoot.x, nodeRoot.y)
            }
            mouse.accepted = true
        }

        onReleased: function(mouse) {
            if (mouse.button === Qt.LeftButton
                    && dragArea.dragMoved
                    && nodeRoot.canvasContext
                    && dragArea.dragBeforeSnapshot !== "") {
                nodeRoot.canvasContext.commitEditSnapshot("Move Node", dragArea.dragBeforeSnapshot)
            }
            dragArea.dragMoved = false
            dragArea.dragBeforeSnapshot = ""
        }
    }

    ColumnLayout {
        id: mainLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: nodeRoot.radius
            color: {
                if (nodeRoot.nodeType.startsWith("Load")) return "#2d5a3d"
                if (nodeRoot.nodeType.startsWith("Save")) return "#5a2d2d"
                if (nodeRoot.nodeType.indexOf("Sampler") >= 0) return "#3d2d5a"
                return "#2d2d2d"
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.radius
                color: parent.color
            }

            Label {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: stateBadge.visible ? stateBadge.left : parent.right
                anchors.rightMargin: stateBadge.visible ? 6 : 10
                anchors.verticalCenter: parent.verticalCenter
                text: nodeRoot.title
                color: "#cccccc"
                font.pixelSize: 12
                font.bold: true
                elide: Text.ElideRight
            }

            Rectangle {
                id: stateBadge
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: nodeRoot.stateLabel !== ""
                width: stateText.implicitWidth + 12
                height: 18
                radius: 3
                color: Qt.darker(nodeRoot.stateColor, 1.8)
                border.color: nodeRoot.stateColor

                Text {
                    id: stateText
                    anchors.centerIn: parent
                    text: nodeRoot.stateLabel
                    color: "#ffffff"
                    font.pixelSize: 9
                    font.bold: true
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(inputsCol.implicitHeight, outputsCol.implicitHeight) + 8
            Layout.topMargin: 4
            visible: nodeRoot.inputs.length > 0 || nodeRoot.outputs.length > 0

            Column {
                id: inputsCol
                anchors.left: parent.left
                anchors.leftMargin: -6
                anchors.top: parent.top
                spacing: 6

                Repeater {
                    model: nodeRoot.inputs

                    Port {
                        id: inputPort

                        required property int index
                        required property var modelData

                        nodeId: nodeRoot.nodeId
                        portIndex: inputPort.index
                        isInput: true
                        portName: inputPort.modelData.name || ""
                        portType: inputPort.modelData.type || "ANY"
                        slotWidth: nodeRoot.portSlotWidth
                        canvasContext: nodeRoot.canvasContext
                        dataTypeRegistry: nodeRoot.dataTypeRegistry
                        connectionModel: nodeRoot.connectionModel
                    }
                }
            }

            Column {
                id: outputsCol
                anchors.right: parent.right
                anchors.rightMargin: -6
                anchors.top: parent.top
                spacing: 6

                Repeater {
                    model: nodeRoot.outputs

                    Port {
                        id: outputPort

                        required property int index
                        required property var modelData

                        nodeId: nodeRoot.nodeId
                        portIndex: outputPort.index
                        isInput: false
                        portName: outputPort.modelData.name || ""
                        portType: outputPort.modelData.type || "ANY"
                        slotWidth: nodeRoot.portSlotWidth
                        canvasContext: nodeRoot.canvasContext
                        dataTypeRegistry: nodeRoot.dataTypeRegistry
                        connectionModel: nodeRoot.connectionModel
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 8
            spacing: 6
            visible: nodeRoot.executionMessage !== ""

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#3e3e3e"
            }

            Label {
                Layout.fillWidth: true
                text: nodeRoot.executionMessage
                color: nodeRoot.executionState === "failed" ? "#ff8f8f" : "#888888"
                font.pixelSize: 10
                wrapMode: Text.Wrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 8
            spacing: 6
            visible: nodeRoot.params.length > 0

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#3e3e3e"
                visible: nodeRoot.inputs.length > 0 || nodeRoot.outputs.length > 0
            }

            Repeater {
                model: nodeRoot.params

                delegate: ParamEditor {
                    id: paramDelegate

                    required property var modelData

                    nodeId: nodeRoot.nodeId
                    param: paramDelegate.modelData
                    showLabel: true
                    compact: true
                    modelCatalog: nodeRoot.modelCatalog

                    onValueEdited: function(editedNodeId, paramName, value) {
                        nodeRoot.updateParamData(paramName, value)
                    }
                }
            }
        }

        Rectangle {
            id: previewContainer
            Layout.fillWidth: true
            Layout.preferredHeight: nodeRoot.previewEnabled && previewImage.status === Image.Ready
                                    ? Math.min(300, previewImage.implicitHeight)
                                    : 0
            Layout.margins: 8
            color: "#121212"
            radius: 4
            clip: true
            visible: nodeRoot.previewEnabled && previewImage.status === Image.Ready

            Image {
                id: previewImage
                anchors.fill: parent
                fillMode: Image.PreserveAspectFit
                smooth: true
                cache: false
            }

            Connections {
                target: nodeRoot.graphExecutor

                function onNodePreviewUpdated(updatedDocumentId, updatedNodeId) {
                    if (updatedDocumentId === nodeRoot.previewDocumentId
                            && updatedNodeId === nodeRoot.nodeId
                            && nodeRoot.previewEnabled) {
                        nodeRoot.refreshPreviewSource()
                    }
                }
            }
        }

        Item {
            Layout.preferredHeight: 4
        }
    }

    Component.onCompleted: {
        if (nodeRoot.canvasContext) {
            const items = nodeRoot.canvasContext.nodeUIItems
            items[nodeRoot.nodeId] = nodeRoot
            nodeRoot.canvasContext.nodeUIItems = items
        }
        nodeRoot.refreshPreviewSource()
    }

    Component.onDestruction: {
        if (nodeRoot.canvasContext) {
            const items = nodeRoot.canvasContext.nodeUIItems
            if (items[nodeRoot.nodeId] === nodeRoot) {
                delete items[nodeRoot.nodeId]
            }
            nodeRoot.canvasContext.nodeUIItems = items
        }
    }

    function getPortScenePos(isInput, index) {
        const col = isInput ? inputsCol : outputsCol
        if (index < 0 || index >= col.children.length) {
            return Qt.point(nodeRoot.x, nodeRoot.y)
        }

        const portItem = col.children[index]
        const dotCenterX = isInput ? 6 : portItem.width - 6
        const dotCenterY = portItem.height / 2
        return portItem.mapToItem(nodeRoot.parent, dotCenterX, dotCenterY)
    }

    function updateParamData(paramName, value) {
        if (nodeRoot.canvasContext) {
            nodeRoot.canvasContext.updateNodeParamWithUndo(nodeRoot.nodeId, paramName, value)
        }
    }

    function refreshPreviewSource() {
        if (!nodeRoot.previewEnabled || nodeRoot.nodeId === "") {
            previewImage.source = ""
            return
        }

        if (!nodeRoot.graphExecutor
                || !nodeRoot.graphExecutor.hasPreviewImage(nodeRoot.previewDocumentId, nodeRoot.nodeId)) {
            previewImage.source = ""
            return
        }

        previewImage.source = "image://workflow/"
                + nodeRoot.previewDocumentId + "/" + nodeRoot.nodeId
                + "?t=" + Date.now()
    }

    onNodeIdChanged: nodeRoot.refreshPreviewSource()
    onPreviewDocumentIdChanged: nodeRoot.refreshPreviewSource()
    onPreviewEnabledChanged: nodeRoot.refreshPreviewSource()
}
