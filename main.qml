import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Dialogs

// Window {
ApplicationWindow {
    id: root
    width: 640
    height: 480
    visible: true
    title: qsTr("Workflow Editor")

    // ── 工具栏占位 ──
    header: ToolBar{
        RowLayout{
            anchors.fill: parent
            // 软件标题 (最左)
            Label {
                text: "Workflow Editor"
                font.bold: true // 可以加个粗更好看
                Layout.leftMargin: 12
                Layout.rightMargin: 16 // 和按钮拉开一点距离
            }

            // 保存与读取按钮
            Button {
                text: "Save"
                onClicked: saveDialog.open()
            }
            Button {
                text: "Load"
                onClicked: loadDialog.open()
            }

            Button {
                text: "▶ Run"
                // 蓝底白字样式
                palette.button: "#4a9eff"
                palette.buttonText: "#ffffff"
                font.bold: true
                onClicked: CppGraphExecutor.executeGraph()
            }

            // 隐形的弹簧（占满剩下的中间空间）
            Item {
                // id: name
                Layout.fillWidth: true
            }

            // 缩放比例说明（被弹簧挤到最右侧）
            Label{
                id: zoomLabel
                text: Math.round(canvas.scaleFactor * 100) + "%"
                Layout.rightMargin: 12
            }
        }
    }

    // CameraControls{
    //     anchors.centerIn: parent            // 有效
    // }

    // ── 主体三栏布局 ──
    SplitView{
        anchors.fill: parent

        // 左侧面板：节点库
        Rectangle{
            SplitView.preferredWidth: 240
            SplitView.minimumWidth: 180
            color: "#252526"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8

                Label {
                    text: "Node Library"
                    color: "#cccccc"
                    font.bold: true
                }

                // 占位：后续放 ListView/TreeView
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "#2d2d2d"
                    border.color: "#3e3e3e"

                    Label {
                        anchors.centerIn: parent
                        text: "Nodes..."
                        color: "#666666"
                    }
                }
            }
        }

        // 中央画布：核心战场
        Item{
            id: canvas
            SplitView.fillWidth: true

            // ── 画布状态属性 ──
            property real scaleFactor: 1.0

            property real contentX: 0         // 视口左上角对应的 Scene 坐标
            property real contentY: 0

            property string selectedNodeId: ""

            property real selectedNodeX: 0
            property real selectedNodeY: 0

            // 专门用来强制刷新右侧属性面板的“脏标记”
            property int forcePropertyRefresh: 0

            // ── 连线系统状态变量 ──
            property var nodeUIItems: ({})      // 存储所有存在的 Node UI 实例
            property var hoveredPort: null      // 当前鼠标悬浮的端口信息
            property alias sceneItem: sceneContent // 暴露场景给 Port 映射坐标

            property bool isConnecting: false
            property var connectStartPort: null
            property point connectStartPos: Qt.point(0, 0)
            property point connectCurrentPos: Qt.point(0, 0)

            // 连线控制方法
            function startConnection(portData, pos) {
                connectStartPort = portData
                connectStartPos = pos
                connectCurrentPos = pos
                isConnecting = true
            }

            function updateConnection(pos) {
                // 【修复报错】：如果当前没有在连线状态，直接拦截悬浮触发的移动事件
                if (!isConnecting || !connectStartPort) return

                connectCurrentPos = pos

                // 【核心修复】：动态寻找附近的端口，实现磁吸（解决事件遮挡问题）
                var closestPort = null
                var minDist = 25 // 磁吸吸附半径（像素）

                for (var nId in nodeUIItems) {
                    // 不能连自己出发的节点（或者你可以去掉这个限制）
                    if (connectStartPort && nId === connectStartPort.nodeId) continue

                    var nodeItem = nodeUIItems[nId]
                    if (!nodeItem) continue

                    // 检查输入端口
                    for (var i = 0; i < nodeItem.inputs.length; i++) {
                        // 【新增类型校验】：获取目标端口的类型
                        var targetTypeIn = nodeItem.inputs[i].type || "ANY"
                        // 只有类型完全相同，或者是 ANY（通用）类型时，才允许吸附！
                        if (targetTypeIn !== connectStartPort.portType && targetTypeIn !== "ANY" && connectStartPort.portType !== "ANY") {
                            continue
                        }

                        var inPos = nodeItem.getPortScenePos(true, i)
                        var distIn = Math.sqrt(Math.pow(inPos.x - pos.x, 2) + Math.pow(inPos.y - pos.y, 2))
                        if (distIn < minDist) {
                            closestPort = { nodeId: nId, isInput: true, portIndex: i }
                            minDist = distIn // 找最近的
                        }
                    }

                    // 检查输出端口
                    for (var j = 0; j < nodeItem.outputs.length; j++) {
                        // 【新增类型校验】
                        var targetTypeOut = nodeItem.outputs[j].type || "ANY"
                        if (targetTypeOut !== connectStartPort.portType && targetTypeOut !== "ANY" && connectStartPort.portType !== "ANY") {
                            continue
                        }

                        var outPos = nodeItem.getPortScenePos(false, j)
                        var distOut = Math.sqrt(Math.pow(outPos.x - pos.x, 2) + Math.pow(outPos.y - pos.y, 2))
                        if (distOut < minDist) {
                            closestPort = { nodeId: nId, isInput: false, portIndex: j }
                            minDist = distOut
                        }
                    }
                }

                hoveredPort = closestPort // 全局状态更新为被吸附的端口
            }

            function finishConnection() {
                isConnecting = false

                // 如果松开时被磁吸到了一个合法端口
                if (hoveredPort && connectStartPort && hoveredPort.nodeId !== connectStartPort.nodeId) {
                    // 必须是一进一出
                    if (hoveredPort.isInput !== connectStartPort.isInput) {
                        var fromPort = connectStartPort.isInput ? hoveredPort : connectStartPort
                        var toPort = connectStartPort.isInput ? connectStartPort : hoveredPort

                        // 发送给 C++ Model 建立真实数据连接
                        CppConnectionModel.addConnection(fromPort.nodeId, fromPort.portIndex, toPort.nodeId, toPort.portIndex)
                    }
                }

                connectStartPort = null
                hoveredPort = null
            }


            property int nodeIdCounter: 4   // 已有 3 个测试节点，从 4 开始

            // 【架构升级】：不再硬编码，直接从 C++ 动态获取
            property var nodeTypes: CppConfigManager.getNodeTypes()

            // 【新增】：提供给连线系统获取颜色的全局方法
            function getPortColor(portType) {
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


            // 坐标转换函数：View → Scene
            // 1. viewToScene 修正
            function viewToScene(vx, vy) {
                return Qt.point(
                    vx / scaleFactor + contentX,   // 原来是 (vx + contentX) / scaleFactor
                    vy / scaleFactor + contentY
                )
            }

            // 2. sceneToView 修正
            function sceneToView(sx, sy) {
                return Qt.point(
                    (sx - contentX) * scaleFactor, // 原来是 sx * scaleFactor - contentX
                    (sy - contentY) * scaleFactor
                )
            }

            // 3. zoomAt 修正
            function zoomAt(viewX, viewY, newScale) {
                var scenePosBefore = viewToScene(viewX, viewY)
                scaleFactor = Math.max(0.1, Math.min(5.0, newScale))
                contentX = scenePosBefore.x - viewX / scaleFactor   // 原来是 scenePosBefore.x * scaleFactor - viewX
                contentY = scenePosBefore.y - viewY / scaleFactor
                updateStatus()
            }

            function updateStatus(){
                statusLabel.text = "Scale:" + Math.round(scaleFactor * 100) + "% |" +
                        "Offset: (" + Math.round(contentX) + ", " + Math.round(contentY) + ")"
            }

            // ── ComfyUI 风格的原生级联菜单 ──
            Menu {
                id: canvasContextMenu
                width: 160
                background: Rectangle { color: "#2d2d2d"; border.color: "#404040"; radius: 4 }

                property point clickScenePos: Qt.point(0, 0)

                // 第一层：“添加节点”主项（自带向右展开箭头）
                Menu {
                    id: addNodeSubMenu
                    title: "添加节点 (Add Node)"
                    width: 160
                    background: Rectangle { color: "#2d2d2d"; border.color: "#404040"; radius: 4 }
                }
            }

            // 利用 JS 极速动态构建菜单层级树
            Component.onCompleted: {
                updateStatus()

                // 遍历 nodeTypes 数组组装层级
                for (var i = 0; i < nodeTypes.length; i++) {
                    let catData = nodeTypes[i]

                    // 1. 实例化分类子菜单
                    var catMenu = categoryMenuComponent.createObject(addNodeSubMenu, {
                        "categoryName": catData.category
                    })

                    // 2. 遍历该分类下的具体节点类型
                    for (var j = 0; j < catData.types.length; j++) {
                        let tDef = catData.types[j]

                        // 3. 实例化具体节点项
                        // 【终极修复】：将初始挂载点从 catMenu 改为百分百在场景中的 canvas，彻底规避悬空警告！
                        var item = nodeItemComponent.createObject(canvas, {
                            "typeDef": tDef
                        })

                        // 4. 移交给 Menu 内部容器接管（Qt 内部会自动将其从 canvas 移入菜单图层）
                        catMenu.addItem(item)
                    }

                    // 5. 将构建好的分类菜单插入到“添加节点”主菜单下
                    addNodeSubMenu.insertMenu(i, catMenu)
                }
            }


            // 右键菜单
            // NodeMenu {
            //     id: nodeMenu
            //     parent: canvas   // 挂载到 canvas 上
            // }

            // Connections {
            //     target: nodeMenu
            //     function onNodeTypeSelected(typeDef, scenePos) {
            //         canvas.createNode(typeDef, scenePos)
            //     }
            // }

            // NodeMenu {
            //     id: nodeMenu
            //     parent: canvas
            //     onNodeSelected: function(typeDef, scenePos) {
            //         canvas.createNode(typeDef, scenePos)
            //     }
            // }

            NodeMenu {
                id: nodeMenu
                parent: canvas

                onNodeSelected: (typeDef, scenePos) => {
                    console.log("Signal received:", typeDef ? typeDef.id : "null", scenePos)
                    canvas.createNode(typeDef, scenePos)
                }
            }

            // 【修改】纯粹的数据写入
            function createNode(typeDef, scenePos) {
                var newNodeId = "node_" + canvas.nodeIdCounter++

                var newNodeData = {
                    nodeId: newNodeId,
                    nodeType: typeDef.id,
                    title: typeDef.title,
                    x: scenePos.x,
                    y: scenePos.y,
                    inputs: typeDef.inputs || [],
                    outputs: typeDef.outputs || [],
                    params: typeDef.params || [],
                    selected: false
                }

                // 写入 C++ 后端
                CppNodeModel.addNode(newNodeData)

                // 统一更新状态
                canvas.selectedNodeId = newNodeId
                canvas.selectedNodeX = scenePos.x
                canvas.selectedNodeY = scenePos.y
            }


            // ── 1. 网格背景层 ──
            Canvas {
                id: gridCanvas
                anchors.fill: parent

                // z: 0

                // 视觉上网格间距固定为 20 像素，线条20，点的话是20-60
                property real visualGridSize: 40

                // visible: false

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = "#3e3e3e"
                    ctx.lineWidth = 1

                    // Scene 坐标下的网格间距
                    var sceneGridSize = visualGridSize / canvas.scaleFactor

                    var topLeft = canvas.viewToScene(0, 0)
                    var bottomRight = canvas.viewToScene(width, height)

                    var startX = Math.floor(topLeft.x / sceneGridSize) * sceneGridSize
                    var startY = Math.floor(topLeft.y / sceneGridSize) * sceneGridSize
                    var endX = Math.ceil(bottomRight.x / sceneGridSize) * sceneGridSize
                    var endY = Math.ceil(bottomRight.y / sceneGridSize) * sceneGridSize

                    // ctx.beginPath()

                    // // 竖线
                    // for (var x = startX; x <= endX; x += sceneGridSize) {
                    //     var vx = canvas.sceneToView(x, 0).x
                    //     ctx.moveTo(vx, 0)
                    //     ctx.lineTo(vx, height)
                    // }

                    // // 横线
                    // for (var y = startY; y <= endY; y += sceneGridSize) {
                    //     var vy = canvas.sceneToView(0, y).y
                    //     ctx.moveTo(0, vy)
                    //     ctx.lineTo(width, vy)
                    // }

                    // ctx.stroke()            // 画线才要

                    // 绘制网格点
                    for(var x=startX; x<endX; x+=sceneGridSize){
                        for(var y=startY; y<endY; y+=sceneGridSize){
                            var viewPos = canvas.sceneToView(x, y)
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

            // ── 3. 全局交互捕获层（z 最高，覆盖所有内容）──
            MouseArea {
                id: globalMouseArea
                anchors.fill: parent

                // z: 2

                acceptedButtons: Qt.LeftButton | Qt.RightButton

                // 让事件能穿透到下层（当不处理时）
                propagateComposedEvents: true

                // ── 平移画布（中键或空格+左键，这里先用左键空白处）──
                property bool isPanning: false
                property real panStartX: 0
                property real panStartY: 0
                property real panContentStartX: 0
                property real panContentStartY: 0

                // 新增：判断是否在节点上点击
                property bool clickedOnNode: false

                onPressed: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        // 【优化】：能进到这里，说明事件没有被 Node 拦截，绝对是点在了空白处！
                        // 直接启动平移，不需要任何遍历计算！
                        isPanning = true
                        panStartX = mouse.x
                        panStartY = mouse.y
                        panContentStartX = canvas.contentX
                        panContentStartY = canvas.contentY

                        canvas.selectedNodeId = "" // 取消选中节点
                        mouse.accepted = true

                    } else if (mouse.button === Qt.RightButton) {
                        // var scenePos = canvas.viewToScene(mouse.x, mouse.y)
                        // nodeMenu.popupAt(mouse.x, mouse.y, scenePos, canvas.nodeTypes)
                        // mouse.accepted = true
                        // 【修改】：计算好生成坐标，并弹出原生的层级级联菜单
                        canvasContextMenu.clickScenePos = canvas.viewToScene(mouse.x, mouse.y)
                        canvasContextMenu.popup()
                        mouse.accepted = true
                    }
                }

                // 4. 平移逻辑修正（onPositionChanged 里）
                onPositionChanged: (mouse) => {
                   if (isPanning) {
                        var dx = mouse.x - panStartX
                        var dy = mouse.y - panStartY
                        canvas.contentX = panContentStartX - dx / canvas.scaleFactor   // 加上 / scaleFactor
                        canvas.contentY = panContentStartY - dy / canvas.scaleFactor
                        canvas.updateStatus()
                        mouse.accepted = true
                    } else {
                       　mouse.accepted = false
                    }
                }

                onReleased: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        isPanning = false
                        mouse.accepted = false
                    }
                }
                // ── 滚轮缩放 ──
                onWheel: (wheel) => {
                    var zoomFactor = 1.1
                    if (wheel.angleDelta.y < 0) {
                        zoomFactor = 1.0 / zoomFactor
                    }
                    canvas.zoomAt(wheel.x, wheel.y, canvas.scaleFactor * zoomFactor)
                    wheel.accepted = true
                    // gridCanvas.requestPaint()
                }
            }

            // ── 2. 场景内容层 (z: 1) ──
            Item {
                id: sceneContent
                x: -canvas.contentX * canvas.scaleFactor
                y: -canvas.contentY * canvas.scaleFactor
                scale: canvas.scaleFactor
                transformOrigin: Item.TopLeft

                // 允许内容无限大
                width: childrenRect.width + 10000
                height: childrenRect.height + 10000

                // 【新增】：1. 正在拖拽的虚拟连线
                ConnectionCurve {
                    visible: canvas.isConnecting
                    startPos: canvas.connectStartPos
                    endPos: canvas.connectCurrentPos
                    isActive: true
                    // 【修改】：跟随拖出端口的颜色
                    lineColor: canvas.connectStartPort ? canvas.getPortColor(canvas.connectStartPort.portType) : "#ffffff"
                }

                // 【新增】：2. 已建立的真实连线列表
                Repeater {
                    model: CppConnectionModel
                    delegate: ConnectionCurve {
                        property var fromNode: canvas.nodeUIItems[model.fromNodeId]
                        property var toNode: canvas.nodeUIItems[model.toNodeId]

                        // 【新增】：判断关联的节点是否被选中
                        property bool isNodeSelected: canvas.selectedNodeId === model.fromNodeId || canvas.selectedNodeId === model.toNodeId

                        // 【新增】：获取源端口的类型
                        property string portType: fromNode && fromNode.outputs[model.fromPortIndex] ? (fromNode.outputs[model.fromPortIndex].type || "ANY") : "ANY"

                        // 【修改】：选中时亮白色，否则跟随端口颜色
                        lineColor: isNodeSelected ? "#ffffff" : canvas.getPortColor(portType)

                        // 连线的粗细也可以在选中时稍微加粗一点
                        isActive: isNodeSelected

                        // 动态坐标绑定魔法：故意读取 fromNode.x/y，让节点的任何移动都能瞬间触发连线重绘！
                        startPos: {
                            if (fromNode) {
                                var _trigger = fromNode.x + fromNode.y
                                return fromNode.getPortScenePos(false, model.fromPortIndex)
                            }
                            return Qt.point(0, 0)
                        }

                        endPos: {
                            if (toNode) {
                                var _trigger = toNode.x + toNode.y
                                return toNode.getPortScenePos(true, model.toPortIndex)
                            }
                            return Qt.point(0, 0)
                        }
                    }
                }

                Repeater {
                    // 【修改】：直接绑定 C++ 注入的对象
                    model: CppNodeModel

                    delegate: Node {
                        nodeId: model.nodeId
                        nodeType: model.nodeType
                        title: model.title
                        x: model.x
                        y: model.y
                        inputs: model.inputs
                        outputs: model.outputs
                        params: model.params

                        selected: canvas.selectedNodeId === model.nodeId

                        onNodeClicked: (id) => {
                            canvas.selectedNodeId = id
                            canvas.selectedNodeX = x
                            canvas.selectedNodeY = y
                        }

                        onNodeDragged: (newX, newY) => {
                            // 【修改】：一句话调用 C++ 接口，抛弃 JS for 循环
                            CppNodeModel.moveNode(nodeId, newX, newY)

                            if (canvas.selectedNodeId === nodeId) {
                                canvas.selectedNodeX = newX
                                canvas.selectedNodeY = newY
                            }
                        }
                    }
                }
            }

            // --- 菜单模板组件 ---

            // 分类菜单模板（带箭头的子菜单）
            Component {
                id: categoryMenuComponent
                Menu {
                    property string categoryName: ""
                    title: categoryName
                    width: 180
                    background: Rectangle { color: "#2d2d2d"; border.color: "#404040"; radius: 4 }
                }
            }

            // 具体节点项模板
            Component {
                id: nodeItemComponent
                MenuItem {
                    property var typeDef: null
                    text: typeDef ? typeDef.title : ""
                    implicitHeight: 28

                    contentItem: Text {
                        text: parent.text
                        color: parent.hovered ? "#ffffff" : "#cccccc"
                        font.pixelSize: 12
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 10
                    }

                    background: Rectangle {
                        color: parent.hovered ? "#4a9eff" : "transparent"
                        radius: 2
                        anchors.fill: parent
                        anchors.margins: 2
                    }

                    onTriggered: {
                        canvas.createNode(typeDef, canvasContextMenu.clickScenePos)
                    }
                }
            }

        }


        // 右侧面板替换为动态属性面板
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

                // 动态内容
                Loader {
                    id: propertyLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    sourceComponent: canvas.selectedNodeId === "" ? emptyPanelComponent : nodePropertyPanelComponent

                }
            }
        }

        // 空面板组件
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

        // 节点属性面板组件
        Component {
            id: nodePropertyPanelComponent
            Rectangle {
                // 【修改】从数据池中获取当前选中的数据，而不是拿 UI 节点
                // 【修改】增加 CppNodeModel 的判空安全锁，防止组件销毁或应用退出时报错
                // 【关键修复 3】：在判断条件里强行加入 canvas.forcePropertyRefresh >= 0
                // QML的魔法机制：只要这个语句里包含了这个变量，当这个变量改变时，整句代码就会被强制重新执行一次！
                property var nodeData: (canvas.selectedNodeId !== "" && typeof CppNodeModel !== "undefined" && CppNodeModel && canvas.forcePropertyRefresh >= 0)
                                       ? CppNodeModel.getNode(canvas.selectedNodeId)
                                       : null

                color: "#2d2d2d"
                border.color: "#3e3e3e"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    // 节点标题
                    Label {
                        // text: parent.parent.nodeData ? parent.parent.nodeData.title : ""
                        text: nodeData ? nodeData.title : ""   // 改为 nodeData
                        color: "#ffffff"
                        font.bold: true
                        font.pixelSize: 14
                    }

                    // 节点类型
                    Label {
                        // text: "Type: " + (parent.parent.nodeData ? parent.parent.nodeData.nodeType : "")
                        text: "Type: " + (nodeData ? nodeData.nodeType : "")   // 改为
                        color: "#aaaaaa"
                        font.pixelSize: 11
                    }

                    // 坐标
                    Label {
                        // text: "Position: (" + Math.round(parent.parent.nodeData ? parent.parent.nodeData.x : 0) + ", " + Math.round(parent.parent.nodeData ? parent.parent.nodeData.y : 0) + ")"
                        // text: "Position: (" + Math.round(nodeData ? nodeData.x : 0) + ", " + Math.round(nodeData ? nodeData.y : 0) + ")"   // 改为 nodeData
                        text: "Position: (" + Math.round(canvas.selectedNodeX) + ", " + Math.round(canvas.selectedNodeY) + ")"
                        color: "#aaaaaa"
                        font.pixelSize: 11
                    }

                    // 分隔线
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: "#3e3e3e"
                    }

                    // 参数列表（只读）
                    Label {
                        text: "Parameters"
                        color: "#cccccc"
                        font.bold: true
                        font.pixelSize: 12
                    }

                    // 参数列表
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        model: nodeData ? nodeData.params : []   // 改为 nodeData

                        delegate: RowLayout {
                            width: parent.width
                            spacing: 8

                            Label {
                                text: modelData.name + ":"
                                color: "#aaaaaa"
                                font.pixelSize: 11
                                Layout.minimumWidth: 60
                            }

                            Label {
                                text: {
                                    if (modelData.type === "ENUM" && modelData.options) {
                                        return modelData.options[modelData.value] || modelData.value
                                    }
                                    return modelData.value
                                }
                                color: "#cccccc"
                                font.pixelSize: 11
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                            }
                        }
                        ScrollBar.vertical: ScrollBar {}
                    }
                }
            }
        }
    }

    // ── JSON 保存与读取对话框 ──
    FileDialog {
        id: saveDialog
        title: "Save Workflow"
        fileMode: FileDialog.SaveFile
        nameFilters: ["JSON Files (*.json)"]
        defaultSuffix: "json"
        onAccepted: {
            if (CppWorkflowManager.saveWorkflow(selectedFile)) {
                statusLabel.text = "Saved successfully: " + selectedFile
            }
        }
    }

    FileDialog {
        id: loadDialog
        title: "Load Workflow"
        fileMode: FileDialog.OpenFile
        nameFilters: ["JSON Files (*.json)"]
        onAccepted: {
            var maxNodeId = CppWorkflowManager.loadWorkflow(selectedFile)
            if (maxNodeId >= 0) {
                // 1. 同步计数器，防止新增节点时 ID 重复
                canvas.nodeIdCounter = maxNodeId + 1
                // 2. 清理选中状态
                canvas.selectedNodeId = ""
                // 3. 强制刷新属性面板
                canvas.forcePropertyRefresh++

                statusLabel.text = "Loaded successfully!"
            }
        }
    }

    // 监听 C++ 执行引擎的信号
    Connections {
        target: CppGraphExecutor
        function onExecutionError(errorMsg) {
            errorDialog.text = errorMsg
            errorDialog.open()
        }
        function onExecutionFinished(order) {
            statusLabel.text = "Executed successfully! Nodes run: " + order.length
        }
    }

    // 死循环报错弹窗 (修复 implicitWidth 死循环版)
    Dialog {
        id: errorDialog
        title: "Execution Error"
        standardButtons: Dialog.Ok
        anchors.centerIn: parent
        width: 360  // 【关键修复 1】：显式指定绝对宽度，切断隐式宽高的死循环计算
        modal: true

        property alias text: errorLabel.text

        Label {
            id: errorLabel
            width: parent.width // 【关键修复 2】：绑定父级宽度
            wrapMode: Text.Wrap // 【关键修复 3】：开启长文本自动换行
            color: "#ff6b6b"
            font.bold: true
        }
    }

    // ── 状态栏占位 ──
    footer: Label{
        id:statusLabel
        text:"Ready"
        leftPadding: 12
        bottomPadding: 4
    }
}
