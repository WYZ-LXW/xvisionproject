import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

Rectangle {
    id: root

    z: selected ? 1 : 0

    property string nodeId: ""
    property string nodeType: ""
    property string title: "Node"
    property var inputs: []
    property var outputs: []
    property var params: []
    property bool selected: false

    signal nodeClicked(string nodeId)
    signal nodeDragged(real newX, real newY)

    // 【布局核心机制】抛弃手动计算！利用 Layout 的隐式宽高自适应
    // 基础最小宽度180，最大宽度由内部内容自然撑开
    width: Math.max(180, mainLayout.implicitWidth)
    height: mainLayout.implicitHeight

    radius: 6
    antialiasing: true // 【新增】：确保节点圆角在放大时极其平滑
    color: "#1e1e1e"
    border.color: selected ? "#4a9eff" : "#3e3e3e"
    border.width: selected ? 2 : 1

    // 选中时的发光背景
    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        color: "transparent"
        radius: parent.radius + 2
        border.color: selected ? "#4a9eff" : "transparent"
        border.width: 2
        opacity: 0.2
        z: -1
    }

    // ========== 拖拽交互 ==========
    MouseArea {
        id: dragArea
        anchors.fill: parent
        // 【修改 1】：同时接收左键和右键，防止右键穿透到画布底板
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        property real dragStartSceneX: 0
        property real dragStartSceneY: 0
        property real dragStartNodeX: 0
        property real dragStartNodeY: 0

        // 【新增】：节点专属右键菜单
        Menu {
            id: nodeContextMenu
            width: 140
            background: Rectangle {
                color: "#2d2d2d"
                border.color: "#404040"
                radius: 4
            }

            MenuItem {
                text: "删除节点 (Delete)"
                implicitHeight: 28
                contentItem: Text {
                    text: parent.text
                    color: parent.hovered ? "#ff6b6b" : "#cccccc" // 悬浮时变红警告
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 10
                }
                background: Rectangle {
                    color: parent.hovered ? "#3e1e1e" : "transparent"
                    radius: 2
                    anchors.fill: parent
                    anchors.margins: 2
                }

                onTriggered: {
                    // 1. 优先访问外部上下文清理 UI 状态（必须在实例存活、上下文完整时操作）
                    if (typeof canvas !== "undefined" && canvas && canvas.selectedNodeId === root.nodeId) {
                        canvas.selectedNodeId = ""
                    }

                    // 2. 从连线池中清空所有关联线条
                    CppConnectionModel.removeConnectionsByNode(root.nodeId)

                    // 3. 最后安全销毁节点本身数据
                    // （注：此行调用后当前 QML 组件会立即被引擎撕裂销毁，切勿在此行之后再写任何代码）
                    CppNodeModel.removeNode(root.nodeId)
                }
            }
        }

        onPressed: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                dragStartSceneX = root.x + mouse.x
                dragStartSceneY = root.y + mouse.y
                dragStartNodeX = root.x
                dragStartNodeY = root.y

                root.nodeClicked(root.nodeId)
                mouse.accepted = true
            } else if (mouse.button === Qt.RightButton) {
                // 【修改 2】：右键点击时弹出节点操作菜单
                root.nodeClicked(root.nodeId) // 顺便选中它
                nodeContextMenu.popup()
                mouse.accepted = true
            }
        }

        onPositionChanged: (mouse) => {
            var sceneX = root.x + mouse.x
            var sceneY = root.y + mouse.y
            var totalDragDistance = Math.sqrt(Math.pow(sceneX - dragStartSceneX, 2) + Math.pow(sceneY - dragStartSceneY, 2))

            if (totalDragDistance > 3) {
                var dx = sceneX - dragStartSceneX
                var dy = sceneY - dragStartSceneY

                // 【修改点】：直接在这里更新自身 UI 坐标，保证丝滑
                root.x = dragStartNodeX + dx
                root.y = dragStartNodeY + dy

                // 将新坐标发给外界更新后台数据
                root.nodeDragged(root.x, root.y)
            }
            mouse.accepted = true
        }
    }



    // ========== 主体垂直布局 ==========
    ColumnLayout {
        id: mainLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 0 // 区域间距自己控制

        // 1. 标题栏
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: {
                if (nodeType.startsWith("Load")) return "#2d5a3d"
                if (nodeType.startsWith("Save")) return "#5a2d2d"
                if (nodeType.includes("Sampler")) return "#3d2d5a"
                return "#2d2d2d"
            }
            // 顶层圆角，底部直角
            radius: root.radius
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: parent.radius
                color: parent.color
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: title
                color: "#cccccc"
                font.pixelSize: 12
                font.bold: true
            }
        }

        // 2. 端口区域 (输入输出在一行两端对齐)
        Item {
            Layout.fillWidth: true
            // 高度由左右两列中较高的那个决定
            Layout.preferredHeight: Math.max(inputsCol.implicitHeight, outputsCol.implicitHeight) + 8
            Layout.topMargin: 4
            visible: inputs.length > 0 || outputs.length > 0

            // 左侧输入列
            Column {
                id: inputsCol
                anchors.left: parent.left
                anchors.leftMargin: -6   // 【修复】：把 -6 移到 Column 身上，让整个列向外凸
                anchors.top: parent.top
                spacing: 6

                Repeater {
                    model: inputs
                    Port {
                        nodeId: root.nodeId
                        portIndex: index

                        isInput: true
                        portName: modelData.name || ""
                        portType: modelData.type || "ANY"
                    }
                }
            }

            // 右侧输出列
            Column {
                id: outputsCol
                anchors.right: parent.right
                anchors.rightMargin: -6  // 【修复】：同理，让整个输出列向右凸出
                anchors.top: parent.top
                spacing: 6

                Repeater {
                    model: outputs
                    Port {
                        nodeId: root.nodeId
                        portIndex: index

                        isInput: false
                        portName: modelData.name || ""
                        portType: modelData.type || "ANY"
                    }
                }
            }
        }

        // 3. 参数调节区域 (纯垂直排布)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 8
            spacing: 6
            visible: params.length > 0

            // 分割线
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: "#3e3e3e"
                visible: inputs.length > 0 || outputs.length > 0
            }

            Repeater {
                model: params
                delegate: ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    property var param: modelData

                    // 参数名
                    Label {
                        text: param.name || ""
                        color: "#aaaaaa"
                        font.pixelSize: 11
                        Layout.fillWidth: true
                    }

                    // 控件加载器
                    Loader {
                        id: controlLoader
                        Layout.fillWidth: true
                        Layout.preferredHeight: item ? item.implicitHeight : 24

                        sourceComponent: {
                            if (!param) return null
                            switch(param.type) {
                                case "INT": return intSpinComponent
                                case "FLOAT": return floatFieldComponent
                                case "STRING": return stringFieldComponent
                                case "BOOLEAN": return checkBoxComponent
                                case "ENUM": return comboBoxComponent
                                case "FILE_SELECTOR": return fileSelectorComponent
                                default: return stringFieldComponent
                            }
                        }

                        // 只负责初始赋值
                        onLoaded: {
                            if (item && param) {
                                if (param.value !== undefined && item.hasOwnProperty("paramValue")) {
                                    item.paramValue = param.value
                                }
                                if (param.min !== undefined && item.hasOwnProperty("minValue")) item.minValue = param.min
                                if (param.max !== undefined && item.hasOwnProperty("maxValue")) item.maxValue = param.max
                                if (param.options !== undefined && item.hasOwnProperty("options")) item.options = param.options
                            }
                        }
                    }

                    // 【核心修复】：用最正统的 Connections 监听 Loader 内部组件的 paramValueChanged 信号
                    Connections {
                        target: controlLoader.item
                        // QML 会自动为 paramValue 属性生成 onParamValueChanged 信号槽
                        function onParamValueChanged() {
                            if (param && controlLoader.item) {
                                // 【关键修复 1】：增加对比判断！如果 UI 里的值和 Model 里的值一样，说明是初始化或者无意义改变，直接拦截，打破死循环！
                                if (controlLoader.item.paramValue !== param.value) {
                                    root.updateParamData(param.name, controlLoader.item.paramValue)
                                }
                            }
                        }
                    }
                }
            }
        }

        // 【新增】：4. 算子视觉处理预览画框
        Rectangle {
            id: previewContainer
            Layout.fillWidth: true
            Layout.preferredHeight: previewImg.status === Image.Ready ? Math.min(300, previewImg.implicitHeight) : 0
            Layout.margins: 8
            color: "#121212"
            radius: 4
            clip: true
            visible: previewImg.status === Image.Ready

            Image {
                id: previewImg
                anchors.centerIn: parent
                // 【修改点 2】：利用宽度自适应，且开启平滑缩放
                width: parent.width
                height: parent.height
                fillMode: Image.PreserveAspectFit
                smooth: true
                cache: false        // 极其关键：禁用 QML 本地缓存，确保每次请求都重新拉取最新内存数据！
            }

            // 监听后台发来的特定刷新指令
            Connections {
                target: CppGraphExecutor
                function onNodePreviewUpdated(updatedNodeId) {
                    if (updatedNodeId === root.nodeId) {
                        // 技巧：利用加时间戳后缀强制穿透浏览器级别的 URL 缓存
                        previewImg.source = "image://workflow/" + root.nodeId + "?t=" + Date.now()
                    }
                }
            }
        }

        // 底部留白
        Item { Layout.preferredHeight: 4 }
    }


    // ========== 参数控件组件库 (双向绑定优化版) ==========

    Component {
        id: intSpinComponent
        SpinBox {
            property int paramValue: 0
            property int minValue: 0
            property int maxValue: 999999

            value: paramValue
            from: minValue
            to: maxValue
            editable: true

            contentItem: TextInput {
                text: parent.textFromValue(parent.value, parent.locale)
                color: "#cccccc"
                font.pixelSize: 11
                horizontalAlignment: Qt.AlignHCenter
                verticalAlignment: Qt.AlignVCenter
                readOnly: !parent.editable
                validator: parent.validator
                selectByMouse: true
            }
            background: Rectangle { color: "#2d2d2d"; border.color: "#555555"; radius: 2 }

            // 【关键】：用户手动修改数值后，更新自定义属性，触发信号
            onValueModified: {
                paramValue = value
            }
        }
    }

    Component {
        id: floatFieldComponent
        TextField {
            property double paramValue: 0.0

            text: paramValue.toFixed(2)
            color: "#cccccc"
            font.pixelSize: 11
            background: Rectangle {
                color: "#2d2d2d"
                border.color: parent.focus ? "#4a9eff" : "#555555"
                radius: 2
            }
            selectByMouse: true

            // 【关键】：输入框失去焦点或按回车时，解析浮点数并回传
            onEditingFinished: {
                var val = parseFloat(text)
                if (!isNaN(val)) {
                    paramValue = val
                } else {
                    text = paramValue.toFixed(2) // 恢复原值
                }
            }
        }
    }

    Component {
        id: stringFieldComponent
        Rectangle {
            property string paramValue: ""

            implicitHeight: 24
            color: "#2d2d2d"
            border.color: focusScope.activeFocus ? "#4a9eff" : "#555555"
            radius: 2

            // 【关键修复 3】：开启越界裁剪，长文本到达边框时自动整齐截断，且支持框内拖拽滚动
            clip: true

            FocusScope {
                id: focusScope
                anchors.fill: parent
                TextInput {
                    anchors.fill: parent
                    anchors.margins: 4
                    text: parent.parent.paramValue
                    color: "#cccccc"
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                    selectByMouse: true

                    // 【关键】：输入框失去焦点或按回车时回传
                    onEditingFinished: {
                        parent.parent.paramValue = text
                        focusScope.focus = false
                    }
                }
            }
        }
    }

    Component {
        id: checkBoxComponent
        CheckBox {
            property bool paramValue: false

            checked: paramValue
            text: checked ? "True" : "False"

            contentItem: Text {
                text: parent.text
                font.pixelSize: 11
                color: "#cccccc"
                verticalAlignment: Text.AlignVCenter
                leftPadding: parent.indicator.width + parent.spacing
            }

            // 【关键】：用户点击复选框时回传
            onToggled: {
                paramValue = checked
            }
        }
    }

    Component {
        id: comboBoxComponent
        ComboBox {
            property int paramValue: 0
            property var options: []

            model: options
            currentIndex: paramValue

            contentItem: Text {
                text: parent.displayText
                color: "#cccccc"
                font.pixelSize: 11
                verticalAlignment: Text.AlignVCenter
                leftPadding: 8
            }
            background: Rectangle {
                color: "#2d2d2d"
                border.color: parent.down ? "#4a9eff" : "#555555"
                radius: 2
            }

            // 【关键】：用户下拉选择后回传索引
            onActivated: (index) => {
                paramValue = index
            }
        }
    }

    // 【新增高级控件】：ComfyUI 风格独立本地文件浏览与上传选择器
    Component {
        id: fileSelectorComponent

        RowLayout {
            id: fileRow
            spacing: 4

            property string paramValue: ""

            // 内部存储纯净的目标绝对路径
            property string cleanPath: paramValue

            // 1. 左侧：美观的紧凑短文件名显示框（防止超长路径刷屏）
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                color: "#1e1e1e"
                border.color: "#404040"
                radius: 2
                clip: true

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    // 智能提取文件名末尾部分展示
                    text: fileRow.cleanPath !== "" ? fileRow.cleanPath.substring(fileRow.cleanPath.lastIndexOf("/") + 1) : "未选择图片..."
                    color: fileRow.cleanPath !== "" ? "#4a9eff" : "#666666"
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideLeft // 超长时左侧省略号显示
                }
            }

            // 2. 右侧：精致的浏览按钮
            Button {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 24
                text: "📁"
                font.pixelSize: 12

                background: Rectangle {
                    color: parent.hovered ? "#4a9eff" : "#2d2d2d"
                    border.color: parent.down ? "#ffffff" : "#555555"
                    radius: 2
                }

                contentItem: Text {
                    text: parent.text
                    color: parent.hovered ? "#ffffff" : "#cccccc"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: {
                    // 动态创建并打开独立的文件选择弹窗，避免生命周期内存泄漏
                    var dialog = fileDialogComponent.createObject(root)
                    dialog.open()
                }
            }

            // 3. 动态附属组件载体：文件选择器弹窗模板
            Component {
                id: fileDialogComponent
                FileDialog {
                    title: "选择输入图像 (Select Input Image)"
                    fileMode: FileDialog.OpenFile
                    nameFilters: ["图像文件 (*.png *.jpg *.jpeg *.bmp *.webp)", "所有文件 (*)"]

                    onAccepted: {
                        // 极其关键的跨平台路径清洗逻辑：剥离 QML 原生带有的 "file:///" 协议头
                        var path = selectedFile.toString()
                        if (path.startsWith("file:///")) {
                            // Windows 系统保留盘符，类 Unix 系统保留根斜杠
                            path = path.length > 9 && path.charAt(9) === ':' ? path.substring(8) : path.substring(7)
                        }

                        // 写入属性触发上层监听，瞬间打通 C++ 模型保存与下层画框的零拷贝重绘！
                        fileRow.paramValue = path
                        fileRow.cleanPath = path

                        // 用完即焚，保证底座轻量
                        destroy()
                    }
                    onRejected: destroy()
                }
            }

            // 监听底层同步初始值
            onParamValueChanged: {
                cleanPath = paramValue
            }
        }
    }

    // 【核心机制】：向画布注册自己的 UI 实例，供连线追踪坐标
    Component.onCompleted: {
        var items = canvas.nodeUIItems
        items[nodeId] = root
        canvas.nodeUIItems = items
    }

    Component.onDestruction: {
        // 加上 typeof 判空锁，确保在应用完全退出时即使 canvas 先被销毁也不会报错
        if (typeof canvas !== "undefined" && canvas) {
            var items = canvas.nodeUIItems
            delete items[nodeId]
            canvas.nodeUIItems = items
        }
    }

    // 提供给连线系统查询端口绝对坐标的方法
    function getPortScenePos(isInput, index) {
        var col = isInput ? inputsCol : outputsCol
        if (index < 0 || index >= col.children.length) return Qt.point(x, y)

        var portItem = col.children[index]
        // 映射端口圆点的中心到整个场景 (root.parent 是 sceneContent)
        var dotCenterX = isInput ? 6 : portItem.width - 6
        var dotCenterY = portItem.height / 2
        return portItem.mapToItem(root.parent, dotCenterX, dotCenterY)
    }

    // 【新增】：在 Node.qml 根部增加更新函数
    function updateParamData(pName, pValue) {
        CppNodeModel.updateNodeParam(root.nodeId, pName, pValue);

        // 【关键修复 2】：每次成功修改 C++ 数据后，拨动一下画布上的刷新开关
        if (typeof canvas !== "undefined") {
            canvas.forcePropertyRefresh++;
        }
    }
}



