import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    // 显式设置尺寸，或使用隐式尺寸绑定
    implicitWidth: 200   // 根据内容调整
    implicitHeight: 100

    id: cameracontrols
    Rectangle{
        anchors.fill: parent
        // width: 100
        // height: 100
        // color: "#9ca3af"
        color: "steelblue"
        border.color: "black"
        border.width: 5
        radius: 10
        antialiasing: true

        Button{
            id: btn
            text:"打开相机"
            anchors.centerIn: parent
            font.pixelSize: 20
            onClicked: {
                cameraS.openDevices()
            }
        }
    }
}
