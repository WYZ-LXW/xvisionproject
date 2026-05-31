pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

Item {
    id: portRoot

    property string nodeId: ""
    property int portIndex: -1
    property bool isInput: true
    property string portName: ""
    property string portType: "ANY"
    property int slotWidth: 96
    property var canvasContext: null
    property var dataTypeRegistry: null
    property var connectionModel: null
    property bool connected: false
    property bool hovered: false

    readonly property bool magneticHovered: portRoot.canvasContext
                                           && portRoot.canvasContext.isConnecting
                                           && portRoot.canvasContext.hoveredPort
                                           && portRoot.canvasContext.hoveredPort.nodeId === portRoot.nodeId
                                           && portRoot.canvasContext.hoveredPort.portIndex === portRoot.portIndex
                                           && portRoot.canvasContext.hoveredPort.isInput === portRoot.isInput

    readonly property color typeColor: {
        if (portRoot.dataTypeRegistry) {
            return portRoot.dataTypeRegistry.colorForType(portRoot.portType)
        }
        switch (portRoot.portType) {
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

    width: Math.max(portRoot.slotWidth, portLabel.implicitWidth + 24)
    height: 20

    Menu {
        id: portMenu
        width: 120

        background: Rectangle {
            color: "#2d2d2d"
            border.color: "#404040"
            radius: 4
        }

        MenuItem {
            id: disconnectMenuItem
            text: "Disconnect"
            implicitHeight: 28

            contentItem: Text {
                text: disconnectMenuItem.text
                color: disconnectMenuItem.hovered ? "#ffffff" : "#cccccc"
                font.pixelSize: 12
                verticalAlignment: Text.AlignVCenter
                leftPadding: 10
            }

            background: Rectangle {
                color: disconnectMenuItem.hovered ? "#4a9eff" : "transparent"
                radius: 2
                anchors.fill: parent
                anchors.margins: 2
            }

            onTriggered: {
                if (portRoot.canvasContext) {
                    portRoot.canvasContext.disconnectPortWithUndo(portRoot.nodeId, portRoot.portIndex, portRoot.isInput)
                } else if (portRoot.connectionModel) {
                    portRoot.connectionModel.removeConnectionByPort(portRoot.nodeId, portRoot.portIndex, portRoot.isInput)
                }
            }
        }
    }

    Rectangle {
        id: dot
        width: 12
        height: 12
        radius: 6
        antialiasing: true
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: portRoot.isInput ? parent.left : undefined
        anchors.right: portRoot.isInput ? undefined : parent.right

        color: {
            if (portRoot.magneticHovered) return Qt.lighter(portRoot.typeColor, 1.8)
            if (portRoot.hovered) return Qt.lighter(portRoot.typeColor, 1.3)
            if (portRoot.connected) return portRoot.typeColor
            return Qt.darker(portRoot.typeColor, 1.5)
        }
        border.color: (portRoot.hovered || portRoot.magneticHovered) ? "#ffffff" : "transparent"
        border.width: (portRoot.hovered || portRoot.magneticHovered) ? 2 : 0
    }

    Label {
        id: portLabel
        text: portRoot.portName
        color: portRoot.hovered ? "#ffffff" : "#aaaaaa"
        font.pixelSize: 11
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: portRoot.isInput ? dot.right : undefined
        anchors.right: portRoot.isInput ? undefined : dot.left
        anchors.leftMargin: portRoot.isInput ? 6 : 0
        anchors.rightMargin: portRoot.isInput ? 0 : 6
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onEntered: {
            portRoot.hovered = true
            if (portRoot.canvasContext) {
                portRoot.canvasContext.hoveredPort = {
                    nodeId: portRoot.nodeId,
                    isInput: portRoot.isInput,
                    portIndex: portRoot.portIndex
                }
            }
        }

        onExited: {
            portRoot.hovered = false
            if (portRoot.canvasContext
                    && portRoot.canvasContext.hoveredPort
                    && portRoot.canvasContext.hoveredPort.nodeId === portRoot.nodeId
                    && portRoot.canvasContext.hoveredPort.portIndex === portRoot.portIndex) {
                portRoot.canvasContext.hoveredPort = null
            }
        }

        onPressed: function(mouse) {
            if (mouse.button === Qt.LeftButton) {
                if (!portRoot.canvasContext) {
                    return
                }

                const scenePos = portRoot.mapToItem(portRoot.canvasContext.sceneItem, mouse.x, mouse.y)
                portRoot.canvasContext.startConnection({
                    nodeId: portRoot.nodeId,
                    isInput: portRoot.isInput,
                    portIndex: portRoot.portIndex,
                    portType: portRoot.portType
                }, scenePos)
                mouse.accepted = true
            } else if (mouse.button === Qt.RightButton) {
                portMenu.popup(mouse.x, mouse.y)
                mouse.accepted = true
            }
        }

        onPositionChanged: function(mouse) {
            if (!portRoot.canvasContext) {
                return
            }

            const scenePos = portRoot.mapToItem(portRoot.canvasContext.sceneItem, mouse.x, mouse.y)
            portRoot.canvasContext.updateConnection(scenePos)
        }

        onReleased: function(mouse) {
            if (portRoot.canvasContext) {
                portRoot.canvasContext.finishConnection()
            }
            mouse.accepted = true
        }
    }
}
