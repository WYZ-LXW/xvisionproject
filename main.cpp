#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QSurfaceFormat>       // 引入表面格式设置头文件

#include <QFile>
#include <QDebug>
#include <QDirIterator>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcessEnvironment>
#include <QVariantMap>

#include "cameracontrol.h"
#include "nodemodel.h"
#include "connectionmodel.h"
#include "workflowmanager.h"
#include "graphexecutor.h"
#include "noderegistry.h"
#include "datatyperegistry.h"

#include "previewimageprovider.h"

// Shared preview provider used by local C++ executors.
PreviewImageProvider *g_imageProvider = nullptr;

#ifndef SIZ_PROJECT_SOURCE_DIR
#define SIZ_PROJECT_SOURCE_DIR ""
#endif

namespace {

QString projectRoot()
{
    const QString configuredRoot = QStringLiteral(SIZ_PROJECT_SOURCE_DIR);
    return configuredRoot.isEmpty() ? QDir::currentPath() : configuredRoot;
}

int boundedMsaaSamples(int samples)
{
    return qBound(0, samples, 16);
}

int configuredMsaaSamples()
{
    constexpr int DefaultMsaaSamples = 4;

    bool ok = false;
    const QString envValue = QProcessEnvironment::systemEnvironment().value("SIZ_MSAA_SAMPLES").trimmed();
    if (!envValue.isEmpty()) {
        const int samples = envValue.toInt(&ok);
        if (ok) {
            return boundedMsaaSamples(samples);
        }
    }

    QFile configFile(QDir(projectRoot()).filePath("settings/runtime.json"));
    if (configFile.open(QIODevice::ReadOnly)) {
        const QJsonDocument document = QJsonDocument::fromJson(configFile.readAll());
        const QJsonObject ui = document.object().value("ui").toObject();
        if (ui.contains("msaaSamples")) {
            const int samples = ui.value("msaaSamples").toInt(DefaultMsaaSamples);
            return boundedMsaaSamples(samples);
        }
    }

    return DefaultMsaaSamples;
}

} // namespace


int main(int argc, char *argv[])
{
    // Must be configured before QGuiApplication is created.
    QSurfaceFormat format;
    format.setSamples(configuredMsaaSamples());
    QSurfaceFormat::setDefaultFormat(format);

    QGuiApplication app(argc, argv);


    // 强制使用 Fusion 风格，避免原生控件样式限制
    QQuickStyle::setStyle("Fusion");


    auto *cameraS = new CameraControl(&app);

    DataTypeRegistry cppDataTypeRegistry;

    NodeSchemaRegistry cppNodeRegistry;

    // 【新增】：实例化 C++ 数据模型，并暴露给 QML
    NodeModel cppNodeModel(&cppNodeRegistry);

    // 【新增】：实例化连线模型并暴露给 QML
    ConnectionModel cppConnectionModel;

    // 【新增】：实例化工作流管理器并暴露给 QML
    WorkflowManager cppWorkflowManager(&cppNodeModel, &cppConnectionModel);

    // 【新增】：实例化执行引擎并暴露给 QML
    GraphExecutor cppGraphExecutor(&cppNodeModel, &cppConnectionModel);

    QQmlApplicationEngine engine;

    engine.rootContext()->setContextProperty("cameraS", cameraS);
    engine.rootContext()->setContextProperty("CppDataTypeRegistry", &cppDataTypeRegistry);
    engine.rootContext()->setContextProperty("CppNodeRegistry", &cppNodeRegistry);
    engine.rootContext()->setContextProperty("CppNodeModel", &cppNodeModel);
    engine.rootContext()->setContextProperty("CppConnectionModel", &cppConnectionModel);
    engine.rootContext()->setContextProperty("CppWorkflowManager", &cppWorkflowManager);
    engine.rootContext()->setContextProperty("CppGraphExecutor", &cppGraphExecutor);

    engine.setInitialProperties({
        {"dataTypeRegistry", QVariant::fromValue(static_cast<QObject *>(&cppDataTypeRegistry))},
        {"nodeRegistry", QVariant::fromValue(static_cast<QObject *>(&cppNodeRegistry))},
        {"nodeModel", QVariant::fromValue(static_cast<QObject *>(&cppNodeModel))},
        {"connectionModel", QVariant::fromValue(static_cast<QObject *>(&cppConnectionModel))},
        {"workflowManager", QVariant::fromValue(static_cast<QObject *>(&cppWorkflowManager))},
        {"graphExecutor", QVariant::fromValue(static_cast<QObject *>(&cppGraphExecutor))}
    });

    // 【新增】：实例化图像提供者，并以 "workflow" 为前缀注册到 QML 引擎
    g_imageProvider = new PreviewImageProvider();
    engine.addImageProvider(QLatin1String("workflow"), g_imageProvider);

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
