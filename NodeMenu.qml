pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: popupRoot

    property var nodeTypes: []
    property var filteredNodes: []
    property point spawnScenePos: Qt.point(0, 0)

    signal nodeSelected(var typeDef, point scenePos)

    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    width: 280
    height: Math.min(420, searchField.implicitHeight + nodeList.contentHeight + 24)

    background: Rectangle {
        color: "#2d2d2d"
        border.color: "#404040"
        radius: 6
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 6

        TextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: "Search nodes"
            color: "#ffffff"
            font.pixelSize: 12
            selectByMouse: true

            background: Rectangle {
                color: "#1e1e1e"
                radius: 4
                border.color: searchField.activeFocus ? "#4a9eff" : "#404040"
            }

            onTextChanged: popupRoot.updateFilter(text)
            onAccepted: {
                if (nodeList.count > 0) {
                    nodeList.currentIndex = Math.max(0, nodeList.currentIndex)
                    nodeList.currentItem.trigger()
                }
            }
            Keys.onDownPressed: nodeList.incrementCurrentIndex()
            Keys.onUpPressed: nodeList.decrementCurrentIndex()
        }

        ListView {
            id: nodeList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: popupRoot.filteredNodes
            currentIndex: -1

            delegate: Rectangle {
                id: nodeRow

                required property var modelData

                width: ListView.view ? ListView.view.width : 0
                height: 34
                radius: 3
                color: nodeMouse.containsMouse || ListView.isCurrentItem ? "#3e3e3e" : "transparent"

                function trigger() {
                    popupRoot.nodeSelected(nodeRow.modelData.typeDef, popupRoot.spawnScenePos)
                    popupRoot.close()
                }

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 1

                    Label {
                        text: nodeRow.modelData.title
                        color: "#eeeeee"
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        width: parent.width
                    }

                    Label {
                        text: nodeRow.modelData.category
                        color: "#888888"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        width: parent.width
                    }
                }

                MouseArea {
                    id: nodeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: nodeRow.trigger()
                }
            }

            ScrollBar.vertical: ScrollBar {}
        }
    }

    onOpened: {
        searchField.text = ""
        updateFilter("")
        nodeList.currentIndex = -1
        searchField.forceActiveFocus()
    }

    function popupAt(viewX, viewY, scenePos, types) {
        popupRoot.spawnScenePos = scenePos
        popupRoot.nodeTypes = types || []
        popupRoot.updateFilter("")

        const maxWidth = popupRoot.parent ? popupRoot.parent.width : 1280
        const maxHeight = popupRoot.parent ? popupRoot.parent.height : 960
        popupRoot.x = Math.max(0, Math.min(viewX, maxWidth - popupRoot.width))
        popupRoot.y = Math.max(0, Math.min(viewY, maxHeight - popupRoot.height))
        popupRoot.open()
    }

    function updateFilter(text) {
        const needle = (text || "").toLowerCase()
        const result = []

        for (let i = 0; i < popupRoot.nodeTypes.length; ++i) {
            const category = popupRoot.nodeTypes[i]
            const categoryName = category.category || "Other"
            const groups = category.groups || []

            if (groups.length > 0) {
                for (let groupIndex = 0; groupIndex < groups.length; ++groupIndex) {
                    const group = groups[groupIndex]
                    const groupName = group.group || "Other"
                    const groupTypes = group.types || []
                    for (let j = 0; j < groupTypes.length; ++j) {
                        popupRoot.appendSearchResult(result, needle, categoryName, groupName, groupTypes[j])
                    }
                }
            } else {
                const types = category.types || []
                for (let j = 0; j < types.length; ++j) {
                    popupRoot.appendSearchResult(result, needle, categoryName, "", types[j])
                }
            }
        }

        popupRoot.filteredNodes = result
    }

    function appendSearchResult(result, needle, categoryName, groupName, typeDef) {
        const title = typeDef.title || typeDef.id || ""
        const id = typeDef.id || ""
        const path = groupName !== "" ? categoryName + " / " + groupName : categoryName
        if (needle === ""
                || title.toLowerCase().indexOf(needle) >= 0
                || id.toLowerCase().indexOf(needle) >= 0
                || path.toLowerCase().indexOf(needle) >= 0) {
            result.push({
                category: path,
                title: title,
                typeDef: typeDef
            })
        }
    }
}
