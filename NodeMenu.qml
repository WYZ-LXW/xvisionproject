pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: popupRoot

    property var nodeTypes: []
    property var filteredNodes: []
    property point spawnScenePos: Qt.point(0, 0)
    property string activeCategory: ""

    signal nodeSelected(var typeDef, point scenePos)

    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    width: 360
    height: Math.min(500, searchField.implicitHeight + nodeList.contentHeight + 84)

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
            placeholderText: "Search nodes by name, type, port, category"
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

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ComboBox {
                id: categoryFilter
                Layout.fillWidth: true
                model: popupRoot.categoryOptions()
                textRole: "label"
                valueRole: "id"
                currentIndex: 0
                onActivated: function(index) {
                    popupRoot.activeCategory = currentValue || ""
                    popupRoot.updateFilter(searchField.text)
                }
            }

            Label {
                text: popupRoot.filteredNodes.length + " nodes"
                color: "#888888"
                font.pixelSize: 10
            }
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
                height: 46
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
                        text: nodeRow.modelData.detail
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
        activeCategory = ""
        categoryFilter.model = categoryOptions()
        categoryFilter.currentIndex = 0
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
            if (popupRoot.activeCategory !== "" && categoryName !== popupRoot.activeCategory) {
                continue
            }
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
        const ports = popupRoot.portSummary(typeDef)
        const runtime = typeDef.runtime || {}
        const source = typeDef.source && typeDef.source.title ? typeDef.source.title : ""
        const searchText = [
            title,
            id,
            path,
            ports,
            runtime.backend || "",
            runtime.executor || "",
            source
        ].join(" ").toLowerCase()
        const tokens = needle.split(/\s+/).filter(function(token) { return token !== "" })
        let matched = tokens.length === 0
        if (!matched) {
            matched = true
            for (let i = 0; i < tokens.length; ++i) {
                if (searchText.indexOf(tokens[i]) < 0) {
                    matched = false
                    break
                }
            }
        }
        if (matched) {
            result.push({
                category: path,
                detail: path + " | " + id + (ports !== "" ? " | " + ports : ""),
                title: title,
                typeDef: typeDef
            })
        }
    }

    function portSummary(typeDef) {
        const inputs = typeDef.inputs || []
        const outputs = typeDef.outputs || []
        const parts = []
        for (let i = 0; i < inputs.length && i < 3; ++i) {
            parts.push(inputs[i].type || "ANY")
        }
        for (let j = 0; j < outputs.length && j < 3; ++j) {
            parts.push(outputs[j].type || "ANY")
        }
        return parts.join(" ")
    }

    function categoryOptions() {
        const options = [{ label: "All categories", id: "" }]
        for (let i = 0; i < popupRoot.nodeTypes.length; ++i) {
            const categoryName = popupRoot.nodeTypes[i].category || "Other"
            options.push({ label: categoryName, id: categoryName })
        }
        return options
    }
}
