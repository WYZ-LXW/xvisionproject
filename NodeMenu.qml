import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: popup
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

    // property var onNodeSelected: null   // 新增：回调属性


    // 输入参数
    property var nodeTypes: []           // 节点类型数据
    property var spawnScenePos: Qt.point(0, 0)  // 节点生成位置（Scene 坐标）

    property string contextType: "canvas" // canvas / node / port
    property string targetNodeId: ""     // 节点右键时用

    // 输出信号
    // signal nodeTypeSelected(var typeDef, var scenePos)   // 选择节点类型
    signal deleteNode(string nodeId)                     // 删除节点
    signal duplicateNode(string nodeId)                  // 复制节点

    signal nodeSelected(var typeDef, var scenePos)

    // 菜单尺寸
    width: 260
    height: Math.min(400, listView.contentHeight + searchField.height + 20)

    background: Rectangle {
        color: "#2d2d2d"
        border.color: "#404040"
        radius: 6
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // 搜索框
        TextField {
            id: searchField
            Layout.fillWidth: true
            Layout.margins: 8
            placeholderText: "搜索节点..."
            color: "white"
            font.pixelSize: 12
            background: Rectangle {
                color: "#1e1e1e"
                radius: 4
                border.color: parent.focus ? "#4a9eff" : "#404040"
            }
            onTextChanged: filterModel.updateFilter(text)
            onAccepted: {
                if (listView.count > 0) {
                    listView.currentIndex = 0
                    listView.currentItem.trigger()
                }
            }
            Keys.onDownPressed: listView.incrementCurrentIndex()
            Keys.onUpPressed: listView.decrementCurrentIndex()
        }

        // 节点列表
        ListView {
            id: listView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: filterModel
            currentIndex: -1

            // 分类头
            section.property: "category"
            section.delegate: Rectangle {
                width: parent.width
                height: 24
                color: "#2d2d2d"
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: section
                    color: "#888888"
                    font.pixelSize: 10
                    font.bold: true
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: "#3e3e3e"
                }
            }

            // 节点项
            delegate: Rectangle {
                id: delegateItem
                width: ListView.view.width
                height: 28
                color: ListView.isCurrentItem ? "#4a9eff" : (hovered ? "#3e3e3e" : "transparent")

                property bool hovered: false

                function trigger() {
                    // if (model.typeDef) {
                    if (modelData.typeDef) {  // ← 这里也改
                        if (popup.onNodeSelected) {
                            // popup.onNodeSelected(model.typeDef, popup.spawnScenePos)
                            popup.nodeSelected(modelData.typeDef, popup.spawnScenePos)
                        }
                        popup.close()
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    // text: model.title || ""
                    text: modelData.title || ""
                    color: parent.ListView.isCurrentItem ? "#ffffff" : "#cccccc"
                    font.pixelSize: 12
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: parent.hovered = true
                    onExited: parent.hovered = false
                    onClicked: parent.trigger()
                }
            }

            ScrollBar.vertical: ScrollBar { }
        }
    }

    onOpened: {
        searchField.text = ""
        searchField.forceActiveFocus()
        listView.currentIndex = -1
        filterModel.updateFilter("")
    }

    // 智能定位
    function popupAt(viewX, viewY, scenePos, types) {
        spawnScenePos = scenePos
        nodeTypes = types

        var win = popup.parent.Window
        var px = viewX
        var py = viewY

        if (px + width > win.width) px = viewX - width
        if (py + height > win.height) py = win.height - height
        if (py < 0) py = 0

        popup.x = px
        popup.y = py
        open()
    }

    // 过滤模型
    QtObject {
        id: filterModel
        property var sourceData: []
        property int count: 0

        function updateFilter(text) {
            var filtered = []
            var lowerText = text.toLowerCase()

            // model: filterModel.sourceData   // 直接绑定，不要动态赋值

            for (var i = 0; i < popup.nodeTypes.length; i++) {
                var category = popup.nodeTypes[i]
                var hasMatch = false

                for (var j = 0; j < category.types.length; j++) {
                    var type = category.types[j]
                    if (lowerText === "" || type.title.toLowerCase().indexOf(lowerText) >= 0 || type.id.toLowerCase().indexOf(lowerText) >= 0) {
                        filtered.push({
                            category: category.category,
                            title: type.title,
                            typeDef: type
                        })
                        hasMatch = true
                    }
                }
            }

            sourceData = filtered
            count = filtered.length
            listView.model = filtered

        }
    }
}



