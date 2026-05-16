import QtQuick
import QtQuick.Controls

Item {
    id: root

    // 【新增】：端口身份信息
    property string nodeId: ""
    property int portIndex: -1

    property bool isInput: true
    property string portName: ""
    property string portType: "ANY"

    property bool connected: false
    property bool hovered: false

    // 【新增】：判断当前端口是否正被鼠标“磁吸”瞄准
    property bool isMagneticHovered: canvas.isConnecting && canvas.hoveredPort &&
                                     canvas.hoveredPort.nodeId === root.nodeId &&
                                     canvas.hoveredPort.portIndex === root.portIndex &&
                                     canvas.hoveredPort.isInput === root.isInput

    width: portLabel.width + 18 + 6
    height: 20

    property color typeColor: {
        switch(portType) {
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

    // 【新增】：端口专属的右键小菜单
    Menu {
        id: portMenu
        width: 120 // 【修复 1】：明确指定菜单的宽度

        // 菜单背景样式，匹配深色主题
        background: Rectangle {
            color: "#2d2d2d"
            border.color: "#404040"
            radius: 4
        }

        // 菜单项：断开连线
        MenuItem {
            text: "Disconnect"
            implicitHeight: 28 // 【修复 2】：明确指定菜单项的高度

            // 文本样式
            contentItem: Text {
                text: parent.text
                color: parent.hovered ? "#ffffff" : "#cccccc"
                font.pixelSize: 12
                verticalAlignment: Text.AlignVCenter
                leftPadding: 10 // 让文字不要紧贴边缘
            }

            // 鼠标悬浮时的背景高亮
            background: Rectangle {
                color: parent.hovered ? "#4a9eff" : "transparent"
                radius: 2
                anchors.fill: parent
                anchors.margins: 2
            }

            // 【核心逻辑】：点击后执行删除操作
            onTriggered: {
                CppConnectionModel.removeConnectionByPort(root.nodeId, root.portIndex, root.isInput)
            }
        }
        // 此处后续可以方便地继续添加 MenuItem，比如 "Rename Port" 等等
    }

    Rectangle {
        id: dot
        width: 12
        height: 12
        radius: 6
        antialiasing: true // 【新增】：确保端口圆点平滑
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: isInput ? parent.left : undefined
        anchors.right: isInput ? undefined : parent.right

        color: {
            // 【修改】：优先响应磁吸高亮
            if (isMagneticHovered) return Qt.lighter(typeColor, 1.8)
            if (hovered) return Qt.lighter(typeColor, 1.3)
            if (connected) return typeColor
            return Qt.darker(typeColor, 1.5)
        }

        // 【修改】：磁吸时也显示白色边框发光
        border.color: (hovered || isMagneticHovered) ? "#ffffff" : "transparent"
        border.width: (hovered || isMagneticHovered) ? 2 : 0
    }

    Label {
        id: portLabel
        text: portName
        color: root.hovered ? "#ffffff" : "#aaaaaa"
        font.pixelSize: 11
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: isInput ? dot.right : undefined
        anchors.right: isInput ? undefined : dot.left
        anchors.leftMargin: isInput ? 6 : 0
        anchors.rightMargin: isInput ? 0 : 6
    }

    // 【核心交互】：负责拖出连线和接收连线
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true

        // 【新增】：允许接收左键和右键
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // 1. 鼠标悬浮时，将自己的身份报告给全局
        onEntered: {
            root.hovered = true
            canvas.hoveredPort = { nodeId: root.nodeId, isInput: root.isInput, portIndex: root.portIndex }
        }
        onExited: {
            root.hovered = false
            if (canvas.hoveredPort && canvas.hoveredPort.nodeId === root.nodeId && canvas.hoveredPort.portIndex === root.portIndex) {
                canvas.hoveredPort = null
            }
        }

        // 2. 按下时的逻辑分流
        onPressed: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                // 左键：开始绘制虚拟连线
                var scenePos = root.mapToItem(canvas.sceneItem, mouse.x, mouse.y)
                // 【核心修改】：在载荷中增加 portType 属性！
                canvas.startConnection({
                    nodeId: root.nodeId,
                    isInput: root.isInput,
                    portIndex: root.portIndex,
                    portType: root.portType
                }, scenePos)
            }
            else if (mouse.button === Qt.RightButton) {
                // 【新增】：右键：删除与当前端口相关的所有连线
                // CppConnectionModel.removeConnectionByPort(root.nodeId, root.portIndex, root.isInput)
                portMenu.popup(mouse.x, mouse.y)
            }
        }

        // 3. 拖拽时，更新虚拟连线的终点
        onPositionChanged: (mouse) => {
            var scenePos = root.mapToItem(canvas.sceneItem, mouse.x, mouse.y)
            canvas.updateConnection(scenePos)
        }

        // 4. 松开时，判定是否连接成功
        onReleased: {
            canvas.finishConnection()
        }
    }
}
