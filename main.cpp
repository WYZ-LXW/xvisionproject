#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QSurfaceFormat>       // 引入表面格式设置头文件

#include <QFile>
#include <QDebug>
#include <QDirIterator>

#include "cameracontrol.h"
#include "nodemodel.h"
#include "connectionmodel.h"
#include "workflowmanager.h"
#include "graphexecutor.h"
#include "configmanager.h"

#include "previewimageprovider.h"

// 供 nodeexecutor.cpp 跨文件直接存图使用
PreviewImageProvider *g_imageProvider = nullptr;


int main(int argc, char *argv[])
{
    // 【新增】必须在 QGuiApplication 实例化之前设置！
    // 强制开启全局 8x 多重采样抗锯齿 (MSAA)，彻底解决线条和节点边缘放大后的锯齿问题
    QSurfaceFormat format;
    format.setSamples(8);
    QSurfaceFormat::setDefaultFormat(format);

    QGuiApplication app(argc, argv);


    // 强制使用 Fusion 风格，避免原生控件样式限制
    QQuickStyle::setStyle("Fusion");


    QQmlApplicationEngine engine;

    auto *cameraS = new CameraControl(&app);
    engine.rootContext()->setContextProperty("cameraS", cameraS);

    // 【新增】：实例化 C++ 数据模型，并暴露给 QML
    NodeModel cppNodeModel;
    engine.rootContext()->setContextProperty("CppNodeModel", &cppNodeModel);

    // 【新增】：实例化连线模型并暴露给 QML
    ConnectionModel cppConnectionModel;
    engine.rootContext()->setContextProperty("CppConnectionModel", &cppConnectionModel);

    // 【新增】：实例化工作流管理器并暴露给 QML
    WorkflowManager cppWorkflowManager(&cppNodeModel, &cppConnectionModel);
    engine.rootContext()->setContextProperty("CppWorkflowManager", &cppWorkflowManager);

    // 【新增】：实例化执行引擎并暴露给 QML
    GraphExecutor cppGraphExecutor(&cppNodeModel, &cppConnectionModel);
    engine.rootContext()->setContextProperty("CppGraphExecutor", &cppGraphExecutor);

    // 【新增】：实例化图像提供者，并以 "workflow" 为前缀注册到 QML 引擎
    g_imageProvider = new PreviewImageProvider();
    engine.addImageProvider(QLatin1String("workflow"), g_imageProvider);

    // ConfigManager cppConfigManager;
    // engine.rootContext()->setContextProperty("CppConfigManager", &cppConfigManager);

    ConfigManager *cppConfigManager = new ConfigManager(&app);
    engine.rootContext()->setContextProperty("CppConfigManager", cppConfigManager);


    // // ========== 测试代码开始 ==========
    // qDebug() << "========== Testing Resource File ==========";

    // // 先测试不使用资源前缀的直接路径
    // qDebug() << "Current working directory:" << QDir::currentPath();

    // QFile testFile(":/config/nodes_config.json");
    // if (testFile.exists()) {
    //     qDebug() << "✅ Resource found!";
    //     if (testFile.open(QIODevice::ReadOnly)) {
    //         QByteArray data = testFile.readAll();
    //         qDebug() << "File size:" << data.size();
    //         qDebug() << "First 200 chars:" << data.left(200);
    //     }
    // } else {
    //     qDebug() << "❌ Resource NOT found!";

    //     // 列出所有可用资源
    //     qDebug() << "Available resources in :/ :";
    //     QDirIterator it(":", QDirIterator::Subdirectories);
    //     while (it.hasNext()) {
    //         qDebug() << "  " << it.next();
    //     }
    // }
    // qDebug() << "===========================================";
    // // ========== 测试代码结束 ==========

    // const QUrl url(QStringLiteral("qrc:/sizectorcameraproject2/main.qml"));
    // 解决QTP0001报错必须修改的地方
    const QUrl url(QStringLiteral("qrc:/qt/qml/sizectorcameraproject2/main.qml"));
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreated,
        &app,
        [url](QObject *obj, const QUrl &objUrl) {
            if (!obj && url == objUrl)
                QCoreApplication::exit(-1);
        },
        Qt::QueuedConnection);
    engine.load(url);

    return app.exec();
}
