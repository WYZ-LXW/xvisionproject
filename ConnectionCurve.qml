import QtQuick
import QtQuick.Shapes

Shape {
    id: root

    // 接收外部传入的起点和终点坐标（绝对坐标）
    property point startPos: Qt.point(0, 0)
    property point endPos: Qt.point(0, 0)

    property color lineColor: "#a78bfa" // 默认线颜色
    property real lineWidth: 2.0
    property bool isActive: false // 拖拽时的高亮状态

    // 性能优化：强制使用多边形抗锯齿（代替全屏重绘）
    // layer.enabled: true
    // layer.samples: 4

    // 【新增】开启 QML 形状原生矢量抗锯齿
    antialiasing: true

    ShapePath {
        strokeColor: root.isActive ? Qt.lighter(root.lineColor, 1.5) : root.lineColor
        strokeWidth: root.isActive ? root.lineWidth + 1 : root.lineWidth
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap

        startX: root.startPos.x
        startY: root.startPos.y

        // 三次贝塞尔曲线
        PathCubic {
            x: root.endPos.x
            y: root.endPos.y

            // 自动计算控制点：让线条从端口水平平滑伸出
            // 伸出长度取决于两点的水平距离，最小伸出 50 像素
            property real ctrlOffset: Math.max(50, Math.abs(root.endPos.x - root.startPos.x) * 0.5)

            control1X: root.startPos.x + ctrlOffset
            control1Y: root.startPos.y
            control2X: root.endPos.x - ctrlOffset
            control2Y: root.endPos.y
        }
    }
}
