pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: editorRoot

    property string nodeId: ""
    property var param: ({})
    property bool showLabel: true
    property bool compact: false

    signal valueEdited(string nodeId, string paramName, var value)

    readonly property string paramName: editorRoot.param && editorRoot.param.name ? editorRoot.param.name : ""
    readonly property string paramType: editorRoot.param && editorRoot.param.type ? editorRoot.param.type : "STRING"
    readonly property var paramValue: editorRoot.param && editorRoot.param.value !== undefined
                                      ? editorRoot.param.value
                                      : editorRoot.defaultValueForType(editorRoot.paramType)

    Layout.fillWidth: true
    spacing: editorRoot.compact ? 2 : 4

    onParamChanged: editorRoot.syncLoadedControl()
    onParamValueChanged: editorRoot.syncLoadedControl()

    Label {
        visible: editorRoot.showLabel
        Layout.fillWidth: true
        text: editorRoot.paramName
        color: "#aaaaaa"
        font.pixelSize: 11
        elide: Text.ElideRight
    }

    Loader {
        id: controlLoader

        Layout.fillWidth: true
        Layout.preferredHeight: controlLoader.loadedImplicitHeight

        property bool initializing: false
        property real loadedImplicitHeight: 24

        sourceComponent: {
            switch (editorRoot.paramType) {
            case "INT": return intSpinComponent
            case "FLOAT": return floatFieldComponent
            case "BOOLEAN": return checkBoxComponent
            case "ENUM": return comboBoxComponent
            case "FILE_SELECTOR": return fileSelectorComponent
            case "STRING": return stringFieldComponent
            default: return stringFieldComponent
            }
        }

        onLoaded: {
            const loaded = controlLoader.item
            if (!loaded) {
                return
            }

            editorRoot.syncLoadedControl()

            const valueChangedSignal = loaded["paramValueChanged"]
            if (valueChangedSignal) {
                valueChangedSignal.connect(function() {
                    if (controlLoader.initializing) {
                        return
                    }
                    const value = loaded["paramValue"]
                    if (value !== editorRoot.paramValue) {
                        editorRoot.valueEdited(editorRoot.nodeId, editorRoot.paramName, value)
                    }
                })
            }
        }
    }

    Component {
        id: intSpinComponent

        SpinBox {
            id: intSpin

            property int paramValue: 0
            property int minValue: 0
            property int maxValue: 999999

            value: intSpin.paramValue
            from: intSpin.minValue
            to: intSpin.maxValue
            editable: true
            implicitHeight: 24

            contentItem: TextInput {
                text: intSpin.textFromValue(intSpin.value, intSpin.locale)
                color: "#cccccc"
                font.pixelSize: 11
                horizontalAlignment: Qt.AlignHCenter
                verticalAlignment: Qt.AlignVCenter
                readOnly: !intSpin.editable
                validator: intSpin.validator
                selectByMouse: true
            }

            background: Rectangle {
                color: "#2d2d2d"
                border.color: "#555555"
                radius: 2
            }

            onValueModified: {
                intSpin.paramValue = intSpin.value
            }
        }
    }

    Component {
        id: floatFieldComponent

        TextField {
            id: floatField

            property double paramValue: 0

            text: Number(floatField.paramValue).toFixed(2)
            color: "#cccccc"
            font.pixelSize: 11
            selectByMouse: true
            implicitHeight: 24

            background: Rectangle {
                color: "#2d2d2d"
                border.color: floatField.activeFocus ? "#4a9eff" : "#555555"
                radius: 2
            }

            onParamValueChanged: {
                if (!floatField.activeFocus) {
                    floatField.text = Number(floatField.paramValue).toFixed(2)
                }
            }

            onEditingFinished: {
                const value = Number(floatField.text)
                if (isNaN(value)) {
                    floatField.text = Number(floatField.paramValue).toFixed(2)
                } else {
                    floatField.paramValue = value
                }
            }
        }
    }

    Component {
        id: stringFieldComponent

        Rectangle {
            id: stringFieldRoot

            property string paramValue: ""
            property bool multiline: false
            property bool editorFocused: false

            implicitHeight: stringFieldRoot.multiline ? 88 : 24
            color: "#2d2d2d"
            border.color: stringFieldRoot.editorFocused ? "#4a9eff" : "#555555"
            radius: 2
            clip: true

            Loader {
                id: stringControlLoader
                anchors.fill: parent
                anchors.margins: 4
                sourceComponent: stringFieldRoot.multiline ? multiLineTextComponent : singleLineTextComponent
            }

            Component {
                id: singleLineTextComponent

                TextInput {
                    id: singleLineInput

                    text: stringFieldRoot.paramValue
                    color: "#cccccc"
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                    selectByMouse: true

                    onActiveFocusChanged: stringFieldRoot.editorFocused = singleLineInput.activeFocus
                    onEditingFinished: {
                        stringFieldRoot.paramValue = singleLineInput.text
                    }

                    Connections {
                        target: stringFieldRoot

                        function onParamValueChanged() {
                            if (!singleLineInput.activeFocus) {
                                singleLineInput.text = stringFieldRoot.paramValue
                            }
                        }
                    }
                }
            }

            Component {
                id: multiLineTextComponent

                TextArea {
                    id: multiLineInput

                    text: stringFieldRoot.paramValue
                    color: "#cccccc"
                    font.pixelSize: 11
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    padding: 0

                    background: Rectangle {
                        color: "transparent"
                    }

                    onActiveFocusChanged: {
                        stringFieldRoot.editorFocused = multiLineInput.activeFocus
                        if (!multiLineInput.activeFocus) {
                            stringFieldRoot.paramValue = multiLineInput.text
                        }
                    }

                    Connections {
                        target: stringFieldRoot

                        function onParamValueChanged() {
                            if (!multiLineInput.activeFocus) {
                                multiLineInput.text = stringFieldRoot.paramValue
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: checkBoxComponent

        CheckBox {
            id: boolBox

            property bool paramValue: false

            checked: boolBox.paramValue
            text: boolBox.checked ? "True" : "False"
            implicitHeight: 24

            contentItem: Text {
                text: boolBox.text
                color: "#cccccc"
                font.pixelSize: 11
                verticalAlignment: Text.AlignVCenter
                leftPadding: boolBox.indicator.width + boolBox.spacing
            }

            onToggled: {
                boolBox.paramValue = boolBox.checked
            }
        }
    }

    Component {
        id: comboBoxComponent

        ComboBox {
            id: enumBox

            property int paramValue: 0
            property var options: []

            model: enumBox.options
            currentIndex: Math.max(0, Math.min(enumBox.paramValue, Math.max(0, enumBox.options.length - 1)))
            implicitHeight: 24

            contentItem: Text {
                text: enumBox.displayText
                color: "#cccccc"
                font.pixelSize: 11
                verticalAlignment: Text.AlignVCenter
                leftPadding: 8
                elide: Text.ElideRight
            }

            background: Rectangle {
                color: "#2d2d2d"
                border.color: enumBox.down ? "#4a9eff" : "#555555"
                radius: 2
            }

            onActivated: function(index) {
                enumBox.paramValue = index
            }
        }
    }

    Component {
        id: fileSelectorComponent

        RowLayout {
            id: fileRow

            property string paramValue: ""
            property string cleanPath: fileRow.paramValue
            property var nameFilters: ["Images (*.png *.jpg *.jpeg *.bmp *.webp)", "All files (*)"]

            spacing: 4
            implicitHeight: 24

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
                    text: fileRow.cleanPath !== "" ? fileRow.cleanPath.substring(fileRow.cleanPath.lastIndexOf("/") + 1) : "No file selected"
                    color: fileRow.cleanPath !== "" ? "#4a9eff" : "#666666"
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideLeft
                }
            }

            Button {
                id: browseButton

                Layout.preferredWidth: 28
                Layout.preferredHeight: 24
                text: "..."

                background: Rectangle {
                    color: browseButton.hovered ? "#4a9eff" : "#2d2d2d"
                    border.color: browseButton.down ? "#ffffff" : "#555555"
                    radius: 2
                }

                contentItem: Text {
                    text: browseButton.text
                    color: browseButton.hovered ? "#ffffff" : "#cccccc"
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: fileDialog.open()
            }

            FileDialog {
                id: fileDialog

                title: "Select File"
                fileMode: FileDialog.OpenFile
                nameFilters: fileRow.nameFilters

                onAccepted: {
                    let path = fileDialog.selectedFile.toString()
                    if (path.startsWith("file:///")) {
                        path = path.length > 9 && path.charAt(9) === ":" ? path.substring(8) : path.substring(7)
                    }
                    fileRow.paramValue = path
                    fileRow.cleanPath = path
                }
            }

            onParamValueChanged: {
                fileRow.cleanPath = fileRow.paramValue
            }
        }
    }

    function defaultValueForType(typeName) {
        switch (typeName) {
        case "INT": return 0
        case "FLOAT": return 0
        case "BOOLEAN": return false
        case "ENUM": return 0
        default: return ""
        }
    }

    function setLoadedControlProperty(control, propertyName, value) {
        if (value !== undefined && control[propertyName] !== undefined) {
            control[propertyName] = value
        }
    }

    function syncLoadedControl() {
        const loaded = controlLoader.item
        if (!loaded) {
            return
        }

        controlLoader.initializing = true
        controlLoader.loadedImplicitHeight = Math.max(24, loaded.implicitHeight || 24)
        editorRoot.setLoadedControlProperty(loaded, "paramValue", editorRoot.paramValue)
        editorRoot.setLoadedControlProperty(loaded, "minValue", editorRoot.param ? editorRoot.param.min : undefined)
        editorRoot.setLoadedControlProperty(loaded, "maxValue", editorRoot.param ? editorRoot.param.max : undefined)
        editorRoot.setLoadedControlProperty(loaded, "options", editorRoot.param ? editorRoot.param.options : undefined)
        editorRoot.setLoadedControlProperty(loaded, "multiline", editorRoot.param ? editorRoot.param.multiline === true : false)
        editorRoot.setLoadedControlProperty(loaded, "nameFilters", editorRoot.param && editorRoot.param.nameFilters ? editorRoot.param.nameFilters : undefined)
        controlLoader.initializing = false
    }
}
